//! Four or six native workers, one outstanding small container per worker.
//! Only the database owner can read rows, mutate the cache or publish a pair.
//! The read-only visitor in OpenVerification never writes to the snapshot.
use super::reuse::{REUSE_LIMIT, Scratch};
use super::{Assembled, Checked, Error, EvidenceDecoder, NextRow, Result, publish};
use rusqlite::Connection;
use std::collections::VecDeque;
use std::sync::mpsc::{self, Receiver, SyncSender};

// The caller already requires at least five logical CPUs and 128 rows.
// Reserve one CPU for the SQLite owner. Keep the number of pairs bounded
// even on much larger machines, as each lane retains decoder state.
fn lane_count(cpus: usize) -> usize {
    if cpus >= 7 { 6 } else { 4 }
}

pub(super) fn stable_tables(connection: &Connection) -> bool {
    !connection.is_autocommit() && connection.query_row(
        "SELECT count(*)=3 AND min(schema='main' AND type='table' AND strict=1)
         AND NOT EXISTS(SELECT 1 FROM main.sqlite_schema WHERE name='pragma_table_list' COLLATE NOCASE)
         AND NOT EXISTS(SELECT 1 FROM temp.sqlite_schema WHERE name='pragma_table_list' COLLATE NOCASE)
         FROM pragma_table_list WHERE schema IN ('main','temp') AND name COLLATE NOCASE IN
         ('task_evidence','task_evidence_chunks','evidence_chunks')",
        [], |r| r.get(0),
    ).unwrap_or(false)
}

struct Lane {
    input: SyncSender<Assembled>,
    output: Receiver<(Result<Checked>, Vec<u8>)>,
    scratch: Scratch,
}

enum Pending {
    Sent,
    ReadFailure(Error),
    Ready(Result<Checked>),
}

impl Lane {
    fn start(&mut self, version: i64, next: &mut NextRow<'_>) -> Option<Pending> {
        let item = match next(&mut self.scratch) {
            Err(error) => return Some(Pending::ReadFailure(error)),
            Ok(item) => item?,
        };
        // Untrusted length is a scheduling hint only. The same complete
        // digest, envelope bounds, decompression and semantic checks run on
        // both paths. Large entries occupy the owner one at a time and never
        // enter a worker's decoder cache. The limit here applies only to the
        // outer envelope and its raw bytes. Nested package limits still apply.
        if item.bytes.len() > REUSE_LIMIT
            || !crate::envelope::raw_length_hint(&item.bytes).is_some_and(|n| n <= REUSE_LIMIT)
        {
            let checked = item.scan(version, &mut EvidenceDecoder::default());
            self.scratch.reclaim(item.bytes);
            return Some(Pending::Ready(checked));
        }
        Some(if self.input.send(item).is_ok() {
            Pending::Sent
        } else {
            Pending::Ready(Err(Error::Integrity))
        })
    }

    fn finish(&mut self, pending: Pending) -> Result<Checked> {
        match pending {
            Pending::ReadFailure(error) => Err(error),
            Pending::Ready(checked) => checked,
            Pending::Sent => {
                let (result, bytes) = self.output.recv().map_err(|_| Error::Integrity)?;
                self.scratch.reclaim(bytes);
                result
            }
        }
    }
}

struct Pair {
    index: usize,
    first: Pending,
    second: Option<Pending>,
}

impl Pair {
    fn retire(self, lanes: &mut [Lane], visit: &mut impl FnMut([u8; 32], usize)) -> Result<()> {
        // Physical errors win in row order before either logical error.
        // An earlier pair always retires before a later SQL error is observed.
        let first = lanes[self.index].finish(self.first)?;
        let second = self
            .second
            .map(|x| lanes[self.index + 1].finish(x))
            .transpose()?;
        publish(first, second, visit)
    }
}

fn process(
    lanes: &mut [Lane],
    version: i64,
    next: &mut NextRow<'_>,
    unchanged: &dyn Fn() -> Result<()>,
    visit: &mut impl FnMut([u8; 32], usize),
) -> Result<()> {
    let width = lanes.len();
    let mut pending = VecDeque::<Pair>::with_capacity(width / 2);
    let mut index = 0;
    loop {
        if pending.len() == width / 2 {
            pending.pop_front().unwrap().retire(lanes, visit)?;
            unchanged()?;
        }
        let Some(first) = lanes[index].start(version, next) else {
            break;
        };
        let second = if matches!(first, Pending::ReadFailure(_) | Pending::Ready(Err(_))) {
            None
        } else {
            lanes[index + 1].start(version, next)
        };
        // SQLite can roll back a transaction on a failed read. In that
        // case propagate the original failure, not its autocommit side
        // effect. Resolve all preceding rows in order, never read again.
        if matches!(first, Pending::ReadFailure(_))
            || matches!(second, Some(Pending::ReadFailure(_)))
        {
            for earlier in pending {
                earlier.retire(lanes, visit)?;
            }
            return Pair {
                index,
                first,
                second,
            }
            .retire(lanes, visit);
        }
        let done = matches!(second, None | Some(Pending::Ready(Err(_))));
        pending.push_back(Pair {
            index,
            first,
            second,
        });
        if done {
            break;
        }
        index = (index + 2) % width;
    }
    for pair in pending {
        pair.retire(lanes, visit)?;
        unchanged()?;
    }
    Ok(())
}

// None means startup failed *before* any physical read or visit. An error
// once scanning has begun must never cause fallback or an implicit retry.
pub(super) fn run(
    cpus: usize,
    version: i64,
    next: &mut NextRow<'_>,
    unchanged: &dyn Fn() -> Result<()>,
    visit: &mut impl FnMut([u8; 32], usize),
) -> Option<Result<()>> {
    let width = lane_count(cpus);
    with_workers(version, width, width, |lanes| {
        process(lanes, version, next, unchanged, visit)
    })
}

fn with_workers<T>(
    version: i64,
    width: usize,
    available: usize,
    scan: impl FnOnce(&mut [Lane]) -> Result<T>,
) -> Option<Result<T>> {
    std::thread::scope(|scope| {
        let mut workers = Vec::with_capacity(width);
        let mut lanes = Vec::with_capacity(width);
        for index in 0..width {
            if index >= available {
                break;
            }
            // A lane cannot be started again before its pair retires. One
            // slot avoids waiting for a rendezvous without a second job,
            // raw buffer, or outstanding result for that worker.
            let (input, jobs) = mpsc::sync_channel::<Assembled>(1);
            let (results, output) = mpsc::sync_channel(1);
            let worker = std::thread::Builder::new()
                .name(format!("evidence-check-{index}"))
                .spawn_scoped(scope, move || {
                    let mut decoder = EvidenceDecoder::default();
                    while let Ok(item) = jobs.recv() {
                        let checked = item.scan(version, &mut decoder);
                        if results.send((checked, item.bytes)).is_err() {
                            break;
                        }
                    }
                });
            let Ok(worker) = worker else { break };
            workers.push(worker);
            lanes.push(Lane {
                input,
                output,
                scratch: Scratch::default(),
            });
        }
        let outcome = (lanes.len() == width).then(|| scan(&mut lanes));
        // Release every blocked sender and receiver before joining, even
        // with unconsumed results, partially started workers or an unwind.
        drop(lanes);
        if join_workers(workers).is_err() {
            return Some(Err(Error::Integrity));
        }
        outcome
    })
}

fn join_workers(workers: Vec<std::thread::ScopedJoinHandle<'_, ()>>) -> Result<()> {
    // Join every handle. A second unjoined panic would escape thread::scope.
    let mut result = Ok(());
    for worker in workers {
        if worker.join().is_err() {
            result = Err(Error::Integrity);
        }
    }
    result
}

#[cfg(test)]
mod tests {
    use super::super::{
        SCHEMA, parallel_tests::fixture, scan_rows, verify, verify_rows, with_verifier, write,
    };
    use super::*;
    use crate::{
        store::{SCHEMA_VERSION, evidence},
        task_evidence,
    };
    use sha2::{Digest, Sha256};

    fn item() -> Assembled {
        let (id, bytes) = fixture();
        Assembled {
            id,
            expected: Sha256::digest(&bytes).into(),
            bytes,
        }
    }

    #[test]
    fn concurrent_panics_are_joined_before_returning_an_error() {
        let result = std::thread::scope(|scope| {
            join_workers(vec![
                scope.spawn(|| panic!("first")),
                scope.spawn(|| panic!("second")),
            ])
        });
        assert_eq!(result, Err(Error::Integrity));
    }

    #[test]
    fn prefetch_rollback_preserves_the_read_error_and_older_pair_priority() {
        use std::cell::Cell;
        for cpus in [5, 7] {
            for row in 1..=lane_count(cpus) + 2 {
                for damage in [false, true] {
                    let rolled_back = Cell::new(false);
                    let mut reads = 0;
                    let mut visits = 0;
                    let result = run(
                        cpus,
                        SCHEMA_VERSION,
                        &mut |_| {
                            assert!(!rolled_back.get());
                            reads += 1;
                            if reads == row {
                                rolled_back.set(true);
                                Err(Error::Storage)
                            } else if damage && reads == 1 {
                                Ok(Some(bad_envelope()))
                            } else {
                                Ok(Some(item()))
                            }
                        },
                        &|| {
                            if rolled_back.get() {
                                Err(Error::Integrity)
                            } else {
                                Ok(())
                            }
                        },
                        &mut |_, _| visits += 1,
                    );
                    let earlier_error = damage && row > 2;
                    let expected = if earlier_error {
                        Error::Invalid("container header")
                    } else {
                        Error::Storage
                    };
                    assert_eq!(result, Some(Err(expected)));
                    assert_eq!(visits, if earlier_error { 0 } else { (row - 1) / 2 * 2 });
                    assert_eq!(
                        reads,
                        if earlier_error {
                            row.min(lane_count(cpus))
                        } else {
                            row
                        }
                    );
                }
            }
        }
    }

    fn damaged() -> Assembled {
        let mut bad = item();
        bad.expected[0] ^= 1;
        bad
    }

    fn bad_envelope() -> Assembled {
        let mut bad = item();
        bad.bytes[0] ^= 1;
        bad.expected = Sha256::digest(&bad.bytes).into();
        bad
    }

    fn check(seq: Vec<Result<Assembled>>, expected: Error, visits: usize) {
        let mut iter = seq.into_iter();
        let mut seen = 0;
        let result = run(
            7,
            SCHEMA_VERSION,
            &mut |_| iter.next().transpose(),
            &|| Ok(()),
            &mut |_, _| seen += 1,
        );
        assert_eq!(result, Some(Err(expected)));
        assert_eq!(seen, visits);
    }

    #[test]
    fn ordered_physical_and_decode_errors_never_publish_half_a_pair() {
        let invalid = Error::Invalid("container header");
        check(
            vec![Ok(damaged()), Err(Error::Storage)],
            Error::Integrity,
            0,
        );
        check(
            vec![Ok(bad_envelope()), Err(Error::Storage)],
            Error::Storage,
            0,
        );
        check(vec![Ok(bad_envelope()), Ok(damaged())], Error::Integrity, 0);
        check(
            vec![Ok(item()), Ok(bad_envelope()), Err(Error::Storage)],
            invalid.clone(),
            0,
        );
        check(
            vec![
                Ok(item()),
                Ok(item()),
                Ok(bad_envelope()),
                Ok(item()),
                Err(Error::Storage),
            ],
            invalid,
            2,
        );
        check(
            vec![Ok(item()), Ok(item()), Err(Error::Storage)],
            Error::Storage,
            2,
        );
        check(
            vec![
                Ok(item()),
                Ok(item()),
                Ok(item()),
                Ok(item()),
                Ok(damaged()),
            ],
            Error::Integrity,
            4,
        );
        let mut long = item();
        long.bytes[10..14].copy_from_slice(&u32::MAX.to_le_bytes());
        long.expected = Sha256::digest(&long.bytes).into();
        check(vec![Ok(item()), Ok(long)], Error::Limit, 0);
    }

    #[test]
    fn partial_startup_and_unwind_do_not_leave_senders_waiting() {
        assert_eq!([5, 6, 7, 8, usize::MAX].map(lane_count), [4, 4, 6, 6, 6]);
        for width in [4, 6] {
            for n in 0..width {
                let result =
                    with_workers::<()>(SCHEMA_VERSION, width, n, |_| panic!("must not read"));
                assert_eq!(result, None);
            }
        }
        let failure = std::panic::catch_unwind(|| {
            run(
                7,
                SCHEMA_VERSION,
                &mut |_| Ok(Some(item())),
                &|| Ok(()),
                &mut |_, _| panic!("visitor"),
            );
        });
        assert!(failure.is_err());
        let mut count = 0;
        assert_eq!(
            run(
                7,
                SCHEMA_VERSION,
                &mut |_| Ok(Some(item())),
                &|| Err(Error::Integrity),
                &mut |_, _| count += 1
            ),
            Some(Err(Error::Integrity))
        );
        assert_eq!(count, 2);
    }

    #[test]
    fn stable_snapshot_matches_serial_across_wraparound_and_rejects_edits() {
        let mut db = Connection::open_in_memory().unwrap();
        db.execute_batch(evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        db.pragma_update(None, "user_version", SCHEMA_VERSION)
            .unwrap();
        assert!(!stable_tables(&db));
        let tx = db.transaction().unwrap();
        assert!(stable_tables(&tx));
        let (id, bytes) = fixture();
        let mut data = task_evidence::decode(&bytes, id).unwrap().data().clone();
        for n in 1..=129 {
            data.fuel_remaining -= 1;
            let evidence = task_evidence::encode(data.clone()).unwrap();
            write(&tx, &evidence, false).unwrap();
            if !matches!(n, 1 | 2 | 3 | 4 | 5 | 6 | 7 | 128 | 129) {
                continue;
            }
            let mut serial = Vec::new();
            with_verifier(SCHEMA_VERSION, 1, |v| {
                verify_rows(&tx, v, |id, cost| serial.push((id, cost)))
            })
            .unwrap();
            assert_eq!(serial.len(), n);
            for cpus in [5, 7] {
                let mut actual = Vec::new();
                scan_rows(&tx, |next, unchanged| {
                    run(cpus, SCHEMA_VERSION, next, unchanged, &mut |id, cost| {
                        actual.push((id, cost))
                    })
                    .unwrap()
                })
                .unwrap();
                assert_eq!(actual, serial);
            }
            let mut selected = Vec::new();
            verify(&tx, |id, cost| selected.push((id, cost))).unwrap();
            assert_eq!(selected, serial);
        }
        let mut visits = 0;
        let result = scan_rows(&tx, |next, unchanged| {
            run(7, SCHEMA_VERSION, next, unchanged, &mut |_, _| {
                visits += 1;
                if visits == 1 {
                    tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
                        .unwrap();
                }
            })
            .unwrap()
        });
        assert_eq!(result, Err(Error::Integrity));
        assert_eq!(visits, 2);
        assert!(verify(&tx, |_, _| {}).is_err());
        tx.execute_batch("CREATE TEMP VIEW task_evidence AS SELECT * FROM main.task_evidence")
            .unwrap();
        assert!(!stable_tables(&tx));
    }
}
