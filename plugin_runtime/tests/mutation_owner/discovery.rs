#[test]
fn original_owner_discovers_prepared_plans_in_bounded_pages_without_file_effects() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let (dir, _, mut worker) = fixture.start();
    let root = dir.path().join("discovery-root");
    fs::create_dir(&root).unwrap();
    let digest = Some(Sha256::digest([]).into());
    let mut originals = Vec::new();
    for (index, operation) in ["discover-create-a", "discover-create-b"]
        .iter()
        .enumerate()
    {
        let relative = RelativeFilePath::parse(&format!("leaf-{index}.bin")).unwrap();
        let (session, mut select) = worker
            .select_mutation_create(
                root.clone(),
                relative,
                scope(Disposition::Create),
                [90 + index as u8; 32],
            )
            .unwrap();
        selected(&mut select);
        let plan = planned(
            &mut worker
                .build_mutation_plan(session, (*operation).into(), 0, digest)
                .unwrap(),
        );
        assert!(matches!(
            read(&mut worker.prepare_mutation(session, plan.clone()).unwrap()),
            Ok(MutationResponse::Prepared(_))
        ));
        assert!(matches!(
            read(&mut worker.release_mutation(session).unwrap()),
            Ok(MutationResponse::Released)
        ));
        originals.push(plan);
    }
    let path = dir.path().join("discovery-delete.bin");
    fs::write(&path, b"still here").unwrap();
    let (delete, mut select) = worker
        .select_mutation_existing(path.clone(), scope(Disposition::Delete), [92; 32])
        .unwrap();
    selected(&mut select);
    let delete_plan = planned(
        &mut worker
            .build_mutation_plan(delete, "discover-delete".into(), 0, None)
            .unwrap(),
    );
    assert!(matches!(
        read(
            &mut worker
                .prepare_mutation(delete, delete_plan.clone())
                .unwrap()
        ),
        Ok(MutationResponse::Prepared(_))
    ));
    assert!(matches!(
        read(&mut worker.release_mutation(delete).unwrap()),
        Ok(MutationResponse::Released)
    ));

    let (cursor, mut first) = worker
        .open_mutation_discovery(SUBJECT.into(), Disposition::Create, 1)
        .unwrap();
    let (found, scanned, done) = plans(&mut first);
    assert_eq!(scanned, 1);
    assert!(!done);
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].container(), originals[0].container());
    assert!(matches!(
        read(
            &mut worker
                .open_mutation_discovery(SUBJECT.into(), Disposition::Delete, 8)
                .unwrap()
                .1
        ),
        Err(TargetError::Limit)
    ));
    let (found, scanned, done) = plans(&mut worker.next_mutation_plans(cursor, 1).unwrap());
    assert_eq!(scanned, 1);
    assert!(!done); // the global scan still has the delete candidate
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].container(), originals[1].container());
    let (found, scanned, done) = plans(&mut worker.next_mutation_plans(cursor, 1).unwrap());
    assert_eq!(scanned, 1);
    assert!(done);
    assert!(found.is_empty());
    assert!(matches!(
        read(&mut worker.close_mutation_discovery(cursor).unwrap()),
        Ok(MutationResponse::Released)
    ));

    let (cursor, mut first) = worker
        .open_mutation_discovery(SUBJECT.into(), Disposition::Delete, 8)
        .unwrap();
    let (found, scanned, done) = plans(&mut first);
    assert_eq!(scanned, 3);
    assert!(done);
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].container(), delete_plan.container());
    assert!(matches!(
        read(&mut worker.close_mutation_discovery(cursor).unwrap()),
        Ok(MutationResponse::Released)
    ));
    assert!(!root.join("leaf-0.bin").exists());
    assert!(!root.join("leaf-1.bin").exists());
    assert_eq!(fs::read(path).unwrap(), b"still here");
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}

#[test]
fn discovery_checkpoint_continues_on_new_worker_after_lease_exhaustion() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let clock = Arc::clone(&fixture.clock);
    let (dir, _, mut worker) = fixture.start();
    let root = dir.path().join("checkpoint-root");
    fs::create_dir(&root).unwrap();
    for index in 0..3 {
        let (session, mut select) = worker
            .select_mutation_create(
                root.clone(),
                RelativeFilePath::parse(&format!("{index}.bin")).unwrap(),
                scope(Disposition::Create),
                [100 + index; 32],
            )
            .unwrap();
        selected(&mut select);
        let plan = planned(
            &mut worker
                .build_mutation_plan(
                    session,
                    format!("checkpoint-plan-{index}"),
                    0,
                    Some(Sha256::digest([]).into()),
                )
                .unwrap(),
        );
        assert!(matches!(
            read(&mut worker.prepare_mutation(session, plan).unwrap()),
            Ok(MutationResponse::Prepared(_))
        ));
        assert!(matches!(
            read(&mut worker.release_mutation(session).unwrap()),
            Ok(MutationResponse::Released)
        ));
    }
    let (cursor, mut first) = worker
        .open_mutation_discovery(SUBJECT.into(), Disposition::Create, 1)
        .unwrap();
    let (found, scanned, done, checkpoint) = plans_with_checkpoint(&mut first);
    assert_eq!(scanned, 1);
    assert!(!done);
    assert_eq!(found[0].request().operation_id, "checkpoint-plan-0");
    let checkpoint = checkpoint.unwrap();
    clock.store(30_001, Ordering::SeqCst);
    assert!(matches!(
        worker.next_mutation_plans(cursor, 1),
        Err(OwnerCommandError::Closed)
    ));
    let exit = reclaim(&mut worker);
    assert_eq!(exit.disconnect, Ok(()));
    let mut worker = restart_with_limits(
        exit.owner,
        Arc::clone(&clock),
        JobLimits::new(8, 400 * 1024, 400 * 1024).unwrap(),
    );
    let (cursor, mut second) = worker
        .open_mutation_discovery_from(SUBJECT.into(), Disposition::Create, 1, Some(checkpoint))
        .unwrap();
    let (found, scanned, done, checkpoint) = plans_with_checkpoint(&mut second);
    assert_eq!(scanned, 1);
    assert!(!done);
    assert_eq!(found[0].request().operation_id, "checkpoint-plan-1");
    let checkpoint = checkpoint.unwrap();
    assert!(matches!(
        worker.next_mutation_plans(cursor, 1),
        Err(OwnerCommandError::Limit)
    ));
    let exit = reclaim(&mut worker);
    assert_eq!(exit.disconnect, Ok(()));
    let mut worker = restart(exit.owner, clock);
    let (cursor, mut last) = worker
        .open_mutation_discovery_from(SUBJECT.into(), Disposition::Create, 1, Some(checkpoint))
        .unwrap();
    let (found, scanned, done, checkpoint) = plans_with_checkpoint(&mut last);
    assert_eq!(scanned, 1);
    assert!(done);
    assert!(checkpoint.is_none());
    assert_eq!(found[0].request().operation_id, "checkpoint-plan-2");
    assert!(matches!(
        read(&mut worker.close_mutation_discovery(cursor).unwrap()),
        Ok(MutationResponse::Released)
    ));
    assert!(!root.join("0.bin").exists());
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
}

#[test]
fn discovery_rejects_invalid_foreign_and_lost_pages_without_skipping_originals() {
    let _serial = serial_effects();
    let fixture = Fixture::new();
    let clock = Arc::clone(&fixture.clock);
    let (dir, _, mut worker) = fixture.start();
    let root = dir.path().join("discovery-retry");
    fs::create_dir(&root).unwrap();
    for index in 0..2 {
        let (session, mut select) = worker
            .select_mutation_create(
                root.clone(),
                RelativeFilePath::parse(&format!("{index}.bin")).unwrap(),
                scope(Disposition::Create),
                [94 + index as u8; 32],
            )
            .unwrap();
        selected(&mut select);
        let plan = planned(
            &mut worker
                .build_mutation_plan(
                    session,
                    format!("retry-plan-{index}"),
                    0,
                    Some(Sha256::digest([]).into()),
                )
                .unwrap(),
        );
        assert!(matches!(
            read(&mut worker.prepare_mutation(session, plan).unwrap()),
            Ok(MutationResponse::Prepared(_))
        ));
        assert!(matches!(
            read(&mut worker.release_mutation(session).unwrap()),
            Ok(MutationResponse::Released)
        ));
    }
    let used = worker.owner_command_usage();
    let bytes = worker.bytes();
    assert!(matches!(
        worker.open_mutation_discovery("bad/subject".into(), Disposition::Create, 1),
        Err(OwnerCommandError::Limit)
    ));
    assert!(matches!(
        worker.open_mutation_discovery(SUBJECT.into(), Disposition::Create, 0),
        Err(OwnerCommandError::Limit)
    ));
    assert_eq!(worker.owner_command_usage(), used);
    assert_eq!(worker.bytes(), bytes);

    let (cursor, mut first) = worker
        .open_mutation_discovery(SUBJECT.into(), Disposition::Create, 1)
        .unwrap();
    let (found, _, done, checkpoint) = plans_with_checkpoint(&mut first);
    assert_eq!(found[0].request().operation_id, "retry-plan-0");
    assert!(!done);
    let checkpoint = checkpoint.unwrap();
    let other = Fixture::new();
    let (_other_dir, _, mut foreign) = other.start();
    let used = foreign.owner_command_usage();
    assert!(matches!(
        foreign.next_mutation_plans(cursor, 1),
        Err(OwnerCommandError::Closed)
    ));
    assert_eq!(foreign.owner_command_usage(), used);
    let lost = worker.next_mutation_plans(cursor, 1).unwrap();
    ready(&lost);
    drop(lost); // the advanced page was never delivered to the caller
    assert!(matches!(
        read(&mut worker.next_mutation_plans(cursor, 1).unwrap()),
        Err(TargetError::Missing)
    ));
    let (resume, mut second) = worker
        .open_mutation_discovery_from(SUBJECT.into(), Disposition::Create, 1, Some(checkpoint))
        .unwrap();
    let (found, _, done, checkpoint) = plans_with_checkpoint(&mut second);
    assert_eq!(found[0].request().operation_id, "retry-plan-1");
    assert!(done);
    assert!(checkpoint.is_none());
    assert!(matches!(
        read(&mut worker.close_mutation_discovery(resume).unwrap()),
        Ok(MutationResponse::Released)
    ));
    let (retry, mut first) = worker
        .open_mutation_discovery(SUBJECT.into(), Disposition::Create, 1)
        .unwrap();
    let (found, _, _) = plans(&mut first);
    assert_eq!(found[0].request().operation_id, "retry-plan-0");
    clock.store(30_001, Ordering::SeqCst);
    assert!(matches!(
        worker.next_mutation_plans(retry, 1),
        Err(OwnerCommandError::Closed)
    ));
    assert_eq!(reclaim(&mut worker).disconnect, Ok(()));
    assert_eq!(reclaim(&mut foreign).disconnect, Ok(()));
}
