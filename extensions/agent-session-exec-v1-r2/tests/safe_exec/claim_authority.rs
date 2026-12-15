#[test]
fn original_proposer_or_executor_revocation_prevents_claim_and_callback() {
    for revoke_proposer in [false, true] {
        let mut f = Fixture::new();
        f.propose();
        let permit = f.approve();
        f.host
            .revoke(if revoke_proposer {
                &f.proposer
            } else {
                &f.executor
            })
            .unwrap();
        let request = Request::new(
            "revoked-claim",
            Action::Claim {
                operation_id: OP.into(),
                permit,
            },
        )
        .unwrap();
        rejected(f.dispatch(&request, true, 4));
    }
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    f.host.revoke(&f.proposer).unwrap();
    assert!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || 5,
                |_| panic!("revoked callback")
            )
            .is_err()
    );
}

#[test]
fn revoked_tool_retains_unknown_and_never_invokes_callback() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    f.host.revoke_tool(&mut f.runtime, OP, 4).unwrap();
    let request = Request::new(
        "revoked-tool-claim",
        Action::Claim {
            operation_id: OP.into(),
            permit,
        },
    )
    .unwrap();
    rejected(f.dispatch(&request, true, 5));
    assert_eq!(f.inspect(), ToolPhase::Revoked);
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    f.host.revoke_tool(&mut f.runtime, OP, 5).unwrap();
    assert!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || 6,
                |_| panic!("revoked callback")
            )
            .is_err()
    );
    assert_eq!(f.inspect(), ToolPhase::DispatchUnknown);
}

#[test]
fn expired_or_foreign_connection_never_gets_fixed_inputs() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let request = Request::new(
        "foreign-claim",
        Action::Claim {
            operation_id: OP.into(),
            permit,
        },
    )
    .unwrap();
    let foreign = f.runtime.connect().unwrap();
    let bytes = f
        .host
        .dispatch(&mut f.runtime, &foreign, &f.executor, request.raw(), || 4)
        .unwrap();
    rejected(Reply::decode_for(&request, &bytes).unwrap().outcome);
    rejected(f.dispatch(&request, true, EXPIRES));
}

#[test]
fn immutable_environment_input_and_session_epoch_are_approval_bound() {
    let mut f = Fixture::new();
    let proposal = f.propose();
    let mut intent = f.intent();
    intent.env[0].value = "changed".into();
    intent.input.push(7);
    let changed = Request::new(
        "propose",
        Action::Propose {
            session_id: SESSION.into(),
            intent: intent.clone(),
        },
    )
    .unwrap();
    rejected(f.dispatch(&changed, false, 3));
    assert!(
        f.host
            .approve(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                proposal.digest(),
                intent.digest().unwrap(),
                4
            )
            .is_err()
    );
    let writer = Request::new(
        "writer",
        Action::OpenWriter {
            session_id: SESSION.into(),
            expected_epoch: 0,
        },
    )
    .unwrap();
    assert!(matches!(f.dispatch(&writer, false, 5), Outcome::Session(_)));
    let original = f.intent().digest().unwrap();
    assert!(
        f.host
            .approve(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                proposal.digest(),
                original,
                6
            )
            .is_err()
    );
}

#[test]
fn two_store_handles_cannot_win_the_same_claim_or_callback_twice() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    // A second runtime on the same physical Store has no original live admission.
    let mut other =
        HostRuntime::new(Store::open_existing(&f.path, EventBudget::default()).unwrap()).unwrap();
    assert!(SessionExecHost::new(&mut other).is_err());
    // Historical data remains readable, but another Store cannot install a
    // competing live owner or advance the session while callback is authorized.
    let domain = hash(b"agent-session-exec-v1/tool/2");
    assert!(
        other
            .store_local()
            .load_agent_ledger_local(&domain, OP)
            .unwrap()
            .is_some()
    );
    let counter = Arc::new(AtomicUsize::new(0));
    f.host
        .execute_claimed(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            claim,
            || 6,
            |_| {
                counter.fetch_add(1, Ordering::SeqCst);
                Ok(facts())
            },
        )
        .unwrap();
    assert_eq!(counter.load(Ordering::SeqCst), 1);
}

#[test]
fn reserved_terminal_capacity_survives_other_fixed_proposals_filling_the_store() {
    let temp = tempfile::tempdir().unwrap();
    let path = temp.path().join("full-single-core.sqlite");
    let budget = EventBudget {
        max_count: 1024,
        max_bytes: 256 * 1024,
    };
    let runtime = HostRuntime::new(Store::open(&path, budget).unwrap()).unwrap();
    let mut f = Fixture::from_runtime(temp, path, runtime);
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let mut input_bytes = morrow_agent_session_exec_v1_r2::MAX_BODY_BYTES;
    let mut saturated = false;
    let mut accepted = 0;
    for index in 0..64 {
        let mut intent = f.intent();
        intent.operation_id = format!("capacity-filler-{index}");
        intent.input = vec![0; input_bytes];
        let proposal = Request::new(
            format!("capacity-proposal-{index}"),
            Action::Propose {
                session_id: SESSION.into(),
                intent,
            },
        )
        .unwrap();
        match f.dispatch(&proposal, false, 4) {
            Outcome::Tool(info) if info.phase == ToolPhase::Proposed => accepted += 1,
            Outcome::Rejected(Error::Limit) if input_bytes == 0 => {
                saturated = true;
                break;
            }
            Outcome::Rejected(Error::Limit) => input_bytes /= 2,
            other => panic!("unexpected SDK capacity outcome: {other:?}"),
        }
    }
    assert!(accepted > 0 && saturated);
    let mut additional = f.intent();
    additional.operation_id = "after-retirement".into();
    additional.input.clear();
    let extra = Request::new(
        "after-retirement-proposal",
        Action::Propose {
            session_id: SESSION.into(),
            intent: additional,
        },
    )
    .unwrap();
    assert_eq!(
        f.dispatch(&extra, false, 4),
        Outcome::Rejected(Error::Limit)
    );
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
    let report = Request::new(
        "reserved-report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: facts(),
        },
    )
    .unwrap();
    assert!(
        matches!(f.dispatch(&report,true,6),Outcome::Tool(info) if info.phase==ToolPhase::Reported)
    );
    let reviewed = record_review(&f);
    let retirer = retirement_admission(&f, 7);
    f.host
        .retire_tool(
            &mut f.runtime,
            &f.executor_connection,
            &retirer,
            &reviewed,
            false,
            || 8,
        )
        .unwrap();
    assert!(
        f.runtime
            .store_local()
            .load_agent_ledger_local(&hash(b"agent-session-exec-v1/tool/2"), OP)
            .unwrap()
            .is_none()
    );
    assert!(
        matches!(f.dispatch(&extra,false,9),Outcome::Tool(info) if info.phase==ToolPhase::Proposed)
    );
}
