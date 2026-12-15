#[test]
fn chunked_create_queries_durable_history_then_deletes_on_the_original_owner() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let identity = Arc::clone(&fixture.owner.identity);
    let (dir, package, mut worker) = fixture.start();
    let root = dir.path().join("root");
    let parent = root.join("子目录");
    fs::create_dir(&root).unwrap();
    fs::create_dir(&parent).unwrap();
    let relative = RelativeFilePath::parse("子目录/新建.bin").unwrap();
    let leaf = parent.join("新建.bin");
    let bytes = (0..(MAX_MUTATION_CHUNK * 2 + 47))
        .map(|n| (n % 251) as u8)
        .collect::<Vec<_>>();
    assert!(bytes.len() > 64 * 1024);
    let (create, mut select) = worker
        .select_mutation_create(root, relative.clone(), scope(Disposition::Create), [1; 32])
        .unwrap();
    let (reference, identity_at_selection) = selected(&mut select);
    assert_eq!(identity_at_selection, None);
    assert!(!leaf.exists());
    let plan = request(
        package,
        "owner-create",
        Disposition::Create,
        reference,
        Some(relative),
        None,
        &bytes,
    );
    let mut prepare = worker.prepare_mutation(create, plan.clone()).unwrap();
    let MutationResponse::Prepared(record) = read(&mut prepare).unwrap() else {
        panic!("expected Prepared");
    };
    assert_eq!(record.phase(), Phase::Prepared);
    let mut offset = 0;
    for chunk in bytes.chunks(MAX_MUTATION_CHUNK) {
        let mut stage = worker
            .stage_mutation_chunk(create, offset as u64, chunk.to_vec())
            .unwrap();
        let MutationResponse::Staged {
            bytes: staged,
            durable,
        } = read(&mut stage).unwrap()
        else {
            panic!("expected staged progress");
        };
        offset += chunk.len();
        assert_eq!(staged, offset as u64);
        assert!(!durable);
    }
    let mut commit = worker.commit_mutation_content(create).unwrap();
    let MutationResponse::Staged {
        bytes: committed,
        durable,
    } = read(&mut commit).unwrap()
    else {
        panic!("expected durable staged response");
    };
    assert_eq!(committed, bytes.len() as u64);
    assert!(durable);
    let mut history = worker.query_mutation(create).unwrap();
    let MutationResponse::History {
        record: Some(record),
        staged_bytes,
        durable_content,
    } = read(&mut history).unwrap()
    else {
        panic!("expected prepared history");
    };
    assert_eq!(record.phase(), Phase::Prepared);
    assert_eq!(staged_bytes, bytes.len() as u64);
    assert!(durable_content);

    let mut effect = worker.execute_mutation(create).unwrap();
    let MutationResponse::Created(outcome) = read(&mut effect).unwrap() else {
        panic!("expected Create outcome");
    };
    assert_eq!(outcome.result(), CreateResult::Created);
    assert_eq!(fs::read(&leaf).unwrap(), bytes);
    assert!(matches!(
        read(
            &mut worker
                .build_mutation_plan(
                    create,
                    "owner-create".into(),
                    bytes.len() as u64,
                    Some(Sha256::digest(&bytes).into())
                )
                .unwrap()
        ),
        Err(TargetError::Missing)
    ));
    let mut history = worker.query_mutation(create).unwrap();
    let MutationResponse::History {
        record: Some(record),
        durable_content: true,
        ..
    } = read(&mut history).unwrap()
    else {
        panic!("expected observed create history");
    };
    assert_eq!(record.phase(), Phase::Observed);

    let (delete, mut select) = worker
        .select_mutation_existing(leaf.clone(), scope(Disposition::Delete), [2; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    let plan = request(
        package,
        "owner-delete",
        Disposition::Delete,
        reference,
        None,
        expected,
        b"",
    );
    let mut prepare = worker.prepare_mutation(delete, plan).unwrap();
    assert!(matches!(
        read(&mut prepare),
        Ok(MutationResponse::Prepared(_))
    ));
    let mut effect = worker.execute_mutation(delete).unwrap();
    let MutationResponse::Deleted(outcome) = read(&mut effect).unwrap() else {
        panic!("expected Delete outcome");
    };
    assert_eq!(outcome.result(), DeleteResult::Deleted);
    assert!(!leaf.exists());
    assert!(matches!(
        read(
            &mut worker
                .build_mutation_plan(delete, "owner-delete".into(), 0, None)
                .unwrap()
        ),
        Err(TargetError::Missing)
    ));
    let mut history = worker.query_mutation(delete).unwrap();
    let MutationResponse::History {
        record: Some(record),
        ..
    } = read(&mut history).unwrap()
    else {
        panic!("expected observed delete history");
    };
    assert_eq!(record.phase(), Phase::Observed);

    let exit = reclaim(&mut worker);
    assert_eq!(exit.result, Ok(()));
    assert_eq!(exit.maintenance, Ok(()));
    assert_eq!(exit.disconnect, Ok(()));
    assert!(Arc::ptr_eq(&identity, &exit.owner.identity));
    drop(exit);
    let reopened = Store::open(&dir.path().join("db"), Default::default()).unwrap();
    assert_eq!(
        reopened
            .lookup_io_intent(SUBJECT, "owner-create")
            .unwrap()
            .unwrap()
            .phase(),
        Phase::Observed
    );
    assert_eq!(
        reopened
            .lookup_io_intent(SUBJECT, "owner-delete")
            .unwrap()
            .unwrap()
            .phase(),
        Phase::Observed
    );
}

#[test]
fn queued_replace_returns_original_effect_and_reconciles_without_replay() {
    let _serial = serial_effects();
    for bytes in [Vec::new(), vec![0, 255, 13, 10, 1, 0, 128]] {
        let fixture = Fixture::new();
        let identity = Arc::clone(&fixture.owner.identity);
        let (dir, package, mut worker) = fixture.start();
        let path = dir.path().join("replace-queued.bin");
        let alias = dir.path().join("original-alias.bin");
        fs::write(&path, b"original queue bytes").unwrap();
        fs::hard_link(&path, &alias).unwrap();
        let (session, mut select) = worker
            .select_mutation_existing(path.clone(), scope(Disposition::Replace), [73; 32])
            .unwrap();
        let (reference, expected) = selected(&mut select);
        assert!(expected.is_some());
        let plan = request(
            package,
            "owner-queued-replace",
            Disposition::Replace,
            reference,
            None,
            expected,
            &bytes,
        );
        assert!(matches!(
            read(&mut worker.prepare_mutation(session, plan.clone()).unwrap()),
            Ok(MutationResponse::Prepared(_))
        ));
        if !bytes.is_empty() {
            assert!(matches!(
                read(
                    &mut worker
                        .stage_mutation_chunk(session, 0, bytes.clone())
                        .unwrap()
                ),
                Ok(MutationResponse::Staged { durable: false, .. })
            ));
        }
        let MutationResponse::Staged {
            bytes: staged,
            durable: true,
        } = read(&mut worker.commit_mutation_content(session).unwrap()).unwrap()
        else {
            panic!("expected durable replacement content");
        };
        assert_eq!(staged, bytes.len() as u64);
        let MutationResponse::Replaced(outcome) =
            read(&mut worker.execute_mutation(session).unwrap()).unwrap()
        else {
            panic!("queue lost the original replacement response");
        };
        assert_eq!(outcome.result(), ReplaceResult::Replaced);
        assert_eq!(outcome.operation_id(), "owner-queued-replace");
        assert_eq!(fs::read(&path).unwrap(), bytes);
        assert_eq!(fs::read(&alias).unwrap(), b"original queue bytes");
        let MutationResponse::History {
            record: Some(observed),
            durable_content: true,
            staged_bytes,
        } = read(&mut worker.query_mutation(session).unwrap()).unwrap()
        else {
            panic!("missing durable replacement history");
        };
        assert_eq!(observed.phase(), Phase::Observed);
        assert_eq!(staged_bytes, bytes.len() as u64);
        assert!(matches!(
            read(&mut worker.execute_mutation(session).unwrap()),
            Err(TargetError::AlreadyDispatched)
        ));
        let MutationResponse::Reconciled {
            record: Some(history),
            outcome: Some(recovered),
        } = read(&mut worker.reconcile_mutation(plan).unwrap()).unwrap()
        else {
            panic!("missing original replacement reconciliation");
        };
        assert_eq!(history.digest(), observed.digest());
        assert_eq!(history.event_id(), observed.event_id());
        let MutationOutcome::Replaced(recovered) = *recovered else {
            panic!("reconciliation changed the effect kind");
        };
        assert_eq!(recovered.container(), outcome.container());
        assert!(matches!(
            read(&mut worker.release_mutation(session).unwrap()),
            Ok(MutationResponse::Released)
        ));
        let exit = reclaim(&mut worker);
        assert_eq!(exit.disconnect, Ok(()));
        assert!(Arc::ptr_eq(&exit.owner.identity, &identity));
        assert_eq!(fs::read(&path).unwrap(), bytes);
        exit.owner.host.store_local().integrity_check().unwrap();
    }
}

#[test]
fn unstaged_replace_stays_prepared_without_changing_selected_file() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, package, mut worker) = fixture.start();
    let path = dir.path().join("replace.bin");
    fs::write(&path, b"original bytes").unwrap();
    let (session, mut select) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Replace), [3; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    let replacement = b"replacement requires durable content";
    let plan = request(
        package,
        "owner-replace",
        Disposition::Replace,
        reference,
        None,
        expected,
        replacement,
    );
    let mut prepare = worker.prepare_mutation(session, plan).unwrap();
    assert!(matches!(
        read(&mut prepare),
        Ok(MutationResponse::Prepared(_))
    ));
    let mut effect = worker.execute_mutation(session).unwrap();
    assert!(matches!(
        read(&mut effect),
        Err(TargetError::Persistence(
            morrow_core::Error::EvidenceUnavailable
        ))
    ));
    let mut history = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: Some(record),
        durable_content: false,
        ..
    } = read(&mut history).unwrap()
    else {
        panic!("expected Prepared history");
    };
    assert_eq!(record.phase(), Phase::Prepared);
    let mut release = worker.release_mutation(session).unwrap();
    assert!(matches!(read(&mut release), Ok(MutationResponse::Released)));
    assert_eq!(fs::read(path).unwrap(), b"original bytes");
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}
