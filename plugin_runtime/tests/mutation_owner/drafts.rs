#[test]
fn draft_plans_use_retained_create_and_delete_authority_without_persistence() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, package, mut worker) = fixture.start();
    let root = dir.path().join("draft-root");
    fs::create_dir(&root).unwrap();
    let relative = RelativeFilePath::parse("new.bin").unwrap();
    let body = b"draft payload";
    let digest = Some(Sha256::digest(body).into());
    let (create, mut select) = worker
        .select_mutation_create(
            root.clone(),
            relative.clone(),
            scope(Disposition::Create),
            [81; 32],
        )
        .unwrap();
    let (reference, expected) = selected(&mut select);
    assert_eq!(expected, None);
    let plan = planned(
        &mut worker
            .build_mutation_plan(create, "draft-create".into(), body.len() as u64, digest)
            .unwrap(),
    );
    let canonical = request(
        package,
        "draft-create",
        Disposition::Create,
        reference,
        Some(relative),
        None,
        body,
    );
    assert_eq!(plan.request(), canonical.request());
    assert_eq!(plan.container(), canonical.container());
    let repeated = planned(
        &mut worker
            .build_mutation_plan(create, "draft-create".into(), body.len() as u64, digest)
            .unwrap(),
    );
    assert_eq!(repeated.container(), plan.container());
    let revised = planned(
        &mut worker
            .build_mutation_plan(create, "revised-create".into(), body.len() as u64, digest)
            .unwrap(),
    );
    assert_eq!(revised.request().operation_id, "revised-create");
    let path = dir.path().join("draft-delete.bin");
    fs::write(&path, b"keep this file").unwrap();
    let (delete, mut select) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [82; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    let plan = planned(
        &mut worker
            .build_mutation_plan(delete, "draft-delete".into(), 0, None)
            .unwrap(),
    );
    let canonical = request(
        package,
        "draft-delete",
        Disposition::Delete,
        reference,
        None,
        expected,
        b"",
    );
    assert_eq!(plan.request(), canonical.request());
    assert_eq!(plan.container(), canonical.container());
    for session in [create, delete] {
        let mut history = worker.query_mutation(session).unwrap();
        assert!(matches!(
            read(&mut history),
            Ok(MutationResponse::History {
                record: None,
                staged_bytes: 0,
                durable_content: false
            })
        ));
        assert!(matches!(
            read(&mut worker.release_mutation(session).unwrap()),
            Ok(MutationResponse::Released)
        ));
    }
    assert!(!root.join("new.bin").exists());
    assert_eq!(fs::read(path).unwrap(), b"keep this file");
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
    let store = Store::open(&dir.path().join("db"), Default::default()).unwrap();
    assert!(
        store
            .lookup_io_intent(SUBJECT, "draft-create")
            .unwrap()
            .is_none()
    );
    assert!(
        store
            .lookup_io_intent(SUBJECT, "draft-delete")
            .unwrap()
            .is_none()
    );
}

#[test]
fn draft_plan_rejects_foreign_invalid_expired_released_and_prepared_changes() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let clock = Arc::clone(&fixture.clock);
    let (dir, _, mut worker) = fixture.start();
    let other = Fixture::new();
    let (_other_dir, _, mut foreign) = other.start();
    let path = dir.path().join("draft-guard.bin");
    fs::write(&path, b"unchanged").unwrap();
    let (session, mut select) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [83; 32])
        .unwrap();
    selected(&mut select);
    let used = foreign.owner_command_usage();
    let bytes = foreign.bytes();
    assert!(matches!(
        foreign.build_mutation_plan(session, "foreign".into(), 0, None),
        Err(OwnerCommandError::Closed)
    ));
    assert_eq!(foreign.owner_command_usage(), used);
    assert_eq!(foreign.bytes(), bytes);
    let used = worker.owner_command_usage();
    let bytes = worker.bytes();
    assert!(matches!(
        worker.build_mutation_plan(session, "bad/id".into(), 0, None),
        Err(OwnerCommandError::Limit)
    ));
    assert!(matches!(
        worker.build_mutation_plan(session, "oversized".into(), 16 * 1024 * 1024 + 1, None),
        Err(OwnerCommandError::Limit)
    ));
    assert!(matches!(
        worker.build_mutation_plan(session, "missing-digest".into(), 1, None),
        Err(OwnerCommandError::Limit)
    ));
    assert!(matches!(
        worker.build_mutation_plan(session, "zero-digest".into(), 1, Some([0; 32])),
        Err(OwnerCommandError::Limit)
    ));
    assert!(matches!(
        worker.build_mutation_plan(session, "bad-empty".into(), 0, Some([3; 32])),
        Err(OwnerCommandError::Limit)
    ));
    assert_eq!(worker.owner_command_usage(), used);
    assert_eq!(worker.bytes(), bytes);
    let plan = planned(
        &mut worker
            .build_mutation_plan(session, "original-draft".into(), 0, None)
            .unwrap(),
    );
    let prior = plan.container().to_vec();
    assert!(matches!(
        read(&mut worker.prepare_mutation(session, plan).unwrap()),
        Ok(MutationResponse::Prepared(_))
    ));
    assert_eq!(
        planned(
            &mut worker
                .build_mutation_plan(session, "original-draft".into(), 0, None)
                .unwrap()
        )
        .container(),
        prior,
    );
    assert!(matches!(
        read(
            &mut worker
                .build_mutation_plan(session, "different-draft".into(), 0, None)
                .unwrap()
        ),
        Err(TargetError::Mismatch)
    ));
    let (released, mut selected_handle) = worker
        .select_mutation_create(
            dir.path().to_path_buf(),
            RelativeFilePath::parse("released.bin").unwrap(),
            scope(Disposition::Create),
            [84; 32],
        )
        .unwrap();
    selected(&mut selected_handle);
    assert!(matches!(
        read(&mut worker.release_mutation(released).unwrap()),
        Ok(MutationResponse::Released)
    ));
    assert!(matches!(
        read(
            &mut worker
                .build_mutation_plan(
                    released,
                    "released-draft".into(),
                    0,
                    Some(Sha256::digest([]).into())
                )
                .unwrap()
        ),
        Err(TargetError::Missing)
    ));
    clock.store(30_001, Ordering::SeqCst);
    assert!(matches!(
        worker.build_mutation_plan(session, "original-draft".into(), 0, None),
        Err(OwnerCommandError::Closed)
    ));
    // Once the lease is stale, the owner stops accepting even the prior draft.
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
    assert_eq!(reclaim(&mut foreign).disconnect, Ok(()));
    assert_eq!(fs::read(path).unwrap(), b"unchanged");
}

#[test]
fn cancelled_or_stopped_draft_command_cannot_bind_a_plan() {
    let _serial = serial_effects();
    let mut fixture = Fixture::new();
    let (entered_tx, entered_rx) = mpsc::channel();
    let (release_tx, release_rx) = mpsc::channel();
    fixture.owner.gate = Some((entered_tx, release_rx));
    let (dir, _, mut worker) = fixture.start();
    let root = dir.path().join("cancel-draft");
    fs::create_dir(&root).unwrap();
    let (session, mut select) = worker
        .select_mutation_create(
            root.clone(),
            RelativeFilePath::parse("empty.bin").unwrap(),
            scope(Disposition::Create),
            [85; 32],
        )
        .unwrap();
    entered_rx.recv_timeout(Duration::from_secs(5)).unwrap();
    let mut draft = worker
        .build_mutation_plan(
            session,
            "cancelled-draft".into(),
            0,
            Some(Sha256::digest([]).into()),
        )
        .unwrap();
    draft.cancel();
    assert!(matches!(draft.read(), Err(OwnerCommandError::Cancelled)));
    release_tx.send(()).unwrap();
    selected(&mut select);
    let mut history = worker.query_mutation(session).unwrap();
    assert!(matches!(
        read(&mut history),
        Ok(MutationResponse::History {
            record: None,
            staged_bytes: 0,
            durable_content: false
        })
    ));
    assert!(matches!(
        read(&mut worker.release_mutation(session).unwrap()),
        Ok(MutationResponse::Released)
    ));
    assert!(!root.join("empty.bin").exists());
    worker.stop();
    assert!(matches!(
        worker.build_mutation_plan(
            session,
            "revoked-draft".into(),
            0,
            Some(Sha256::digest([]).into())
        ),
        Err(OwnerCommandError::Closed)
    ));
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}
