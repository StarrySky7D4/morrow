#[test]
fn foreign_worker_session_is_rejected_without_its_budget_charge() {
    let _serial = serial_effects();
    let first = Fixture::new();
    let second = Fixture::new();
    let (dir, _, mut a) = first.start();
    let (_other_dir, _, mut b) = second.start();
    let path = dir.path().join("foreign.bin");
    fs::write(&path, b"do not touch").unwrap();
    let (session, mut selected_handle) = a
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [4; 32])
        .unwrap();
    selected(&mut selected_handle);
    let queued = b.owner_command_usage();
    let bytes = b.bytes();
    assert!(matches!(
        b.execute_mutation(session),
        Err(OwnerCommandError::Closed)
    ));
    assert_eq!(b.owner_command_usage(), queued);
    assert_eq!(b.bytes(), bytes);
    let mut release = a.release_mutation(session).unwrap();
    assert!(matches!(read(&mut release), Ok(MutationResponse::Released)));
    assert_eq!(fs::read(path).unwrap(), b"do not touch");
    assert_eq!(reclaim(&mut a).disconnect, Ok(()));
    assert_eq!(reclaim(&mut b).disconnect, Ok(()));
}

#[test]
fn release_and_worker_stop_return_exclusive_file_handle_to_the_original_owner() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let identity = Arc::clone(&fixture.owner.identity);
    let (dir, _, mut worker) = fixture.start();
    let path = dir.path().join("held.bin");
    fs::write(&path, b"exclusive until release").unwrap();
    let (session, mut handle) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [5; 32])
        .unwrap();
    selected(&mut handle);
    assert_eq!(fs::read(&path).unwrap_err().raw_os_error(), Some(32));
    let mut release = worker.release_mutation(session).unwrap();
    assert!(matches!(read(&mut release), Ok(MutationResponse::Released)));
    assert_eq!(fs::read(&path).unwrap(), b"exclusive until release");

    let (_session, mut handle) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [6; 32])
        .unwrap();
    selected(&mut handle);
    assert_eq!(fs::read(&path).unwrap_err().raw_os_error(), Some(32));
    let exit = reclaim(&mut worker);
    assert_eq!(exit.disconnect, Ok(()));
    assert!(Arc::ptr_eq(&identity, &exit.owner.identity));
    assert_eq!(fs::read(&path).unwrap(), b"exclusive until release");
}

#[test]
fn bounded_queue_keeps_reservations_and_cancelled_prepare_gate_never_opens_path() {
    let _serial = serial_effects();
    let mut fixture = Fixture::new();
    let (entered_tx, entered_rx) = mpsc::channel();
    let (release_tx, release_rx) = mpsc::channel();
    fixture.owner.gate = Some((entered_tx, release_rx));
    let (dir, _, mut worker) = fixture.start();
    let path = dir.path().join("never-opened.bin");
    fs::write(&path, b"queued cancellation").unwrap();
    let (_, mut first) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [7; 32])
        .unwrap();
    entered_rx.recv_timeout(Duration::from_secs(5)).unwrap();
    assert_eq!(first.poll(), OwnerCommandPoll::Pending);
    let mut queued = Vec::new();
    for n in 1..8 {
        let (_, handle) = worker
            .select_mutation_existing(path.clone(), scope(Disposition::Delete), [n as u8 + 7; 32])
            .unwrap();
        queued.push(handle);
    }
    let admitted = worker.owner_command_usage();
    assert_eq!(admitted.0, 8);
    assert!(admitted.1 > 0);
    assert!(matches!(
        worker.select_mutation_existing(path.clone(), scope(Disposition::Delete), [20; 32]),
        Err(OwnerCommandError::Busy)
    ));
    assert_eq!(worker.owner_command_usage(), admitted);
    first.cancel();
    assert!(matches!(first.read(), Err(OwnerCommandError::Cancelled)));
    assert_eq!(worker.owner_command_usage(), admitted);
    // The first command is blocked in prepare_io, before dispatch/open.
    fs::remove_file(&path).unwrap();
    assert!(!path.exists());
    worker.stop();
    release_tx.send(()).unwrap();
    let exit = reclaim(&mut worker);
    assert_eq!(exit.disconnect, Ok(()));
    drop(queued);
    assert_eq!(worker.owner_command_usage().0, 0);
}

#[test]
fn lost_execute_reply_is_reconciled_by_readonly_history_without_replaying_create() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, package, mut worker) = fixture.start();
    let root = dir.path().join("reply-root");
    fs::create_dir(&root).unwrap();
    let relative = RelativeFilePath::parse("only-once.bin").unwrap();
    let leaf = root.join("only-once.bin");
    let bytes = b"effect survives a dropped reply";
    let (session, mut select) = worker
        .select_mutation_create(root, relative.clone(), scope(Disposition::Create), [21; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    assert_eq!(expected, None);
    let plan = request(
        package,
        "lost-create-reply",
        Disposition::Create,
        reference,
        Some(relative),
        None,
        bytes,
    );
    let mut prepare = worker.prepare_mutation(session, plan).unwrap();
    assert!(matches!(
        read(&mut prepare),
        Ok(MutationResponse::Prepared(_))
    ));
    let mut chunk = worker
        .stage_mutation_chunk(session, 0, bytes.to_vec())
        .unwrap();
    assert!(matches!(
        read(&mut chunk),
        Ok(MutationResponse::Staged { .. })
    ));
    let mut commit = worker.commit_mutation_content(session).unwrap();
    assert!(matches!(
        read(&mut commit),
        Ok(MutationResponse::Staged { durable: true, .. })
    ));
    let effect = worker.execute_mutation(session).unwrap();
    ready(&effect);
    drop(effect); // single-use reply is intentionally lost after the real effect
    assert_eq!(fs::read(&leaf).unwrap(), bytes);
    let mut history = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: Some(record),
        durable_content: true,
        ..
    } = read(&mut history).unwrap()
    else {
        panic!("expected original observed history");
    };
    assert_eq!(record.phase(), Phase::Observed);
    fs::remove_file(&leaf).unwrap();
    let mut repeat = worker.execute_mutation(session).unwrap();
    assert!(matches!(
        read(&mut repeat),
        Err(TargetError::AlreadyDispatched)
    ));
    assert!(!leaf.exists());
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}

#[test]
fn oversized_chunk_allocation_is_rejected_before_queue_or_budget_admission() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, _, mut worker) = fixture.start();
    let path = dir.path().join("capacity.bin");
    fs::write(&path, b"selected only").unwrap();
    let (session, mut select) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [31; 32])
        .unwrap();
    selected(&mut select);
    let queued = worker.owner_command_usage();
    let bytes = worker.bytes();
    let mut oversized = Vec::with_capacity(MAX_MUTATION_CHUNK * 2);
    oversized.push(0x5a);
    assert_eq!(oversized.len(), 1);
    assert!(oversized.capacity() > MAX_MUTATION_CHUNK);
    assert!(matches!(
        worker.stage_mutation_chunk(session, 0, oversized),
        Err(OwnerCommandError::Limit)
    ));
    assert_eq!(worker.owner_command_usage(), queued);
    assert_eq!(worker.bytes(), bytes);
    let mut release = worker.release_mutation(session).unwrap();
    assert!(matches!(read(&mut release), Ok(MutationResponse::Released)));
    assert_eq!(fs::read(path).unwrap(), b"selected only");
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}

#[test]
fn failed_prepare_package_or_expected_identity_does_not_bind_the_session() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, package, mut worker) = fixture.start();
    let path = dir.path().join("prepare-target.bin");
    fs::write(&path, b"unchanged").unwrap();
    let (session, mut select) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [32; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    let correct = request(
        package,
        "prepare-after-bad-plans",
        Disposition::Delete,
        reference,
        None,
        expected,
        b"",
    );
    let mut bad_package = correct.request().clone();
    bad_package.package_sha256 = [0xee; 32];
    let mut result = worker
        .prepare_mutation(session, RequestRecord::new(bad_package).unwrap())
        .unwrap();
    assert!(matches!(read(&mut result), Err(TargetError::Mismatch)));
    let mut bad_identity = correct.request().clone();
    bad_identity.expected_identity = Some([0x99; 32]);
    let mut result = worker
        .prepare_mutation(session, RequestRecord::new(bad_identity).unwrap())
        .unwrap();
    assert!(matches!(read(&mut result), Err(TargetError::Mismatch)));
    let mut history = worker.query_mutation(session).unwrap();
    let MutationResponse::History {
        record: None,
        staged_bytes: 0,
        durable_content: false,
    } = read(&mut history).unwrap()
    else {
        panic!("failed plans must not bind or persist");
    };
    let mut result = worker.prepare_mutation(session, correct).unwrap();
    let MutationResponse::Prepared(record) = read(&mut result).unwrap() else {
        panic!("correct plan must still prepare");
    };
    assert_eq!(record.phase(), Phase::Prepared);
    let mut release = worker.release_mutation(session).unwrap();
    assert!(matches!(read(&mut release), Ok(MutationResponse::Released)));
    assert_eq!(fs::read(path).unwrap(), b"unchanged");
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}
