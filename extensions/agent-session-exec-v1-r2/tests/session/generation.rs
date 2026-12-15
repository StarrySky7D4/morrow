#[test]
fn retained_tool_blocks_physical_session_delete_even_after_writer_revocation() {
    use morrow_agent_session_exec_v1_r2::Intent;
    let mut f = Fixture::new();
    f.writer();
    let intent = Intent {
        operation_id: "retained-tool".into(),
        artifact_sha256: hash(b"reviewed synthetic artifact"),
        program: "/trusted/tool".into(),
        argv: vec![],
        cwd: "/trusted/work".into(),
        env: vec![],
        input: vec![],
        execution_domain: "synthetic-local".into(),
        max_runtime_ms: 1000,
    };
    assert!(matches!(
        f.send(
            "tool-proposal",
            Action::Propose {
                session_id: SESSION.into(),
                intent
            }
        ),
        Outcome::Tool(_)
    ));
    let retirer = reviewed_retirement(&f);
    let review = f
        .host
        .review_session_retirement(&f.runtime, &f.connection, &retirer, SESSION, 1)
        .unwrap();
    f.host.revoke(&f.admission).unwrap();
    assert_eq!(
        f.host.retire_session(
            &mut f.runtime,
            &f.connection,
            &retirer,
            SESSION,
            review.info.revision,
            review.record_sha256,
            || 1
        ),
        Err(Error::Conflict)
    );
    assert!(
        f.runtime
            .store_local()
            .load_agent_ledger_local(
                &hash(b"morrow/agent-session-exec-v1/session/state/2"),
                SESSION
            )
            .unwrap()
            .is_some()
    );
}

#[test]
fn physical_retirement_lost_ack_is_unknown_and_fresh_review_cannot_restore_old_identity() {
    let mut f = Fixture::new();
    f.writer();
    let retirer = reviewed_retirement(&f);
    let review = f
        .host
        .review_session_retirement(&f.runtime, &f.connection, &retirer, SESSION, 1)
        .unwrap();
    f.host.revoke(&f.admission).unwrap();
    let mut ticks = [1, 1, 1, 100].into_iter();
    assert_eq!(
        f.host.retire_session(
            &mut f.runtime,
            &f.connection,
            &retirer,
            SESSION,
            review.info.revision,
            review.record_sha256,
            || ticks.next().unwrap()
        ),
        Err(Error::CommitUnknown)
    );
    assert!(
        f.runtime
            .store_local()
            .load_agent_ledger_local(
                &hash(b"morrow/agent-session-exec-v1/session/state/2"),
                SESSION
            )
            .unwrap()
            .is_none()
    );
    assert_eq!(
        f.host.retire_session(
            &mut f.runtime,
            &f.connection,
            &retirer,
            SESSION,
            review.info.revision,
            review.record_sha256,
            || 100
        ),
        Err(Error::Denied)
    );
    let rights = Capabilities {
        retire: true,
        ..Capabilities::default()
    };
    let current = f
        .host
        .admit(
            &f.runtime,
            &f.connection,
            rights,
            rights,
            vec![SESSION.into()],
            "synthetic-local".into(),
            1000,
            100,
        )
        .unwrap();
    assert_eq!(
        f.host.retire_session(
            &mut f.runtime,
            &f.connection,
            &current,
            SESSION,
            review.info.revision,
            review.record_sha256,
            || 100
        ),
        Ok(())
    );
}

#[test]
fn explicit_generation_rollover_releases_tombstone_budget_but_rejects_original_raw_frame() {
    let mut f = Fixture::new();
    f.create();
    let original = Request::new(
        "create",
        Action::Create {
            session_id: SESSION.into(),
            parent: None,
            parent_tail: 0,
        },
    )
    .unwrap();
    let retirer = reviewed_retirement(&f);
    let review = f
        .host
        .review_session_retirement(&f.runtime, &f.connection, &retirer, SESSION, 1)
        .unwrap();
    f.host.revoke(&f.admission).unwrap();
    f.host
        .retire_session(
            &mut f.runtime,
            &f.connection,
            &retirer,
            SESSION,
            review.info.revision,
            review.record_sha256,
            || 1,
        )
        .unwrap();
    assert_eq!(f.host.rollover_generation(&mut f.runtime, 1), Ok(2));
    let host = SessionExecHost::new(&mut f.runtime).unwrap();
    let fresh = host
        .admit(
            &f.runtime,
            &f.connection,
            caps(),
            caps(),
            vec![SESSION.into()],
            "synthetic-local".into(),
            100,
            1,
        )
        .unwrap();
    let bytes = host
        .dispatch(&mut f.runtime, &f.connection, &fresh, original.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&original, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Conflict)
    );
    let current = Request::new_for_generation(
        "create",
        2,
        Action::Create {
            session_id: SESSION.into(),
            parent: None,
            parent_tail: 0,
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut f.runtime, &f.connection, &fresh, current.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&current,&bytes).unwrap().outcome,Outcome::Session(info) if info.tail==0)
    );
    let bytes = host
        .dispatch(
            &mut f.runtime,
            &f.connection,
            &f.admission,
            current.raw(),
            || 1,
        )
        .unwrap();
    assert_eq!(
        Reply::decode_for(&current, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
}
