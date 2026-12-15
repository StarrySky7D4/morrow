#[test]
fn expiration_at_the_final_encoded_reply_boundary_withdraws_fixed_input() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let request = Request::new(
        "late-claim",
        Action::Claim {
            operation_id: OP.into(),
            permit,
        },
    )
    .unwrap();
    let mut clocks = 0;
    let bytes = f
        .host
        .dispatch(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            request.raw(),
            || {
                clocks += 1;
                if clocks >= 9 { EXPIRES } else { 4 }
            },
        )
        .unwrap();
    rejected(Reply::decode_for(&request, &bytes).unwrap().outcome);
    assert!(
        !bytes
            .windows(b"immutable-input".len())
            .any(|part| part == b"immutable-input")
    );
    assert_eq!(f.inspect(), ToolPhase::DispatchUnknown);
}

#[test]
fn callback_deadline_expiry_preserves_unknown_observation_without_replay() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let completed = std::cell::Cell::new(false);
    let executions = AtomicUsize::new(0);
    let result = f.host.execute_claimed(
        &mut f.runtime,
        &f.executor_connection,
        &f.executor,
        OP,
        claim,
        || if completed.get() { EXPIRES } else { 5 },
        |_| {
            executions.fetch_add(1, Ordering::SeqCst);
            completed.set(true);
            Ok(facts())
        },
    );
    assert_eq!(result.unwrap_err(), Error::CommitUnknown);
    assert_eq!(executions.load(Ordering::SeqCst), 1);
    assert_eq!(f.inspect(), ToolPhase::DispatchUnknown);
    assert!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || EXPIRES + 1,
                |_| {
                    executions.fetch_add(1, Ordering::SeqCst);
                    Ok(facts())
                }
            )
            .is_err()
    );
    assert_eq!(executions.load(Ordering::SeqCst), 1);
    f.runtime.store_local().integrity_check().unwrap();

    // Tick 5 follows the pre-callback session decode; tick 8 follows the
    // observed-facts write. Both must use fresh, lightweight authorization.
    for (expiry_tick, expected_executions) in [(5, 0), (8, 1)] {
        let mut f = Fixture::new();
        f.propose();
        let permit = f.approve();
        let claim = f.claim(permit);
        let mut ticks = 0;
        let count = AtomicUsize::new(0);
        let result = f.host.execute_claimed(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            claim,
            || {
                ticks += 1;
                if ticks >= expiry_tick { EXPIRES } else { 5 }
            },
            |_| {
                count.fetch_add(1, Ordering::SeqCst);
                Ok(facts())
            },
        );
        assert_eq!(result.unwrap_err(), Error::CommitUnknown);
        assert_eq!(count.load(Ordering::SeqCst), expected_executions);
        assert_eq!(f.inspect(), ToolPhase::DispatchUnknown);
        assert!(
            f.host
                .execute_claimed(
                    &mut f.runtime,
                    &f.executor_connection,
                    &f.executor,
                    OP,
                    claim,
                    || EXPIRES + 1,
                    |_| {
                        count.fetch_add(1, Ordering::SeqCst);
                        Ok(facts())
                    },
                )
                .is_err()
        );
        assert_eq!(count.load(Ordering::SeqCst), expected_executions);
    }
}

#[test]
fn callback_failure_or_lost_report_never_replays_execution() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let count = AtomicUsize::new(0);
    assert_eq!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || 5,
                |_| {
                    count.fetch_add(1, Ordering::SeqCst);
                    Err(Error::Storage)
                }
            )
            .unwrap_err(),
        Error::CommitUnknown
    );
    assert!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || 6,
                |_| {
                    count.fetch_add(1, Ordering::SeqCst);
                    Ok(facts())
                }
            )
            .is_err()
    );
    assert_eq!(count.load(Ordering::SeqCst), 1);
    assert_eq!(f.inspect(), ToolPhase::DispatchUnknown);
}

#[test]
fn restart_preserves_unknown_but_never_restores_old_permit_or_claim() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let path = f.path.clone();
    let Fixture {
        _temp,
        runtime: old_runtime,
        host: old_host,
        ..
    } = f;
    drop(old_host);
    drop(old_runtime);
    let mut runtime =
        HostRuntime::new(Store::open_existing(&path, EventBudget::default()).unwrap()).unwrap();
    let connection = runtime.connect().unwrap();
    let host = SessionExecHost::new(&mut runtime).unwrap();
    let caps = Capabilities {
        session_read: true,
        execute: true,
        retire: false,
        ..Capabilities::default()
    };
    let admission = host
        .admit(
            &runtime,
            &connection,
            caps,
            caps,
            vec![SESSION.into()],
            "test-domain".into(),
            EXPIRES,
            0,
        )
        .unwrap();
    let inspect = Request::new(
        "restart-inspect",
        Action::Inspect {
            operation_id: OP.into(),
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &admission, inspect.raw(), || 10)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&inspect,&bytes).unwrap().outcome,Outcome::Tool(info) if info.phase==ToolPhase::DispatchUnknown)
    );
    let old = Request::new(
        "restart-claim",
        Action::Claim {
            operation_id: OP.into(),
            permit,
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &admission, old.raw(), || 11)
        .unwrap();
    rejected(Reply::decode_for(&old, &bytes).unwrap().outcome);
    let count = AtomicUsize::new(0);
    assert!(
        host.execute_claimed(
            &mut runtime,
            &connection,
            &admission,
            OP,
            claim,
            || 12,
            |_| {
                count.fetch_add(1, Ordering::SeqCst);
                Ok(facts())
            }
        )
        .is_err()
    );
    assert_eq!(count.load(Ordering::SeqCst), 0);
}

#[test]
fn new_host_can_read_unknown_observation_but_cannot_restore_execution_authority() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    f.host
        .execute_claimed(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            claim,
            || 5,
            |_| Ok(facts()),
        )
        .unwrap();
    let path = f.path.clone();
    let Fixture {
        _temp,
        runtime: old_runtime,
        host: old_host,
        ..
    } = f;
    drop(old_host);
    drop(old_runtime);
    let mut runtime =
        HostRuntime::new(Store::open_existing(&path, EventBudget::default()).unwrap()).unwrap();
    let connection = runtime.connect().unwrap();
    let host = SessionExecHost::new(&mut runtime).unwrap();
    let caps = Capabilities {
        session_read: true,
        ..Capabilities::default()
    };
    let reader = host
        .admit(
            &runtime,
            &connection,
            caps,
            caps,
            vec![SESSION.into()],
            "test-domain".into(),
            EXPIRES,
            0,
        )
        .unwrap();
    let inspect = Request::new(
        "new-host-history",
        Action::Inspect {
            operation_id: OP.into(),
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &reader, inspect.raw(), || 10)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&inspect,&bytes).unwrap().outcome,Outcome::Tool(info) if info.phase==ToolPhase::DispatchUnknown && info.facts.is_none())
    );
    assert_eq!(
        host.inspect_tool_observation(&runtime, &connection, &reader, OP, 11)
            .unwrap(),
        Some(facts())
    );
    let old = Request::new(
        "new-host-old-permit",
        Action::Claim {
            operation_id: OP.into(),
            permit,
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &reader, old.raw(), || 12)
        .unwrap();
    rejected(Reply::decode_for(&old, &bytes).unwrap().outcome);
    assert!(
        host.execute_claimed(
            &mut runtime,
            &connection,
            &reader,
            OP,
            claim,
            || 13,
            |_| panic!("historical observation cannot restore callback")
        )
        .is_err()
    );
}
