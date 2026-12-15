#[test]
fn durable_plan_cancel_preserves_evidence_and_lost_reply_is_queryable() {
    let _serial = serial_effects();
    for durable in [false, true] {
        let (dir, package, mut worker) = Fixture::new().start();
        let root = dir.path().join("cancel-root");
        fs::create_dir(&root).unwrap();
        let relative = RelativeFilePath::parse("never.bin").unwrap();
        let leaf = root.join("never.bin");
        let (session, mut select) = worker
            .select_mutation_create(root, relative.clone(), scope(Disposition::Create), [51; 32])
            .unwrap();
        let (reference, _) = selected(&mut select);
        let plan = request(
            package,
            "owner-cancel",
            Disposition::Create,
            reference,
            Some(relative),
            None,
            b"retained evidence",
        );
        assert!(matches!(
            read(&mut worker.cancel_mutation_plan(session).unwrap()),
            Err(TargetError::Missing)
        ));
        read(&mut worker.prepare_mutation(session, plan).unwrap()).unwrap();
        read(
            &mut worker
                .stage_mutation_chunk(session, 0, b"retained evidence".to_vec())
                .unwrap(),
        )
        .unwrap();
        if durable {
            read(&mut worker.commit_mutation_content(session).unwrap()).unwrap();
        }
        let mut cancel = worker.cancel_mutation_plan(session).unwrap();
        ready(&cancel);
        cancel.cancel();
        assert!(matches!(cancel.read(), Err(OwnerCommandError::Unknown)));
        let MutationResponse::History {
            record: Some(record),
            staged_bytes,
            durable_content,
        } = read(&mut worker.query_mutation(session).unwrap()).unwrap()
        else {
            panic!("history");
        };
        assert_eq!(record.phase(), Phase::CancelledBeforeDispatch);
        assert_eq!(durable_content, durable);
        assert_eq!(staged_bytes, if durable { 17 } else { 0 });
        let MutationResponse::PlanCancelled(repeated) =
            read(&mut worker.cancel_mutation_plan(session).unwrap()).unwrap()
        else {
            panic!("idempotent cancellation");
        };
        assert_eq!(record.digest(), repeated.digest());
        assert!(read(&mut worker.stage_mutation_chunk(session, 0, vec![1]).unwrap()).is_err());
        assert!(read(&mut worker.commit_mutation_content(session).unwrap()).is_err());
        assert!(read(&mut worker.execute_mutation(session).unwrap()).is_err());
        assert!(!leaf.exists());
        read(&mut worker.release_mutation(session).unwrap()).unwrap();
        let exit = reclaim(&mut worker);
        assert_eq!(exit.result, Ok(()));
        assert_eq!(
            exit.owner
                .host
                .store_local()
                .io_intent_reservation_usage()
                .unwrap(),
            (0, 0)
        );
        assert_eq!(
            exit.owner.host.store_local().pending(0, 10).unwrap().len(),
            if durable { 3 } else { 2 }
        );
        drop(exit);
        let store = Store::open_existing(&dir.path().join("db"), Default::default()).unwrap();
        assert_eq!(
            store
                .lookup_io_intent(SUBJECT, "owner-cancel")
                .unwrap()
                .unwrap()
                .digest(),
            record.digest()
        );
        store.integrity_check().unwrap();
    }
}

#[test]
fn plan_cancel_cannot_relabel_an_observed_delete() {
    let _serial = serial_effects();
    let (dir, package, mut worker) = Fixture::new().start();
    let leaf = dir.path().join("delete.bin");
    fs::write(&leaf, b"once").unwrap();
    let (session, mut select) = worker
        .select_mutation_existing(leaf.clone(), scope(Disposition::Delete), [52; 32])
        .unwrap();
    let (reference, expected) = selected(&mut select);
    let plan = request(
        package,
        "cancel-after-delete",
        Disposition::Delete,
        reference,
        None,
        expected,
        b"",
    );
    read(&mut worker.prepare_mutation(session, plan).unwrap()).unwrap();
    read(&mut worker.execute_mutation(session).unwrap()).unwrap();
    assert!(matches!(
        read(&mut worker.cancel_mutation_plan(session).unwrap()),
        Err(TargetError::AlreadyDispatched)
    ));
    let MutationResponse::History {
        record: Some(record),
        ..
    } = read(&mut worker.query_mutation(session).unwrap()).unwrap()
    else {
        panic!("observed history");
    };
    assert_eq!(record.phase(), Phase::Observed);
    assert!(!leaf.exists());
    let exit = reclaim(&mut worker);
    assert_eq!(
        exit.owner.host.store_local().pending(0, 10).unwrap().len(),
        3
    );
    exit.owner.host.store_local().integrity_check().unwrap();
}

#[test]
fn delete_and_unstaged_replace_plans_cancel_without_touching_selected_file() {
    let _serial = serial_effects();
    for disposition in [Disposition::Delete, Disposition::Replace] {
        let (dir, package, mut worker) = Fixture::new().start();
        let leaf = dir.path().join("preserved.bin");
        fs::write(&leaf, b"original").unwrap();
        let (session, mut selection) = worker
            .select_mutation_existing(leaf.clone(), scope(disposition), [53; 32])
            .unwrap();
        let (reference, expected) = selected(&mut selection);
        let bytes: &[u8] = if disposition == Disposition::Replace {
            b"replacement"
        } else {
            b""
        };
        let plan = request(
            package,
            "cancel-existing",
            disposition,
            reference,
            None,
            expected,
            bytes,
        );
        read(&mut worker.prepare_mutation(session, plan).unwrap()).unwrap();
        if disposition == Disposition::Replace {
            assert!(matches!(
                read(&mut worker.execute_mutation(session).unwrap()),
                Err(TargetError::Persistence(
                    morrow_core::Error::EvidenceUnavailable
                ))
            ));
        }
        let MutationResponse::PlanCancelled(record) =
            read(&mut worker.cancel_mutation_plan(session).unwrap()).unwrap()
        else {
            panic!("cancel result");
        };
        assert_eq!(record.phase(), Phase::CancelledBeforeDispatch);
        assert!(read(&mut worker.execute_mutation(session).unwrap()).is_err());
        read(&mut worker.release_mutation(session).unwrap()).unwrap();
        assert_eq!(fs::read(&leaf).unwrap(), b"original");
        let exit = reclaim(&mut worker);
        assert_eq!(
            exit.owner.host.store_local().pending(0, 10).unwrap().len(),
            2
        );
        exit.owner.host.store_local().integrity_check().unwrap();
    }
}

#[test]
fn foreign_plan_cancel_rejects_before_queue_or_budget_charge() {
    let (dir, _, mut owner) = Fixture::new().start();
    let (_, _, mut foreign) = Fixture::new().start();
    let leaf = dir.path().join("foreign-cancel.bin");
    fs::write(&leaf, b"original").unwrap();
    let (session, mut selection) = owner
        .select_mutation_existing(leaf, scope(Disposition::Delete), [54; 32])
        .unwrap();
    selected(&mut selection);
    let bytes = foreign.bytes();
    assert!(matches!(
        foreign.cancel_mutation_plan(session),
        Err(OwnerCommandError::Closed)
    ));
    assert_eq!(foreign.bytes(), bytes);
    reclaim(&mut foreign);
    reclaim(&mut owner);
}
