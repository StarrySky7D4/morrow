#[test]
fn exact_report_retry_is_durable_and_terminal_facts_are_immutable() {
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
    let request = Request::new(
        "report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: facts(),
        },
    )
    .unwrap();
    let first = f.dispatch(&request, true, 6);
    let duplicate = f.dispatch(&request, true, 7);
    assert_eq!(first, duplicate);
    assert!(matches!(first,Outcome::Tool(info) if info.phase==ToolPhase::Reported));
    let mut altered = facts();
    altered.exit_code = Some(9);
    let changed = Request::new(
        "report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: altered,
        },
    )
    .unwrap();
    rejected(f.dispatch(&changed, true, 8));
    let changed_id = Request::new(
        "other-report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: facts(),
        },
    )
    .unwrap();
    rejected(f.dispatch(&changed_id, true, 9));
    assert_eq!(f.inspect(), ToolPhase::Reported);
    let reopened = Store::open_existing(&f.path, EventBudget::default()).unwrap();
    reopened.integrity_check().unwrap();
}

#[test]
fn guest_cannot_report_unobserved_or_fabricated_execution_facts() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let report = Request::new(
        "early-report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: facts(),
        },
    )
    .unwrap();
    rejected(f.dispatch(&report, true, 5));
    f.host
        .execute_claimed(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            claim,
            || 6,
            |_| Ok(facts()),
        )
        .unwrap();
    let mut fabricated = facts();
    fabricated.output_closed = false;
    let report = Request::new(
        "false-report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: fabricated,
        },
    )
    .unwrap();
    rejected(f.dispatch(&report, true, 7));
    assert_eq!(f.inspect(), ToolPhase::DispatchUnknown);
}

#[test]
fn trusted_approval_requires_the_complete_original_proposal_digest() {
    let mut f = Fixture::new();
    let proposal = f.propose();
    let intent = f.intent().digest().unwrap();
    let other = Request::new("other-request-identity", proposal.action().clone()).unwrap();
    assert!(
        f.host
            .approve(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                other.digest(),
                intent,
                3
            )
            .is_err()
    );
    assert_eq!(f.inspect(), ToolPhase::Proposed);
}

#[test]
fn exit_observed_does_not_imply_output_closed() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let mut open_output = facts();
    open_output.output_closed = false;
    f.host
        .execute_claimed(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            claim,
            || 5,
            |_| Ok(open_output.clone()),
        )
        .unwrap();
    let request = Request::new(
        "separate-exit-eof",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: open_output,
        },
    )
    .unwrap();
    assert!(
        matches!(f.dispatch(&request,true,6),Outcome::Tool(info) if info.facts.as_ref().unwrap().exit_code==Some(0) && !info.facts.as_ref().unwrap().output_closed)
    );
}
