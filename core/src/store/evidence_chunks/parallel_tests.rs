use super::*;
use crate::{
    plugin_package::{Package, proto::TransformHandler},
    task::{Invocation, Transform},
};

#[cfg(not(target_arch = "wasm32"))]
#[test]
fn distinct_parents_use_covering_indexes_and_preserve_link_failures() {
    let mut db = Connection::open_in_memory().unwrap();
    db.pragma_update(None, "foreign_keys", false).unwrap();
    db.execute_batch(super::super::evidence::SCHEMA).unwrap();
    db.execute_batch(SCHEMA).unwrap();
    assert!(!indexed_links(&db).unwrap());
    let tx = db.transaction().unwrap();
    assert!(indexed_links(&tx).unwrap());
    let plan = tx
        .prepare(&format!("EXPLAIN QUERY PLAN {CHECK_DISTINCT_LINKS}"))
        .unwrap()
        .query_map([], |r| r.get::<_, String>(3))
        .unwrap()
        .collect::<rusqlite::Result<Vec<_>>>()
        .unwrap()
        .join("\n");
    assert!(
        plan.contains("COVERING INDEX sqlite_autoindex_task_evidence_chunks_1"),
        "{plan}"
    );
    assert!(
        plan.contains("COVERING INDEX task_evidence_chunks_digest"),
        "{plan}"
    );
    assert!(!plan.contains("TEMP B-TREE"), "{plan}");

    let check = |missing| {
        for query in [CHECK_ALL_LINKS, CHECK_DISTINCT_LINKS] {
            let n: i64 = tx.query_row(query, [], |r| r.get(0)).unwrap();
            assert_eq!(n != 0, missing);
        }
    };
    check(false);
    tx.execute_batch(
        "INSERT INTO task_evidence_chunks VALUES
        (zeroblob(32),0,zeroblob(32)),(zeroblob(32),1,zeroblob(32)),
        (zeroblob(32),2,zeroblob(32));",
    )
    .unwrap();
    check(true);
    tx.execute("INSERT INTO task_evidence VALUES (zeroblob(32),x'00')", [])
        .unwrap();
    check(true);
    tx.execute(
        "INSERT INTO evidence_chunks VALUES (zeroblob(32),x'00')",
        [],
    )
    .unwrap();
    check(false);
    tx.execute(
        "INSERT INTO task_evidence_chunks VALUES (?1,0,zeroblob(32))",
        [[1u8; 32]],
    )
    .unwrap();
    check(true);
    assert_eq!(
        verify(&tx, |_, _| panic!("dangling reference")),
        Err(Error::Integrity)
    );
    tx.execute_batch("CREATE TEMP VIEW task_evidence AS SELECT * FROM main.task_evidence")
        .unwrap();
    assert!(!indexed_links(&tx).unwrap());
    tx.execute_batch("DROP VIEW temp.task_evidence; DROP INDEX task_evidence_chunks_digest")
        .unwrap();
    assert!(!indexed_links(&tx).unwrap());
}

// Synthetic observations qualify the verifier, not execution of a plugin.
pub(in crate::store) fn fixture() -> ([u8; 32], Vec<u8>) {
    let module = b"\0asm\x01\0\0\0";
    let package = Package::build(
        Package::manifest_for_transform(
            "test.parallel-evidence",
            "1.0.0",
            module,
            vec![TransformHandler {
                handler: "convert".into(),
                input_type: "bytes".into(),
                output_type: "bytes".into(),
                max_input_bytes: 65536,
                max_output_bytes: 65536,
            }],
        ),
        module,
    )
    .unwrap();
    let input = Invocation::new_transform(
        "parallel-evidence",
        Transform {
            handler: "convert".into(),
            input_type: "bytes".into(),
            output_type: "bytes".into(),
            input: vec![1],
        },
    )
    .unwrap();
    let evidence = task_evidence::encode(task_evidence::proto::TaskEvidence {
        schema_version: 1,
        package_archive: package.archive().to_vec(),
        invocation: input.bytes().to_vec(),
        budget: Some(task_evidence::proto::ExecutionBudget {
            fuel: 100000,
            memory_bytes: 65536,
            host_calls: 4,
        }),
        backend: task_evidence::BACKEND.into(),
        completion: input.output_completion(&[2]).unwrap(),
        fault: 0,
        exit_code: Some(0),
        observed_host_calls: 0,
        fuel_remaining: 90000,
        batch: None,
    })
    .unwrap();
    (evidence.digest(), evidence.container().to_vec())
}

fn assembled((id, bytes): ([u8; 32], Vec<u8>)) -> Assembled {
    let expected = Sha256::digest(&bytes).into();
    Assembled {
        id,
        bytes,
        expected,
    }
}

impl BatchVerifier {
    fn verify_batch(&mut self, batch: &mut [([u8; 32], Vec<u8>)]) -> Result<Vec<usize>> {
        let mut items = batch.iter().cloned().map(assembled);
        let mut costs = Vec::new();
        while let Some(first) = items.next() {
            self.verify_next(first, || Ok(items.next()), &mut |_, cost| costs.push(cost))?;
        }
        Ok(costs)
    }
}

fn verify_batch(batch: &[([u8; 32], Vec<u8>)], version: i64) -> Result<Vec<usize>> {
    with_verifier(version, 2, |verifier| {
        verifier.verify_batch(&mut batch.to_vec())
    })
}

#[test]
fn scan_matches_owned_for_archive_order_unknown_fields_and_damage() {
    let version = super::super::SCHEMA_VERSION;
    let (id, bytes) = fixture();
    let original = task_evidence::decode(&bytes, id).unwrap();
    let mut data = original.data().clone();
    let archive = std::mem::take(&mut data.package_archive);
    let mut field = Vec::new();
    prost::encoding::bytes::encode(2, &archive, &mut field);
    let rest = data.encode_to_vec();
    let mut unknown = Vec::new();
    prost::encoding::bytes::encode(100, &vec![42; 65536], &mut unknown);
    let before = [&field[..], &rest].concat();
    let after = [&rest[..], &field].concat();
    let mut decoder = EvidenceDecoder::default();
    let mut compare = |raw: &[u8], valid: bool| {
        let id: [u8; 32] = Sha256::digest(raw).into();
        let mut bytes = envelope::pack(b"MORROWE1", raw, task_evidence::MAX_RAW_BYTES).unwrap();
        let owned = decode_container(&bytes, id, version, &mut EvidenceDecoder::default())
            .map(|e| e.raw().len() + e.container().len());
        assert_eq!(owned.is_ok(), valid);
        assert_eq!(scan_cost(&bytes, id, version, &mut decoder), owned);
        let mut wrong = id;
        wrong[31] ^= 1;
        assert_eq!(
            scan_cost(&bytes, wrong, version, &mut decoder),
            Err(Error::Integrity)
        );
        bytes[18] ^= 1;
        assert_eq!(
            scan_cost(&bytes, id, version, &mut decoder),
            Err(Error::Integrity)
        );
        bytes[18] ^= 1;
        assert_eq!(scan_cost(&bytes, id, version, &mut decoder), owned);
    };
    for raw in [original.raw(), &before, &after] {
        compare(raw, true);
        compare(&[&unknown[..], raw, &unknown].concat(), true);
    }
    compare(&rest, false); // no package
    compare(&[&before[..], &field].concat(), false); // duplicate after valid archive
    compare(&[&field[..], &rest, &[0x08, 1]].concat(), false); // duplicate version
    compare(&[&field[..], &rest, &[0x12, 0x81]].concat(), false);
    compare(&[&[0x12, 0][..], &rest].concat(), false); // empty
    compare(&[&[0x10, 0][..], &rest].concat(), false); // wrong wire type
    compare(&[&unknown[..], &before, &[0xff]].concat(), false);
    let mut corrupt = field.clone();
    *corrupt.last_mut().unwrap() ^= 1;
    compare(&[&unknown[..], &corrupt, &rest].concat(), false);
    data.fuel_remaining = u64::MAX;
    compare(
        &[&unknown[..], &field, &data.encode_to_vec()].concat(),
        false,
    );
    compare(&[&unknown[..], &before].concat(), true);
}

#[test]
fn scan_preserves_batch_version_limits_after_digest_validation() {
    let (id, bytes) = fixture();
    let single = task_evidence::decode(&bytes, id).unwrap();
    let data = single.data();
    let limit = task_evidence::MAX_LEGACY_BATCH_INTENT_BYTES;
    for size in [limit, limit + 1] {
        let batch = task_evidence::encode(task_evidence::proto::TaskEvidence {
            schema_version: task_evidence::BATCH_VERSION,
            package_archive: data.package_archive.clone(),
            batch: Some(task_evidence::proto::Batch {
                intent_type: "test.intent".into(),
                intent: vec![1; size],
                total_fuel: data.budget.as_ref().unwrap().fuel,
                observations: vec![task_evidence::proto::Observation {
                    invocation: data.invocation.clone(),
                    budget: data.budget,
                    backend: data.backend.clone(),
                    completion: data.completion.clone(),
                    fault: data.fault,
                    exit_code: data.exit_code,
                    observed_host_calls: data.observed_host_calls,
                    fuel_remaining: data.fuel_remaining,
                }],
            }),
            ..Default::default()
        })
        .unwrap();
        let mut decoder = EvidenceDecoder::default();
        let mut scan = |version, id| scan_cost(batch.container(), id, version, &mut decoder);
        let expected = Ok(batch.container().len() + batch.raw().len());
        assert_eq!(scan(8, id), Err(Error::Integrity));
        assert_eq!(scan(8, batch.digest()), Err(Error::UnsupportedVersion));
        if size > limit {
            assert_eq!(scan(9, batch.digest()), Err(Error::UnsupportedVersion));
        } else {
            assert_eq!(scan(9, batch.digest()), expected);
        }
        assert_eq!(scan(10, batch.digest()), expected);
    }
}

#[test]
fn multiple_pairs_and_odd_tail_match_serial_costs_and_visit_order() {
    let mut db = Connection::open_in_memory().unwrap();
    db.execute_batch(super::super::evidence::SCHEMA).unwrap();
    db.execute_batch(SCHEMA).unwrap();
    let version = super::super::SCHEMA_VERSION;
    db.pragma_update(None, "user_version", version).unwrap();
    let tx = db.transaction().unwrap();
    let (id, bytes) = fixture();
    let mut data = task_evidence::decode(&bytes, id).unwrap().data().clone();
    for n in 1..=10 {
        data.fuel_remaining -= 1;
        let evidence = task_evidence::encode(data.clone()).unwrap();
        write(&tx, &evidence, false).unwrap();
        if n < 9 {
            continue;
        }
        let mut serial = Vec::new();
        with_verifier(version, 1, |v| {
            verify_rows(&tx, v, |id, cost| serial.push((id, cost)))
        })
        .unwrap();
        assert_eq!(serial.len(), n);
        let mut parallel = Vec::new();
        with_verifier(version, 2, |v| {
            verify_rows(&tx, v, |id, cost| parallel.push((id, cost)))?;
            #[cfg(not(target_arch = "wasm32"))]
            if let Some(worker) = &v.worker {
                assert_eq!(worker.requests, n.div_ceil(2));
            }
            Ok(())
        })
        .unwrap();
        assert_eq!(parallel, serial);
        let mut observed = Vec::new();
        verify(&tx, |id, cost| observed.push((id, cost))).unwrap();
        assert_eq!(observed, serial);
    }
    // Even when the visitor invalidates the snapshot, the worker must
    // finish before the connection returns to its owner.
    let mut visited = 0;
    let result = with_verifier(version, 2, |v| {
        verify_rows(&tx, v, |_, _| {
            visited += 1;
            if visited == 1 {
                tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
                    .unwrap();
            }
        })
    });
    assert_eq!(result, Err(Error::Integrity));
    assert_eq!(visited, 2);
}

#[test]
fn physical_errors_precede_decodes_and_drain_every_pending_result() {
    let version = super::super::SCHEMA_VERSION;
    let good = fixture();
    let mut short = good.clone();
    short.1.truncate(12);
    let decode_error = task_evidence::decode(&short.1, short.0).unwrap_err();
    assert_ne!(decode_error, Error::Integrity);
    let damaged = || {
        let mut bad = assembled(good.clone());
        bad.expected[0] ^= 1;
        bad
    };
    let check = |v: &mut BatchVerifier| -> Result<()> {
        let mut visits = Vec::new();
        let mut visit = |id, cost| visits.push((id, cost));
        // First physical digest before a later SQL failure.
        assert_eq!(
            v.verify_next(damaged(), || Err(Error::Storage), &mut visit),
            Err(Error::Integrity)
        );
        // A later SQL or physical failure before a first logical error.
        assert_eq!(
            v.verify_next(assembled(short.clone()), || Err(Error::Storage), &mut visit),
            Err(Error::Storage)
        );
        assert_eq!(
            v.verify_next(assembled(short.clone()), || Ok(Some(damaged())), &mut visit),
            Err(Error::Integrity)
        );
        assert_eq!(
            v.verify_next(assembled(good.clone()), || Ok(Some(damaged())), &mut visit),
            Err(Error::Integrity)
        );
        assert_eq!(
            v.verify_next(assembled(short.clone()), || Ok(None), &mut visit),
            Err(decode_error.clone())
        );
        assert!(visits.is_empty());
        v.verify_next(
            assembled(good.clone()),
            || Ok(Some(assembled(good.clone()))),
            &mut |id, cost| visits.push((id, cost)),
        )?;
        assert_eq!(visits.len(), 2);
        assert_eq!(visits[0], visits[1]);
        assert_eq!(visits[0].0, good.0);
        Ok(())
    };
    with_verifier(version, 2, check).unwrap();
    check(&mut BatchVerifier {
        version,
        batch_size: 2,
        local: EvidenceDecoder::default(),
        #[cfg(not(target_arch = "wasm32"))]
        worker: None,
    })
    .unwrap();
}

#[test]
fn reused_lanes_preserve_first_error_and_discard_bad_pair() {
    let version = super::super::SCHEMA_VERSION;
    let valid = fixture();
    let mut bad_id = valid.clone();
    bad_id.0[0] ^= 1;
    let mut truncated = valid.clone();
    truncated.1.truncate(12);
    let errors = [&bad_id, &truncated].map(|item| {
        decode_container(&item.1, item.0, version, &mut EvidenceDecoder::default()).unwrap_err()
    });
    assert_ne!(errors[0], errors[1]);
    let check = |v: &mut BatchVerifier| -> Result<()> {
        let pair = || [valid.clone(), valid.clone()];
        let costs = v.verify_batch(&mut pair())?;
        for (first, second, error) in [
            (&bad_id, &truncated, &errors[0]),
            (&truncated, &bad_id, &errors[1]),
            (&valid, &bad_id, &errors[0]),
            (&truncated, &valid, &errors[1]),
        ] {
            let mut damaged = [first.clone(), second.clone()];
            assert_eq!(&v.verify_batch(&mut damaged).unwrap_err(), error);
            assert_eq!(v.verify_batch(&mut pair())?, costs);
        }
        Ok(())
    };
    with_verifier(version, 2, check).unwrap();
    // Exercise the same two-entry serial path as failure to spawn.
    check(&mut BatchVerifier {
        version,
        batch_size: 2,
        local: EvidenceDecoder::default(),
        #[cfg(not(target_arch = "wasm32"))]
        worker: None,
    })
    .unwrap();
}

#[cfg(not(target_arch = "wasm32"))]
#[test]
fn early_return_and_unwind_disconnect_both_worker_waits() {
    let version = super::super::SCHEMA_VERSION;
    for submitted in [false, true] {
        let run = |unwind: bool| -> Result<()> {
            with_verifier(version, 2, |v| {
                if submitted && let Some(worker) = &v.worker {
                    worker.input.send(assembled(fixture())).unwrap();
                }
                if unwind {
                    panic!("synthetic scan interruption");
                }
                Err(Error::Storage)
            })
        };
        assert_eq!(run(false), Err(Error::Storage));
        assert!(std::panic::catch_unwind(|| run(true)).is_err());
    }
}

#[test]
fn same_package_never_reuses_observations_or_accepts_unverified_bytes() {
    let (id, container) = fixture();
    let mut decoder = EvidenceDecoder::default();
    let first = decoder.decode(&container, id).unwrap();
    let mut data = first.data().clone();
    data.fuel_remaining -= 1;
    let second = task_evidence::encode(data.clone()).unwrap();
    assert_ne!(second.digest(), id);
    let decoded = decoder.decode(second.container(), second.digest()).unwrap();
    assert_eq!(decoded.raw(), second.raw());
    assert_eq!(decoded.data().fuel_remaining, data.fuel_remaining);
    assert_eq!(
        decoder.decode(second.container(), id).unwrap_err(),
        Error::Integrity
    );
    let mut bad_header = second.container().to_vec();
    bad_header[18] ^= 1;
    assert_eq!(
        decoder.decode(&bad_header, second.digest()).unwrap_err(),
        Error::Integrity
    );
    for damage_package in [false, true] {
        let mut bad = data.clone();
        if damage_package {
            *bad.package_archive.last_mut().unwrap() ^= 1;
        } else {
            bad.fuel_remaining = bad.budget.as_ref().unwrap().fuel + 1;
        }
        let raw = bad.encode_to_vec();
        let bytes = envelope::pack(b"MORROWE1", &raw, task_evidence::MAX_RAW_BYTES).unwrap();
        let digest = Sha256::digest(&raw).into();
        assert_eq!(
            decoder.decode(&bytes, digest).unwrap_err(),
            task_evidence::decode(&bytes, digest).unwrap_err()
        );
    }
    assert!(decoder.decode(&container, id).is_ok());
}

#[test]
fn borrowed_chunk_matches_owned_for_reordered_fields_and_damage() {
    fn owned(bytes: &[u8], id: [u8; 32]) -> Result<Vec<u8>> {
        let raw = envelope::unpack(CHUNK_MAGIC, bytes, MAX_CHUNK_RAW)?;
        preflight(&raw, false)?;
        let value = proto::Chunk::decode(raw.as_slice()).map_err(invalid)?;
        if value.schema_version != 1 {
            return Err(Error::UnsupportedVersion);
        }
        if value.payload.is_empty() || value.payload.len() > CHUNK_BYTES {
            return Err(Error::Limit);
        }
        if digest(&value.sha256)? != id || Sha256::digest(&value.payload).as_slice() != id {
            return Err(Error::Integrity);
        }
        Ok(value.payload)
    }
    let db = Connection::open_in_memory().unwrap();
    db.execute_batch(super::super::evidence::SCHEMA).unwrap();
    db.execute_batch(SCHEMA).unwrap();
    let mut buffer = Vec::new();
    let mut compare = |id: [u8; 32], raw: &[u8], expected: Result<&[u8]>| {
        let bytes = envelope::pack(CHUNK_MAGIC, raw, MAX_CHUNK_RAW).unwrap();
        db.execute(
            "INSERT OR REPLACE INTO evidence_chunks VALUES(?1,?2)",
            params![id.as_slice(), &bytes],
        )
        .unwrap();
        let actual = chunk(&db, id, &mut buffer).map(Option::unwrap);
        assert_eq!(actual, expected);
        assert_eq!(actual.map(<[u8]>::to_vec), owned(&bytes, id));
        assert!(buffer.capacity() <= MAX_CHUNK_RAW);
        buffer.as_ptr()
    };
    let full = vec![0x5a; CHUNK_BYTES];
    let key = Sha256::digest(&full);
    let raw = proto::Chunk {
        schema_version: 1,
        sha256: key.to_vec(),
        payload: full.clone(),
    }
    .encode_to_vec();
    let allocation = compare(key.into(), &raw, Ok(&full));
    let id: [u8; 32] = Sha256::digest(b"abc").into();
    let header = [&[8, 1, 18, 32][..], &id].concat();
    let field = &b"\x1a\x03abc"[..];
    let unknown = &[0x22, 1, 5][..];
    for raw in [
        [field, unknown, &header].concat(),
        [&header[..2], field, &header[2..], unknown].concat(),
        [unknown, &header, field].concat(),
    ] {
        assert_eq!(compare(id, &raw, Ok(b"abc")), allocation);
    }
    compare(id, &[], Err(Error::UnsupportedVersion));
    compare(id, &header, Err(Error::Limit));
    compare(id, &[8, 1, 26, 0], Err(Error::Limit));
    compare(
        id,
        &[&header[..], b"\x1a\x03abd"].concat(),
        Err(Error::Integrity),
    );
    compare(
        id,
        &[field, field].concat(),
        Err(Error::Invalid("duplicate physical field")),
    );
    compare(
        id,
        &[field, &[0x22, 2, 1]].concat(),
        Err(Error::Invalid("physical field length")),
    );
}

#[test]
fn borrowed_chunk_distinguishes_missing_limit_storage_and_envelope_errors() {
    let db = Connection::open_in_memory().unwrap();
    db.execute_batch("CREATE TABLE evidence_chunks(digest BLOB PRIMARY KEY, payload)")
        .unwrap();
    let id = [1_u8; 32];
    let mut buffer = Vec::new();
    assert_eq!(chunk(&db, id, &mut buffer), Ok(None));
    db.execute(
        "INSERT INTO evidence_chunks VALUES(?1,NULL)",
        [id.as_slice()],
    )
    .unwrap();
    assert_eq!(chunk(&db, id, &mut buffer), Err(Error::Limit));
    db.execute(
        "UPDATE evidence_chunks SET payload=zeroblob(?1)",
        [(MAX_CHUNK_CONTAINER + 1) as i64],
    )
    .unwrap();
    assert_eq!(chunk(&db, id, &mut buffer), Err(Error::Limit));
    db.execute("UPDATE evidence_chunks SET payload='text'", [])
        .unwrap();
    assert_eq!(chunk(&db, id, &mut buffer), Err(Error::Storage));
    db.execute("UPDATE evidence_chunks SET payload=x'00'", [])
        .unwrap();
    assert_eq!(
        chunk(&db, id, &mut buffer),
        Err(Error::Invalid("container header"))
    );
}

#[test]
fn scan_reads_prepare_lazily_and_rebind_after_errors() {
    let mut db = Connection::open_in_memory().unwrap();
    db.execute_batch(super::super::evidence::SCHEMA).unwrap();
    db.execute_batch(SCHEMA).unwrap();
    let tx = db.transaction().unwrap();
    let mut reads = Reads::default();
    let mut buffer = Vec::new();
    let mut scratch = reuse::Scratch::default();
    let (id, bytes) = fixture();
    assert!(
        assemble(&tx, &mut reads, id, None, &mut scratch, &mut buffer)
            .unwrap()
            .is_none()
    );
    assert!(reads.recipes.is_some() && reads.positions.is_none() && reads.chunks.is_none());
    let original = task_evidence::decode(&bytes, id).unwrap();
    write(&tx, &original, false).unwrap();
    let mut load = || {
        assemble(&tx, &mut reads, id, None, &mut scratch, &mut buffer)?
            .ok_or(Error::Integrity)?
            .check()
    };
    assert_eq!(load(), Ok(bytes.clone()));
    tx.execute("UPDATE task_evidence_chunks SET ordinal=2", [])
        .unwrap();
    assert_eq!(load(), Err(Error::Integrity));
    tx.execute("UPDATE task_evidence_chunks SET ordinal=0", [])
        .unwrap();
    assert_eq!(load(), Ok(bytes));
    assert!(reads.positions.is_some() && reads.chunks.is_some());
    assert_eq!(
        read_chunk(&tx, &mut reads.chunks, [0; 32], &mut buffer),
        Ok(None)
    );
}

#[test]
fn nonmemoized_scan_still_requires_its_original_transaction() {
    let db = Connection::open_in_memory().unwrap();
    db.execute_batch(super::super::evidence::SCHEMA).unwrap();
    db.execute_batch(SCHEMA).unwrap();
    db.execute_batch(
        "CREATE TEMP VIEW evidence_chunks AS SELECT * FROM main.evidence_chunks; BEGIN",
    )
    .unwrap();
    assert!(!stable_chunks(&db));
    let result = scan_rows(&db, |_, _| {
        db.execute_batch("ROLLBACK").unwrap();
        Ok(())
    });
    assert_eq!(result, Err(Error::Integrity));
}

#[test]
fn shadowed_table_metadata_disables_physical_reuse() {
    for schema in ["main", "temp"] {
        let mut db = Connection::open_in_memory().unwrap();
        db.execute_batch(super::super::evidence::SCHEMA).unwrap();
        db.execute_batch(SCHEMA).unwrap();
        let tx = db.transaction().unwrap();
        assert!(stable_chunks(&tx));
        tx.execute_batch(&format!(
            "CREATE TABLE {schema}.pragma_table_list(schema, name, type, strict);
            INSERT INTO {schema}.pragma_table_list VALUES('main','evidence_chunks','table',1)"
        ))
        .unwrap();
        assert!(!stable_chunks(&tx));
        #[cfg(not(target_arch = "wasm32"))]
        assert!(!indexed_links(&tx).unwrap());
        verify(&tx, |_, _| {}).unwrap();
    }
}

#[test]
fn retained_chunks_are_bounded_and_every_position_is_still_checked() {
    let mut db = Connection::open_in_memory().unwrap();
    db.execute_batch(super::super::evidence::SCHEMA).unwrap();
    db.execute_batch(SCHEMA).unwrap();
    assert!(!stable_chunks(&db));
    let tx = db.transaction().unwrap();
    assert!(stable_chunks(&tx));
    let (id, bytes) = fixture();
    let original = task_evidence::decode(&bytes, id).unwrap();
    write(&tx, &original, false).unwrap();
    let mut cache = VerifiedChunks::new();
    for _ in 0..2 {
        assert_eq!(
            read_container(&tx, id, Some(&mut cache)).unwrap().unwrap(),
            bytes
        );
    }
    assert_eq!(cache.len(), 1);
    let key: [u8; 32] = Sha256::digest(&bytes).into();
    assert_eq!(&*cache[&key], bytes.as_slice());
    cache.insert(key, bytes[..bytes.len() - 1].into());
    assert_eq!(
        read_container(&tx, id, Some(&mut cache)),
        Err(Error::Integrity)
    );
    cache.insert(key, vec![0; bytes.len()].into_boxed_slice());
    assert_eq!(
        read_container(&tx, id, Some(&mut cache)),
        Err(Error::Integrity)
    );
    cache.clear();
    for i in 0..MAX_VERIFIED_CHUNKS {
        cache.insert([i as u8; 32], Box::new([0]));
    }
    assert_eq!(
        read_container(&tx, id, Some(&mut cache)).unwrap().unwrap(),
        bytes
    );
    assert_eq!(cache.len(), MAX_VERIFIED_CHUNKS);
    tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
        .unwrap();
    assert!(read_container(&tx, id, Some(&mut cache)).is_err());
    assert!(verify(&tx, |_, _| {}).is_err());
}

#[test]
fn physical_scan_fails_on_a_visitor_write_and_never_reuses_an_older_transaction() {
    let mut db = Connection::open_in_memory().unwrap();
    db.execute_batch(super::super::evidence::SCHEMA).unwrap();
    db.execute_batch(SCHEMA).unwrap();
    let (id, bytes) = fixture();
    let tx = db.transaction().unwrap();
    write(&tx, &task_evidence::decode(&bytes, id).unwrap(), false).unwrap();
    verify(&tx, |_, _| {}).unwrap();
    tx.commit().unwrap();
    let tx = db.transaction().unwrap();
    assert_eq!(
        verify(&tx, |_, _| {
            tx.execute("UPDATE evidence_chunks SET payload=x'00'", [])
                .unwrap();
        }),
        Err(Error::Integrity)
    );
    tx.commit().unwrap();
    let tx = db.transaction().unwrap();
    assert!(verify(&tx, |_, _| {}).is_err());
    tx.execute_batch("CREATE TEMP VIEW evidence_chunks AS SELECT * FROM main.evidence_chunks")
        .unwrap();
    assert!(!stable_chunks(&tx));
}

#[test]
fn parallel_batch_matches_serial_and_rejects_errors_on_either_lane() {
    let valid = fixture();
    assert!(verify_batch(&[], super::super::SCHEMA_VERSION).is_ok());
    assert!(verify_batch(std::slice::from_ref(&valid), super::super::SCHEMA_VERSION).is_ok());
    assert!(
        verify_batch(
            &[valid.clone(), valid.clone()],
            super::super::SCHEMA_VERSION
        )
        .is_ok()
    );
    for index in 0..2 {
        for truncated in [false, true] {
            let mut batch = [valid.clone(), valid.clone()];
            if truncated {
                batch[index].1.truncate(12);
            } else {
                batch[index].0[0] ^= 1;
            }
            let expected = decode_container(
                &batch[index].1,
                batch[index].0,
                super::super::SCHEMA_VERSION,
                &mut EvidenceDecoder::default(),
            )
            .err()
            .unwrap();
            assert_eq!(
                verify_batch(&batch, super::super::SCHEMA_VERSION),
                Err(expected)
            );
        }
    }
    // Failure must not poison a future batch or leave work running against it.
    assert!(verify_batch(&[valid.clone(), valid], super::super::SCHEMA_VERSION).is_ok());
}
