#[test]
fn invalid_chunk_offsets_preserve_progress_and_lost_commit_reply_is_queried() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, package, mut worker) = fixture.start();
    let root = dir.path().join("chunk-root");
    fs::create_dir(&root).unwrap();
    let relative = RelativeFilePath::parse("chunked.bin").unwrap();
    let leaf = root.join("chunked.bin");
    let bytes = (0..MAX_MUTATION_CHUNK + 11)
        .map(|n| (n % 239) as u8)
        .collect::<Vec<_>>();
    let (session, mut select) = worker
        .select_mutation_create(root, relative.clone(), scope(Disposition::Create), [33; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    assert_eq!(expected, None);
    let plan = request(
        package,
        "chunk-progress",
        Disposition::Create,
        reference,
        Some(relative),
        None,
        &bytes,
    );
    let mut prepare = worker.prepare_mutation(session, plan).unwrap();
    assert!(matches!(
        read(&mut prepare),
        Ok(MutationResponse::Prepared(_))
    ));
    let mut first = worker
        .stage_mutation_chunk(session, 0, bytes[..MAX_MUTATION_CHUNK].to_vec())
        .unwrap();
    assert!(matches!(
        read(&mut first),
        Ok(MutationResponse::Staged {
            bytes: n,
            durable: false
        }) if n == MAX_MUTATION_CHUNK as u64
    ));
    for (offset, chunk) in [
        (0, vec![0x31]),
        (MAX_MUTATION_CHUNK as u64 + 1, vec![0x32]),
        (MAX_MUTATION_CHUNK as u64, vec![0x33; 12]),
    ] {
        let mut invalid = worker.stage_mutation_chunk(session, offset, chunk).unwrap();
        assert!(matches!(read(&mut invalid), Err(TargetError::Mismatch)));
    }
    let mut history = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: Some(record),
        staged_bytes,
        durable_content,
    } = read(&mut history).unwrap()
    else {
        panic!("expected in-memory progress");
    };
    assert_eq!(record.phase(), Phase::Prepared);
    assert_eq!(staged_bytes, MAX_MUTATION_CHUNK as u64);
    assert!(!durable_content);
    assert!(!leaf.exists());

    let mut second = worker
        .stage_mutation_chunk(
            session,
            MAX_MUTATION_CHUNK as u64,
            bytes[MAX_MUTATION_CHUNK..].to_vec(),
        )
        .unwrap();
    assert!(matches!(
        read(&mut second),
        Ok(MutationResponse::Staged {
            bytes: n,
            durable: false
        }) if n == bytes.len() as u64
    ));
    let commit = worker.commit_mutation_content(session).unwrap();
    ready(&commit);
    commit.cancel();
    let mut commit = commit;
    assert!(matches!(commit.read(), Err(OwnerCommandError::Unknown)));
    let mut history = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: Some(record),
        staged_bytes,
        durable_content: true,
    } = read(&mut history).unwrap()
    else {
        panic!("lost commit response must be recovered read-only");
    };
    assert_eq!(record.phase(), Phase::Prepared);
    assert_eq!(staged_bytes, bytes.len() as u64);
    let mut effect = worker.execute_mutation(session).unwrap();
    let MutationResponse::Created(outcome) = read(&mut effect).unwrap() else {
        panic!("expected created result");
    };
    assert_eq!(outcome.result(), CreateResult::Created);
    assert_eq!(fs::read(&leaf).unwrap(), bytes);
    let mut duplicate = worker.execute_mutation(session).unwrap();
    assert!(matches!(
        read(&mut duplicate),
        Err(TargetError::AlreadyDispatched)
    ));
    let mut history = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: Some(record),
        ..
    } = read(&mut history).unwrap()
    else {
        panic!("expected observed result");
    };
    assert_eq!(record.phase(), Phase::Observed);
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}

#[test]
fn empty_create_commits_without_chunks_and_repeated_queries_do_not_append_history() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, package, mut worker) = fixture.start();
    let root = dir.path().join("empty-root");
    fs::create_dir(&root).unwrap();
    let relative = RelativeFilePath::parse("empty.bin").unwrap();
    let leaf = root.join("empty.bin");
    let (session, mut select) = worker
        .select_mutation_create(root, relative.clone(), scope(Disposition::Create), [41; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    assert_eq!(expected, None);
    let plan = request(
        package,
        "owner-empty-create",
        Disposition::Create,
        reference,
        Some(relative),
        None,
        b"",
    );
    let mut prepare = worker.prepare_mutation(session, plan).unwrap();
    let MutationResponse::Prepared(prepared) = read(&mut prepare).unwrap() else {
        panic!("expected empty Create plan");
    };
    assert_eq!(prepared.phase(), Phase::Prepared);

    let mut first = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: Some(before),
        staged_bytes: 0,
        durable_content: false,
    } = read(&mut first).unwrap()
    else {
        panic!("expected unstaged zero-byte history");
    };
    assert_eq!(before.digest(), prepared.digest());
    let mut second = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: Some(repeated),
        staged_bytes: 0,
        durable_content: false,
    } = read(&mut second).unwrap()
    else {
        panic!("expected identical precommit query");
    };
    assert_eq!(repeated.digest(), before.digest());
    assert_eq!(repeated.event_id(), before.event_id());

    // Zero bytes still require the durable content receipt, but no chunk command.
    let mut commit = worker.commit_mutation_content(session).unwrap();
    assert!(matches!(
        read(&mut commit),
        Ok(MutationResponse::Staged {
            bytes: 0,
            durable: true
        })
    ));
    for _ in 0..2 {
        let mut history = worker.query_mutation(session).unwrap();
        let MutationResponse::History {
            record: Some(record),
            staged_bytes: 0,
            durable_content: true,
        } = read(&mut history).unwrap()
        else {
            panic!("expected durable zero-byte content");
        };
        assert_eq!(record.phase(), Phase::Prepared);
        assert_eq!(record.digest(), prepared.digest());
        assert_eq!(record.event_id(), prepared.event_id());
    }

    let mut effect = worker.execute_mutation(session).unwrap();
    let MutationResponse::Created(outcome) = read(&mut effect).unwrap() else {
        panic!("expected empty Create effect");
    };
    assert_eq!(outcome.result(), CreateResult::Created);
    assert_eq!(fs::metadata(&leaf).unwrap().len(), 0);
    let mut observed_digest = None;
    for _ in 0..2 {
        let mut history = worker.query_mutation(session).unwrap();
        let MutationResponse::History {
            record: Some(record),
            staged_bytes: 0,
            durable_content: true,
        } = read(&mut history).unwrap()
        else {
            panic!("expected observed empty Create");
        };
        assert_eq!(record.phase(), Phase::Observed);
        if let Some(previous) = observed_digest {
            assert_eq!(record.digest(), previous);
        }
        observed_digest = Some(record.digest());
    }

    let exit = reclaim(&mut worker);
    assert_eq!(exit.result, Ok(()));
    assert_eq!(exit.disconnect, Ok(()));
    let store = exit.owner.host.store_local();
    let pending = store.pending(0, 10).unwrap();
    // Prepared, content receipt, Unknown and Observed: queries add no events.
    assert_eq!(pending.len(), 4);
    assert_eq!(
        store
            .lookup_io_intent(SUBJECT, "owner-empty-create")
            .unwrap()
            .unwrap()
            .digest(),
        observed_digest.unwrap()
    );
    store.integrity_check().unwrap();
}
