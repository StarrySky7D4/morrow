#[test]
fn retired_session_requires_explicit_right_exact_review_and_inactive_writer() {
    let mut f = Fixture::new();
    f.writer();
    f.append("opaque-model", 0, b"model".to_vec());
    let retirer = reviewed_retirement(&f);
    let review = f
        .host
        .review_session_retirement(&f.runtime, &f.connection, &retirer, SESSION, 1)
        .unwrap();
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
        Err(Error::Denied)
    );
    f.host.revoke(&f.admission).unwrap();
    let ordinary = Capabilities {
        session_read: true,
        session_write: true,
        ..Capabilities::default()
    };
    let not_retire = f
        .host
        .admit(
            &f.runtime,
            &f.connection,
            ordinary,
            ordinary,
            vec![SESSION.into()],
            "synthetic-local".into(),
            100,
            1,
        )
        .unwrap();
    assert_eq!(
        f.host.retire_session(
            &mut f.runtime,
            &f.connection,
            &not_retire,
            SESSION,
            review.info.revision,
            review.record_sha256,
            || 1
        ),
        Err(Error::Denied)
    );
    assert_eq!(
        f.host.retire_session(
            &mut f.runtime,
            &f.connection,
            &retirer,
            SESSION,
            review.info.revision + 1,
            review.record_sha256,
            || 1
        ),
        Err(Error::Conflict)
    );
    assert_eq!(
        f.host.retire_session(
            &mut f.runtime,
            &f.connection,
            &retirer,
            SESSION,
            review.info.revision,
            [7; 32],
            || 1
        ),
        Err(Error::Conflict)
    );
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
        Ok(())
    );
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
        Ok(())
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
    let fresh = f
        .host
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
    let create = Request::new(
        "old-identity-reuse",
        Action::Create {
            session_id: SESSION.into(),
            parent: None,
            parent_tail: 0,
        },
    )
    .unwrap();
    let bytes = f
        .host
        .dispatch(&mut f.runtime, &f.connection, &fresh, create.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&create, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Conflict)
    );
}

#[test]
fn deleting_reviewed_parent_preserves_self_contained_child_checkpoint() {
    let mut f = Fixture::new();
    f.writer();
    f.append("parent-model", 0, b"input".to_vec());
    f.send(
        "parent-seal",
        Action::Checkpoint {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 1,
            state: b"inherited baseline".to_vec(),
        },
    );
    f.send(
        "child-fork",
        Action::Create {
            session_id: "child".into(),
            parent: Some(SESSION.into()),
            parent_tail: 1,
        },
    );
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
    let reader = Capabilities {
        session_read: true,
        ..Capabilities::default()
    };
    let read = f
        .host
        .admit(
            &f.runtime,
            &f.connection,
            reader,
            reader,
            vec!["child".into()],
            "synthetic-local".into(),
            100,
            1,
        )
        .unwrap();
    let req = Request::new(
        "child-independent",
        Action::Snapshot {
            session_id: "child".into(),
            after: 0,
            limit: 1,
        },
    )
    .unwrap();
    let bytes = f
        .host
        .dispatch(&mut f.runtime, &f.connection, &read, req.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&req,&bytes).unwrap().outcome,Outcome::Snapshot(snapshot) if snapshot.checkpoint==b"inherited baseline" && snapshot.info.parent_checkpoint_sha256==Some(hash(b"inherited baseline")))
    );
}

#[test]
fn archive_is_history_and_never_physical_retirement_permission() {
    let mut f = Fixture::new();
    f.writer();
    f.send(
        "logical-archive",
        Action::Archive {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 0,
        },
    );
    let domain = hash(b"morrow/agent-session-exec-v1/session/state/2");
    assert!(
        f.runtime
            .store_local()
            .load_agent_ledger_local(&domain, SESSION)
            .unwrap()
            .is_some()
    );
    let request = Request::new(
        "archived-read",
        Action::Snapshot {
            session_id: SESSION.into(),
            after: 0,
            limit: 1,
        },
    )
    .unwrap();
    assert!(matches!(f.request(&request),Outcome::Snapshot(snapshot) if snapshot.info.archived));
}

#[test]
fn shared_quota_rejection_still_uses_already_charged_closing_space() {
    let mut f = Fixture::new_with_budget(EventBudget {
        max_count: 1024,
        max_bytes: 200 * 1024,
    });
    f.writer();
    let mut tail = 0;
    loop {
        let out = f.append(&format!("shared-{tail}"), tail, vec![1]);
        if matches!(out, Outcome::Session(_)) {
            tail += 1;
        } else {
            assert_eq!(out, Outcome::Rejected(Error::Limit));
            break;
        }
    }
    assert!(tail > 0 && tail < 123);
    let domain = hash(b"morrow/agent-session-exec-v1/session/state/2");
    let before = f
        .runtime
        .store_local()
        .load_agent_ledger_local(&domain, SESSION)
        .unwrap()
        .unwrap();
    assert!(
        matches!(f.send("shared-seal",Action::Checkpoint{session_id:SESSION.into(),epoch:1,expected_tail:tail,state:vec![3;32*1024]}),Outcome::Session(info) if info.checkpoint_tail==tail)
    );
    let after = f
        .runtime
        .store_local()
        .load_agent_ledger_local(&domain, SESSION)
        .unwrap()
        .unwrap();
    assert_eq!(before.retained_bytes(), after.retained_bytes());
    assert!(
        matches!(f.send("shared-archive",Action::Archive{session_id:SESSION.into(),epoch:1,expected_tail:tail}),Outcome::Session(info) if info.archived)
    );
}

#[test]
fn new_writer_control_reserve_cannot_be_consumed_twice_before_seal_and_archive() {
    use morrow_agent_session_exec_v1_r2::session::MAX_ORDINARY_SESSION_RECEIPTS;
    let mut f = Fixture::new();
    f.writer();
    for tail in 0..(MAX_ORDINARY_SESSION_RECEIPTS as u64 - 2) {
        assert!(matches!(
            f.append(&format!("ordinary-{tail}"), tail, vec![]),
            Outcome::Session(_)
        ));
    }
    let tail = MAX_ORDINARY_SESSION_RECEIPTS as u64 - 2;
    assert!(
        matches!(f.send("first-recovery",Action::OpenWriter{session_id:SESSION.into(),expected_epoch:1}),Outcome::Session(info) if info.epoch==2)
    );
    assert_eq!(
        f.send(
            "cannot-drain-reserve",
            Action::OpenWriter {
                session_id: SESSION.into(),
                expected_epoch: 2
            }
        ),
        Outcome::Rejected(Error::Limit)
    );
    assert!(matches!(
        f.send(
            "after-recovery-seal",
            Action::Checkpoint {
                session_id: SESSION.into(),
                epoch: 2,
                expected_tail: tail,
                state: b"final".to_vec()
            }
        ),
        Outcome::Session(_)
    ));
    assert!(
        matches!(f.send("after-recovery-archive",Action::Archive{session_id:SESSION.into(),epoch:2,expected_tail:tail}),Outcome::Session(info) if info.archived)
    );
}
