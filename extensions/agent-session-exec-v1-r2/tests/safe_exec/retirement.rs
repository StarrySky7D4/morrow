#[test]
fn consumed_unstarted_claim_can_be_retired_by_fresh_owner_without_callback() {
    let mut f = Fixture::new();
    let original = f.propose();
    let permit = f.approve();
    let claim_request = Request::new(
        "lost-claim",
        Action::Claim {
            operation_id: OP.into(),
            permit,
        },
    )
    .unwrap();
    // Lose the winning reply without ever decoding its input or claim token.
    let lost = f
        .host
        .dispatch(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            claim_request.raw(),
            || 4,
        )
        .unwrap();
    drop(lost);
    let review = record_review(&f);
    assert_eq!(review.phase, ToolPhase::DispatchUnknown);
    assert!(!review.invocation_started);
    let new_host = SessionExecHost::new(&mut f.runtime).unwrap();
    let old_host = std::mem::replace(&mut f.host, new_host);
    let retirer = retirement_admission(&f, 5);
    assert_eq!(
        f.host
            .retire_tool(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                &review,
                false,
                || 6
            )
            .unwrap_err(),
        Error::Denied
    );
    f.host
        .retire_tool(
            &mut f.runtime,
            &f.executor_connection,
            &retirer,
            &review,
            true,
            || 7,
        )
        .unwrap();
    let tomb = f
        .host
        .inspect_retired_tool_record(&f.runtime, OP)
        .unwrap()
        .unwrap();
    assert_eq!(tomb.historical_phase, ToolPhase::DispatchUnknown);
    assert_eq!(tomb.record_sha256, review.record_sha256);
    let calls = AtomicUsize::new(0);
    assert!(
        old_host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                [9; 32],
                || 8,
                |_| {
                    calls.fetch_add(1, Ordering::SeqCst);
                    Ok(facts())
                }
            )
            .is_err()
    );
    assert_eq!(calls.load(Ordering::SeqCst), 0);
    // Fresh proposer approval still cannot reuse the retired operation identity.
    f.proposer = f
        .host
        .admit(
            &f.runtime,
            &f.proposer_connection,
            proposer_capabilities(),
            proposer_capabilities(),
            vec![SESSION.into()],
            "test-domain".into(),
            1000,
            9,
        )
        .unwrap();
    assert!(matches!(
        f.dispatch(&original, false, 10),
        Outcome::Rejected(Error::Conflict)
    ));
    assert!(
        f.runtime
            .store_local()
            .load_agent_ledger_local(&hash(b"agent-session-exec-v1/tool/2"), OP)
            .unwrap()
            .is_none()
    );
}

#[test]
fn callback_marker_wins_stale_retirement_and_started_unknown_requires_closed_facts() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let unstarted = record_review(&f);
    let calls = AtomicUsize::new(0);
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
                    calls.fetch_add(1, Ordering::SeqCst);
                    Err(Error::Storage)
                }
            )
            .unwrap_err(),
        Error::CommitUnknown
    );
    assert_eq!(calls.load(Ordering::SeqCst), 1);
    let retirer = retirement_admission(&f, 6);
    assert_eq!(
        f.host
            .retire_tool(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                &unstarted,
                true,
                || 7
            )
            .unwrap_err(),
        Error::Conflict
    );
    let started = record_review(&f);
    assert!(started.invocation_started);
    assert_eq!(
        f.host
            .retire_tool(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                &started,
                true,
                || 8
            )
            .unwrap_err(),
        Error::Denied
    );
    let after = f
        .host
        .reconcile_tool_observation(
            &mut f.runtime,
            &started.identity,
            started.record_revision,
            &facts(),
        )
        .unwrap();
    f.host
        .retire_tool(
            &mut f.runtime,
            &f.executor_connection,
            &retirer,
            &after,
            true,
            || 9,
        )
        .unwrap();
    assert_eq!(
        f.host
            .inspect_retired_tool_record(&f.runtime, OP)
            .unwrap()
            .unwrap()
            .historical_phase,
        ToolPhase::DispatchUnknown
    );
    assert_no_callback(&mut f, claim, 10);
}

#[test]
fn host_revocation_after_proposer_loss_and_independent_retirement_do_not_grant_execution() {
    for disconnect in [false, true] {
        let mut f = Fixture::new();
        f.propose();
        let permit = f.approve();
        if disconnect {
            f.runtime.disconnect(&f.proposer_connection).unwrap();
        } else {
            f.host.revoke(&f.proposer).unwrap();
        }
        f.host.revoke_tool(&mut f.runtime, OP, 5).unwrap();
        let review = record_review(&f);
        assert_eq!(review.phase, ToolPhase::Revoked);
        assert_eq!(
            f.host
                .retire_tool(
                    &mut f.runtime,
                    &f.executor_connection,
                    &f.executor,
                    &review,
                    false,
                    || 6
                )
                .unwrap_err(),
            Error::Denied
        );
        let retirer = retirement_admission(&f, 7);
        f.host
            .retire_tool(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                &review,
                false,
                || 8,
            )
            .unwrap();
        let stale = Request::new(
            "revoked-claim",
            Action::Claim {
                operation_id: OP.into(),
                permit,
            },
        )
        .unwrap();
        rejected(f.dispatch(&stale, true, 9));
        assert_eq!(
            f.host
                .inspect_retired_tool_record(&f.runtime, OP)
                .unwrap()
                .unwrap()
                .historical_phase,
            ToolPhase::Revoked
        );
    }
}

#[test]
fn tool_retirement_binds_review_sha_revision_and_complete_identity() {
    let mut f = Fixture::new();
    f.propose();
    f.host.revoke_tool(&mut f.runtime, OP, 3).unwrap();
    let review = record_review(&f);
    let retirer = retirement_admission(&f, 4);
    let mut forged = review.clone();
    forged.record_sha256[0] ^= 1;
    assert_eq!(
        f.host
            .retire_tool(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                &forged,
                false,
                || 5
            )
            .unwrap_err(),
        Error::Conflict
    );
    let mut forged = review.clone();
    forged.record_revision += 1;
    assert_eq!(
        f.host
            .retire_tool(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                &forged,
                false,
                || 6
            )
            .unwrap_err(),
        Error::Conflict
    );
    let mut forged = review.clone();
    forged.identity.proposal_sha256[0] ^= 1;
    assert_eq!(
        f.host
            .retire_tool(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                &forged,
                false,
                || 7
            )
            .unwrap_err(),
        Error::Denied
    );
    assert_eq!(record_review(&f), review);
}

#[test]
fn retained_unknown_blocks_session_deletion_until_verified_tool_retirement() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    assert_eq!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || 5,
                |_| Err(Error::Storage)
            )
            .unwrap_err(),
        Error::CommitUnknown
    );
    let retirer = retirement_admission(&f, 6);
    let session = f
        .host
        .review_session_retirement(&f.runtime, &f.executor_connection, &retirer, SESSION, 7)
        .unwrap();
    assert_eq!(
        f.host
            .retire_session(
                &mut f.runtime,
                &f.executor_connection,
                &retirer,
                SESSION,
                session.info.revision,
                session.record_sha256,
                || 8
            )
            .unwrap_err(),
        Error::Conflict
    );
    assert_eq!(
        f.host.rollover_generation(&mut f.runtime, 9).unwrap_err(),
        Error::Conflict
    );
    let old = record_review(&f);
    let closed = f
        .host
        .reconcile_tool_observation(&mut f.runtime, &old.identity, old.record_revision, &facts())
        .unwrap();
    f.host
        .retire_tool(
            &mut f.runtime,
            &f.executor_connection,
            &retirer,
            &closed,
            true,
            || 10,
        )
        .unwrap();
    f.host
        .retire_session(
            &mut f.runtime,
            &f.executor_connection,
            &retirer,
            SESSION,
            session.info.revision,
            session.record_sha256,
            || 11,
        )
        .unwrap();
    assert_eq!(f.host.rollover_generation(&mut f.runtime, 12).unwrap(), 2);
}

#[test]
fn generation_rollover_permanently_rejects_old_wire_and_requires_fresh_tool_approval() {
    let mut f = Fixture::new();
    let old_proposal = f.propose();
    let old_permit = f.approve();
    let old_claim = f.claim(old_permit);
    let review = record_review(&f);
    let retirer = retirement_admission(&f, 5);
    f.host
        .retire_tool(
            &mut f.runtime,
            &f.executor_connection,
            &retirer,
            &review,
            true,
            || 6,
        )
        .unwrap();
    let session = f
        .host
        .review_session_retirement(&f.runtime, &f.executor_connection, &retirer, SESSION, 7)
        .unwrap();
    f.host
        .retire_session(
            &mut f.runtime,
            &f.executor_connection,
            &retirer,
            SESSION,
            session.info.revision,
            session.record_sha256,
            || 8,
        )
        .unwrap();
    assert_eq!(f.host.rollover_generation(&mut f.runtime, 9).unwrap(), 2);
    assert_no_callback(&mut f, old_claim, 10);
    f.host = SessionExecHost::new(&mut f.runtime).unwrap();
    assert_eq!(f.host.generation(&f.runtime).unwrap(), 2);
    f.proposer = f
        .host
        .admit(
            &f.runtime,
            &f.proposer_connection,
            proposer_capabilities(),
            proposer_capabilities(),
            vec![SESSION.into()],
            "test-domain".into(),
            1000,
            11,
        )
        .unwrap();
    f.executor = f
        .host
        .admit(
            &f.runtime,
            &f.executor_connection,
            executor_capabilities(),
            executor_capabilities(),
            vec![SESSION.into()],
            "test-domain".into(),
            1000,
            11,
        )
        .unwrap();
    assert!(matches!(
        f.dispatch(&old_proposal, false, 12),
        Outcome::Rejected(Error::Conflict)
    ));
    let create = Request::new_for_generation(
        "fresh-create",
        2,
        Action::Create {
            session_id: SESSION.into(),
            parent: None,
            parent_tail: 0,
        },
    )
    .unwrap();
    assert!(matches!(
        f.dispatch(&create, false, 13),
        Outcome::Session(_)
    ));
    let proposal = Request::new_for_generation(
        "fresh-propose",
        2,
        Action::Propose {
            session_id: SESSION.into(),
            intent: f.intent(),
        },
    )
    .unwrap();
    assert!(
        matches!(f.dispatch(&proposal,false,14),Outcome::Tool(info) if info.phase==ToolPhase::Proposed)
    );
    let reviewed = f.host.review_tool(&f.runtime, OP, 15).unwrap();
    let new_permit = f
        .host
        .approve(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            reviewed.proposal_sha256,
            reviewed.intent_sha256,
            16,
        )
        .unwrap();
    assert_ne!(new_permit, old_permit);
    let stale = Request::new_for_generation(
        "old-permit-new-generation",
        2,
        Action::Claim {
            operation_id: OP.into(),
            permit: old_permit,
        },
    )
    .unwrap();
    rejected(f.dispatch(&stale, true, 17));
    assert_eq!(record_review(&f).phase, ToolPhase::Approved);
    assert!(
        f.host
            .inspect_retired_tool_record(&f.runtime, OP)
            .unwrap()
            .is_none()
    );
}
