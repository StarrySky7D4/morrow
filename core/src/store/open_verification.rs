//! Bounded proofs for one read-only integrity pass in one transaction.
//! Never stored in Store, exported, persisted or reused after migration/writes.
use super::{evidence, read_archive, sql};
use crate::{Error, Result, read_journal::ReadObservation};
use rusqlite::Connection;
use std::collections::HashMap;

const MAX_ENTRIES: usize = 4096;

// This is an upper bound for a position, never its exact cost. It is only
// published after every link and every physical container has been verified.
struct MissBound {
    cost: usize,
    versions: [i64; 4],
}

impl MissBound {
    fn versions(connection: &Connection) -> rusqlite::Result<[i64; 4]> {
        // total_changes does not cover schema edits, user_version or a new
        // snapshot after another connection's commit.
        let read = |pragma| {
            connection
                .prepare_cached(pragma)?
                .query_row([], |r| r.get(0))
        };
        Ok([
            read("PRAGMA main.user_version")?,
            read("PRAGMA main.data_version")?,
            read("PRAGMA main.schema_version")?,
            read("PRAGMA temp.schema_version")?,
        ])
    }

    fn new(connection: &Connection, cost: usize) -> Option<Self> {
        // A view or virtual table need not yield stable rows across the
        // association and physical scans. Retain exact reads in that case.
        let stable: bool = connection
            .query_row(
                "SELECT count(*)=5 AND min(schema='main' AND type='table' AND strict=1)
                 AND NOT EXISTS(SELECT 1 FROM main.sqlite_schema WHERE name='pragma_table_list' COLLATE NOCASE)
                 AND NOT EXISTS(SELECT 1 FROM temp.sqlite_schema WHERE name='pragma_table_list' COLLATE NOCASE)
                 FROM pragma_table_list WHERE schema IN ('main','temp') AND name COLLATE NOCASE IN
                 ('operations','operation_evidence','task_evidence','task_evidence_chunks','evidence_chunks')",
                [],
                |row| row.get(0),
            )
            .ok()?;
        let versions = Self::versions(connection).ok()?;
        (stable && versions[0] == super::SCHEMA_VERSION).then_some(Self { cost, versions })
    }

    fn check(&self, connection: &Connection) -> Result<()> {
        if sql(Self::versions(connection))? != self.versions {
            return Err(Error::Integrity);
        }
        Ok(())
    }
}

pub(super) struct OpenVerification<'a> {
    connection: &'a Connection,
    changes: u64,
    version: i64,
    evidence_costs: HashMap<[u8; 32], usize>,
    miss_bound: Option<MissBound>,
    archive_digests: HashMap<String, [u8; 32]>,
}

impl<'a> OpenVerification<'a> {
    pub(super) fn new(connection: &'a Connection) -> Result<Self> {
        Self::build(connection, MAX_ENTRIES)
    }
    fn build(connection: &'a Connection, limit: usize) -> Result<Self> {
        if connection.is_autocommit() {
            return Err(Error::Integrity);
        }
        let mut result = Self {
            connection,
            changes: connection.total_changes(),
            version: sql(connection.query_row("PRAGMA user_version", [], |r| r.get(0)))?,
            evidence_costs: HashMap::new(),
            miss_bound: None,
            archive_digests: HashMap::new(),
        };
        read_archive::verify(connection, |id, digest| {
            if result.version == super::SCHEMA_VERSION && result.archive_digests.len() < limit {
                result.archive_digests.insert(id.to_owned(), digest);
            }
        })?;
        // Verify every physical object, even after the bounded proof map is full.
        if result.version == super::SCHEMA_VERSION {
            let mut maximum = 0;
            let mut uncached = false;
            evidence::verify(connection, |digest, cost| {
                maximum = maximum.max(cost);
                if result.evidence_costs.len() < limit {
                    result.evidence_costs.insert(digest, cost);
                } else {
                    uncached = true;
                }
            })?;
            if uncached {
                result.miss_bound = MissBound::new(connection, maximum);
            }
        }
        Ok(result)
    }
    pub(super) fn finish(self) -> Result<()> {
        self.unchanged()?;
        if let Some(bound) = &self.miss_bound {
            bound.check(self.connection)?;
        }
        // Migration keeps the old verification order and version-error contract.
        if self.version != super::SCHEMA_VERSION {
            evidence::verify(self.connection, |_, _| {})?;
        }
        Ok(())
    }
    fn unchanged(&self) -> Result<()> {
        if self.connection.is_autocommit() || self.connection.total_changes() != self.changes {
            return Err(Error::Integrity);
        }
        Ok(())
    }
    pub(super) fn verify_event(&self, operation: &str, expected: &[Vec<u8>]) -> Result<()> {
        self.unchanged()?;
        if self.version != super::SCHEMA_VERSION
            || !self.verified_event_fits(operation, expected)?
        {
            return evidence::verify_event(self.connection, operation, expected);
        }
        Ok(())
    }
    // A false result asks for the original exact check of the entire event.
    fn verified_event_fits(&self, operation: &str, expected: &[Vec<u8>]) -> Result<bool> {
        if expected.len() > evidence::MAX_COUNT {
            return Err(Error::Limit);
        }
        let mut statement = sql(self.connection.prepare_cached(
            "SELECT ordinal,digest FROM operation_evidence WHERE operation_id=?1 ORDER BY ordinal",
        ))?;
        let mut rows = sql(statement.query([operation]))?;
        let mut count = 0;
        let mut total = 0usize;
        let mut estimated = false;
        while let Some(row) = sql(rows.next())? {
            let ordinal: i64 = sql(row.get(0))?;
            let digest = sql(row.get_ref(1))?
                .as_blob()
                .map_err(|_| Error::Integrity)?;
            if count >= expected.len() || ordinal != count as i64 || digest != expected[count] {
                return Err(Error::Integrity);
            }
            let digest: [u8; 32] = digest.try_into().map_err(|_| Error::Integrity)?;
            let cost = if let Some(cost) = self.evidence_costs.get(&digest) {
                *cost
            } else if let Some(bound) = &self.miss_bound {
                // evidence::verify rejected dangling references before decoding
                // every task_evidence row in this very snapshot.
                if !estimated {
                    bound.check(self.connection)?;
                    estimated = true;
                }
                bound.cost
            } else {
                return Ok(false);
            };
            // Repeated positions are charged each time, despite decoded-object reuse.
            if cost > evidence::MAX_OPERATION_BYTES - total {
                return if estimated {
                    Ok(false)
                } else {
                    Err(Error::Limit)
                };
            }
            total += cost;
            count += 1;
        }
        if count != expected.len() {
            return Err(Error::Integrity);
        }
        Ok(true)
    }
    pub(super) fn verify_observation(&self, observed: &ReadObservation) -> Result<()> {
        self.unchanged()?;
        let data = observed.data();
        if data.schema_version == 2
            && self.version >= 12
            && let Some(digest) = self.archive_digests.get(&data.operation_id)
        {
            let manifest = read_archive::load(self.connection, &data.subject, &data.operation_id)?
                .ok_or(Error::Integrity)?;
            if &manifest.digest() != digest {
                return Err(Error::Integrity);
            }
            // Physical parts and reverse association were verified in this same pass.
            return read_archive::match_observation(&manifest, observed);
        }
        read_archive::verify_observation(self.connection, observed)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{
        read_archive::{Budget, Finish, Plan},
        store::Store,
        task_evidence,
    };

    fn fixture() -> (tempfile::TempDir, Store, Vec<Vec<u8>>, ReadObservation) {
        let dir = tempfile::tempdir().unwrap();
        let mut store = Store::open(&dir.path().join("open.db"), Default::default()).unwrap();
        let (digest, bytes) = super::super::evidence_chunks::parallel_tests::fixture();
        let a = task_evidence::decode(&bytes, digest).unwrap();
        let mut data = a.data().clone();
        data.fuel_remaining -= 1;
        let b = task_evidence::encode(data).unwrap();
        let expected = vec![
            a.digest().to_vec(),
            b.digest().to_vec(),
            a.digest().to_vec(),
        ];
        store
            .begin_read_archive(&Plan {
                operation_id: "operation".into(),
                subject: "query".into(),
                request_type: "test.request".into(),
                request: vec![1],
                response_type: "test.response".into(),
                budget: Budget {
                    max_parts: 8,
                    max_bytes: 1024 * 1024,
                },
            })
            .unwrap();
        let status = store
            .append_read_archive("query", "operation", 0, "test.bytes", b"part")
            .unwrap();
        store
            .finish_read_archive_local_authorized(
                "query",
                "operation",
                &Finish {
                    response: vec![2],
                    part_count: status.count,
                    logical_bytes: status.logical_bytes,
                    chain_sha256: status.chain_sha256,
                    metadata_type: "test.metadata".into(),
                    metadata: vec![],
                },
                &[a.clone(), b, a],
                || Ok(()),
            )
            .unwrap();
        let observed = store.lookup_read("query", "operation").unwrap().unwrap();
        (dir, store, expected, observed)
    }

    #[test]
    fn bounded_proofs_and_fallback_preserve_order_and_reject_later_writes() {
        let (_dir, store, expected, observed) = fixture();
        assert!(OpenVerification::new(&store.connection).is_err());
        for limit in [0, 1, MAX_ENTRIES] {
            let tx = store.connection.unchecked_transaction().unwrap();
            let proof = OpenVerification::build(&tx, limit).unwrap();
            assert_eq!(proof.evidence_costs.len(), limit.min(2));
            assert_eq!(proof.archive_digests.len(), limit.min(1));
            assert_eq!(proof.miss_bound.is_some(), limit < 2);
            assert!(proof.verified_event_fits("operation", &expected).unwrap());
            proof.verify_event("operation", &expected).unwrap();
            proof.verify_observation(&observed).unwrap();
            let mut reordered = expected.clone();
            reordered.swap(0, 1);
            assert_eq!(
                proof.verify_event("operation", &reordered),
                Err(Error::Integrity)
            );
            assert_eq!(
                proof.verify_event("operation", &expected[..2]),
                Err(Error::Integrity)
            );
            assert_eq!(
                proof.verify_event("operation", &vec![expected[0].clone(); 17]),
                Err(Error::Limit)
            );
            tx.execute(
                "UPDATE operation_evidence SET ordinal=ordinal WHERE operation_id='operation'",
                [],
            )
            .unwrap();
            assert_eq!(
                proof.verify_event("operation", &expected),
                Err(Error::Integrity)
            );
            assert_eq!(proof.verify_observation(&observed), Err(Error::Integrity));
            assert_eq!(proof.finish(), Err(Error::Integrity));
            tx.rollback().unwrap();
        }
        store.integrity_check().unwrap();
    }

    #[test]
    fn uncached_positions_use_the_physical_maximum_and_fall_back_on_overestimates() {
        let (_dir, store, expected, _) = fixture();
        let tx = store.connection.unchecked_transaction().unwrap();
        let full = OpenVerification::new(&tx).unwrap();
        let maximum = *full.evidence_costs.values().max().unwrap();
        for limit in [0, 1] {
            let mut proof = OpenVerification::build(&tx, limit).unwrap();
            let bound = proof.miss_bound.as_mut().unwrap();
            assert_eq!(bound.cost, maximum);
            if limit == 0 {
                // Two unique objects would fit, but A, B, A costs three positions.
                bound.cost = evidence::MAX_OPERATION_BYTES / 3 + 1;
            } else {
                // The final cache hit must also trigger exact verification if
                // the preceding miss pushed the estimate too close to the cap.
                let a: [u8; 32] = expected[0].as_slice().try_into().unwrap();
                let cost = full.evidence_costs[&a];
                proof.evidence_costs = HashMap::from([(a, cost)]);
                bound.cost = evidence::MAX_OPERATION_BYTES - 2 * cost;
                assert!(proof.verified_event_fits("operation", &expected).unwrap());
                proof.miss_bound.as_mut().unwrap().cost += 1;
            }
            assert!(!proof.verified_event_fits("operation", &expected).unwrap());
            proof.verify_event("operation", &expected).unwrap();
            proof.miss_bound = None;
            assert!(!proof.verified_event_fits("operation", &expected).unwrap());
            proof.verify_event("operation", &expected).unwrap();
        }
    }

    #[test]
    fn uncached_references_must_be_complete_contiguous_and_linked() {
        let (_dir, store, expected, _) = fixture();
        for limit in [0, 1] {
            for damage in [
                "UPDATE operation_evidence SET ordinal=15 WHERE ordinal=2",
                "DELETE FROM operation_evidence WHERE ordinal=2",
            ] {
                let tx = store.connection.unchecked_transaction().unwrap();
                tx.execute(damage, []).unwrap();
                let proof = OpenVerification::build(&tx, limit).unwrap();
                assert_eq!(
                    proof.verify_event("operation", &expected),
                    Err(Error::Integrity)
                );
                tx.rollback().unwrap();
            }
            let tx = store.connection.unchecked_transaction().unwrap();
            tx.pragma_update(None, "defer_foreign_keys", true).unwrap();
            tx.execute(
                "UPDATE operation_evidence SET digest=zeroblob(32) WHERE ordinal=2",
                [],
            )
            .unwrap();
            assert!(matches!(
                OpenVerification::build(&tx, limit),
                Err(Error::Integrity)
            ));
            tx.rollback().unwrap();
        }
    }

    #[test]
    fn bounds_stay_in_one_snapshot_and_are_invalidated_by_schema_changes() {
        let (dir, store, expected, _) = fixture();
        let db = &store.connection;
        for change in ["PRAGMA user_version=27", "CREATE TABLE changed(id INTEGER)"] {
            let tx = db.unchecked_transaction().unwrap();
            let proof = OpenVerification::build(&tx, 0).unwrap();
            tx.execute_batch(change).unwrap();
            assert_eq!(
                proof.verify_event("operation", &expected),
                Err(Error::Integrity)
            );
            tx.rollback().unwrap();
        }
        db.execute_batch("BEGIN").unwrap();
        let proof = OpenVerification::build(db, 0).unwrap();
        let writer = Connection::open(dir.path().join("open.db")).unwrap();
        writer
            .execute("UPDATE evidence_chunks SET payload=x'00'", [])
            .unwrap();
        // A WAL reader still sees its original verified snapshot.
        proof.verify_event("operation", &expected).unwrap();
        db.execute_batch("ROLLBACK").unwrap();
        assert_eq!(
            proof.verify_event("operation", &expected),
            Err(Error::Integrity)
        );
        db.execute_batch("BEGIN").unwrap();
        assert_eq!(
            proof.verify_event("operation", &expected),
            Err(Error::Integrity)
        );
        assert_eq!(proof.finish(), Err(Error::Integrity));
        assert!(OpenVerification::build(db, 0).is_err());
        db.execute_batch("ROLLBACK").unwrap();
    }

    #[test]
    fn views_and_legacy_versions_keep_exact_reads() {
        let (_dir, store, expected, _) = fixture();
        let tx = store.connection.unchecked_transaction().unwrap();
        tx.execute_batch(
            "CREATE TEMP VIEW operation_evidence AS SELECT * FROM main.operation_evidence",
        )
        .unwrap();
        let proof = OpenVerification::build(&tx, 0).unwrap();
        assert!(proof.miss_bound.is_none());
        assert!(!proof.verified_event_fits("operation", &expected).unwrap());
        proof.verify_event("operation", &expected).unwrap();
        proof.finish().unwrap();
        tx.rollback().unwrap();

        let tx = store.connection.unchecked_transaction().unwrap();
        tx.pragma_update(None, "user_version", super::super::SCHEMA_VERSION - 1)
            .unwrap();
        tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
            .unwrap();
        // Old schemas defer the physical scan until after event checks.
        let proof = OpenVerification::build(&tx, 0).unwrap();
        assert!(proof.miss_bound.is_none());
        let exact = evidence::verify_event(&tx, "operation", &expected);
        assert!(exact.is_err());
        assert_eq!(proof.verify_event("operation", &expected), exact);
        assert!(proof.finish().is_err());
    }

    #[test]
    fn repeated_references_charge_every_position_in_verified_metadata() {
        let (_dir, store, expected, _) = fixture();
        let tx = store.connection.unchecked_transaction().unwrap();
        let mut proof = OpenVerification::new(&tx).unwrap();
        // Unit boundary for verified size metadata: two unique items, three positions.
        for cost in proof.evidence_costs.values_mut() {
            *cost = evidence::MAX_OPERATION_BYTES / 3 + 1;
        }
        assert_eq!(
            proof.verify_event("operation", &expected),
            Err(Error::Limit)
        );
    }

    #[test]
    fn no_proof_capacity_still_checks_all_physical_objects_and_associations() {
        for case in 0..3 {
            let (_dir, store, _, _) = fixture();
            let tx = store.connection.unchecked_transaction().unwrap();
            let damage = match case {
                0 => "UPDATE evidence_chunks SET payload=x'00'",
                1 => "UPDATE read_archive_parts SET payload=x'00'",
                _ => "DELETE FROM operation_read_archives",
            };
            tx.execute(damage, []).unwrap();
            assert!(OpenVerification::build(&tx, 0).is_err());
            assert!(OpenVerification::build(&tx, MAX_ENTRIES).is_err());
            tx.rollback().unwrap();
            store.integrity_check().unwrap();
        }
    }
}
