#[test]
fn trusted_partial_progress_preserves_report_receipt_and_wire_exposes_latest() {
    let mut f = Fixture::new();
    let mut partial = facts();
    partial.output_closed = false;
    let claim = run_observed(&mut f, partial.clone());
    let original = Request::new(
        "partial-report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: partial.clone(),
        },
    )
    .unwrap();
    assert!(
        matches!(f.dispatch(&original,true,6),Outcome::Tool(info) if info.facts==Some(partial.clone()))
    );
    let before = record_review(&f);
    let after = f
        .host
        .reconcile_tool_observation(
            &mut f.runtime,
            &before.identity,
            before.record_revision,
            &facts(),
        )
        .unwrap();
    assert_eq!(after.phase, ToolPhase::Reported);
    assert_eq!(after.accepted_report, Some(partial.clone()));
    assert_eq!(after.latest, Some(facts()));
    assert_eq!(after.observation_revision, after.record_revision);
    let inspect = Request::new(
        "latest-inspect",
        Action::Inspect {
            operation_id: OP.into(),
        },
    )
    .unwrap();
    assert!(
        matches!(f.dispatch(&inspect,true,7),Outcome::Tool(info) if info.facts==Some(partial.clone()) && info.observation==Some(facts()) && info.observation_revision==after.observation_revision)
    );
    assert!(
        matches!(f.dispatch(&original,true,8),Outcome::Tool(info) if info.facts==Some(partial) && info.observation==Some(facts()))
    );
    assert_no_callback(&mut f, claim, 9);
}

#[test]
fn exit_and_output_closure_can_arrive_in_either_order_without_invention() {
    for close_first in [false, true] {
        let mut f = Fixture::new();
        let mut partial = facts();
        partial.exit_code = None;
        partial.output_closed = false;
        run_observed(&mut f, partial.clone());
        let before = record_review(&f);
        if close_first {
            partial.output_closed = true;
        } else {
            partial.exit_code = Some(7);
        }
        let middle = f
            .host
            .reconcile_tool_observation(
                &mut f.runtime,
                &before.identity,
                before.record_revision,
                &partial,
            )
            .unwrap();
        assert_eq!(middle.latest, Some(partial.clone()));
        if close_first {
            assert_eq!(middle.latest.as_ref().unwrap().exit_code, None);
            partial.exit_code = Some(7);
        } else {
            assert!(!middle.latest.as_ref().unwrap().output_closed);
            partial.output_closed = true;
        }
        let after = f
            .host
            .reconcile_tool_observation(
                &mut f.runtime,
                &middle.identity,
                middle.record_revision,
                &partial,
            )
            .unwrap();
        assert_eq!(after.latest, Some(partial));
        assert_eq!(after.phase, ToolPhase::DispatchUnknown);
        assert_eq!(after.accepted_report, None);
    }
}

#[test]
fn monotonic_observations_reject_exit_eof_byte_and_digest_regressions() {
    let mut f = Fixture::new();
    let mut partial = facts();
    partial.output_closed = false;
    run_observed(&mut f, partial.clone());
    let before = record_review(&f);
    let mut growth = partial.clone();
    growth.stdout_bytes += 1;
    growth.stdout_sha256 = hash(b"fixed-output!");
    let current = f
        .host
        .reconcile_tool_observation(
            &mut f.runtime,
            &before.identity,
            before.record_revision,
            &growth,
        )
        .unwrap();
    let mut invalid = Vec::new();
    let mut changed = growth.clone();
    changed.exit_code = None;
    invalid.push(changed);
    let mut changed = growth.clone();
    changed.exit_code = Some(9);
    invalid.push(changed);
    let mut changed = growth.clone();
    changed.stdout_bytes -= 1;
    changed.stdout_sha256 = partial.stdout_sha256;
    invalid.push(changed);
    let mut changed = growth.clone();
    changed.stdout_sha256 = hash(b"different-count-same");
    invalid.push(changed);
    let mut changed = growth.clone();
    changed.stderr_sha256 = hash(b"not-empty");
    invalid.push(changed);
    for changed in invalid {
        assert!(
            f.host
                .reconcile_tool_observation(
                    &mut f.runtime,
                    &current.identity,
                    current.record_revision,
                    &changed
                )
                .is_err()
        );
        assert_eq!(record_review(&f), current);
    }
    let mut closed = growth.clone();
    closed.output_closed = true;
    let terminal = f
        .host
        .reconcile_tool_observation(
            &mut f.runtime,
            &current.identity,
            current.record_revision,
            &closed,
        )
        .unwrap();
    let mut reopened = closed.clone();
    reopened.output_closed = false;
    assert_eq!(
        f.host
            .reconcile_tool_observation(
                &mut f.runtime,
                &terminal.identity,
                terminal.record_revision,
                &reopened
            )
            .unwrap_err(),
        Error::Conflict
    );
    let mut extended = closed;
    extended.stdout_bytes += 1;
    extended.stdout_sha256 = hash(b"fixed-output!!");
    assert_eq!(
        f.host
            .reconcile_tool_observation(
                &mut f.runtime,
                &terminal.identity,
                terminal.record_revision,
                &extended
            )
            .unwrap_err(),
        Error::Conflict
    );
    assert_eq!(record_review(&f), terminal);
}

#[test]
fn trusted_reconciliation_binds_every_original_identity_field_and_revision() {
    let mut f = Fixture::new();
    let mut partial = facts();
    partial.output_closed = false;
    run_observed(&mut f, partial);
    let before = record_review(&f);
    let mut identities = Vec::new();
    let mut wrong = before.identity.clone();
    wrong.proposal_sha256[0] ^= 1;
    identities.push(wrong);
    let mut wrong = before.identity.clone();
    wrong.intent_sha256[0] ^= 1;
    identities.push(wrong);
    let mut wrong = before.identity.clone();
    wrong.execution_domain = "other-domain".into();
    identities.push(wrong);
    let mut wrong = before.identity.clone();
    wrong.session_id = "other-session".into();
    identities.push(wrong);
    let mut wrong = before.identity.clone();
    wrong.session_epoch += 1;
    identities.push(wrong);
    let mut wrong = before.identity.clone();
    wrong.generation += 1;
    identities.push(wrong);
    let mut wrong = before.identity.clone();
    wrong.original_issuer_nonce[0] ^= 1;
    identities.push(wrong);
    for wrong in identities {
        assert_eq!(
            f.host
                .reconcile_tool_observation(
                    &mut f.runtime,
                    &wrong,
                    before.record_revision,
                    &facts()
                )
                .unwrap_err(),
            Error::Denied
        );
        assert_eq!(record_review(&f), before);
    }
    let after = f
        .host
        .reconcile_tool_observation(
            &mut f.runtime,
            &before.identity,
            before.record_revision,
            &facts(),
        )
        .unwrap();
    assert_eq!(
        f.host
            .reconcile_tool_observation(
                &mut f.runtime,
                &before.identity,
                before.record_revision,
                &facts()
            )
            .unwrap_err(),
        Error::Conflict
    );
    assert_eq!(record_review(&f), after);
}

#[test]
fn callback_error_late_facts_survive_new_owner_without_restoring_old_executor() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let marker = f._temp.path().join("real-effect");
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
                    std::fs::write(&marker, b"effect").unwrap();
                    Err(Error::Storage)
                }
            )
            .unwrap_err(),
        Error::CommitUnknown
    );
    assert_eq!(std::fs::read(marker).unwrap(), b"effect");
    let old = record_review(&f);
    assert!(old.invocation_started);
    assert_eq!(old.latest, None);
    f.host.revoke(&f.proposer).unwrap();
    f.host.revoke(&f.executor).unwrap();
    f.host = SessionExecHost::new(&mut f.runtime).unwrap();
    let after = f
        .host
        .reconcile_tool_observation(&mut f.runtime, &old.identity, old.record_revision, &facts())
        .unwrap();
    assert_eq!(after.identity, old.identity);
    assert_eq!(after.latest, Some(facts()));
    assert_eq!(after.phase, ToolPhase::DispatchUnknown);
    assert_eq!(after.accepted_report, None);
    f.executor = retirement_admission(&f, 6);
    let inspect = Request::new(
        "fresh-read-late",
        Action::Inspect {
            operation_id: OP.into(),
        },
    )
    .unwrap();
    assert!(
        matches!(f.dispatch(&inspect,true,7),Outcome::Tool(info) if info.phase==ToolPhase::DispatchUnknown && info.facts.is_none() && info.observation==Some(facts()))
    );
    assert_no_callback(&mut f, claim, 8);
}

#[test]
fn foreign_runtime_cannot_reconcile_revoke_or_retire_an_operation() {
    let mut f = Fixture::new();
    run_observed(&mut f, facts());
    let before = record_review(&f);
    let mut foreign = Fixture::new();
    let retirer = retirement_admission(&foreign, 6);
    assert_eq!(
        f.host
            .reconcile_tool_observation(
                &mut foreign.runtime,
                &before.identity,
                before.record_revision,
                &facts()
            )
            .unwrap_err(),
        Error::Denied
    );
    assert_eq!(
        f.host.revoke_tool(&mut foreign.runtime, OP, 7).unwrap_err(),
        Error::Denied
    );
    assert_eq!(
        f.host
            .retire_tool(
                &mut foreign.runtime,
                &foreign.executor_connection,
                &retirer,
                &before,
                true,
                || 8
            )
            .unwrap_err(),
        Error::Denied
    );
    assert_eq!(record_review(&f), before);
}
