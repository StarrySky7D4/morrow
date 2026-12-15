#[test]
fn full_ordinary_receipts_still_checkpoint_archive_and_continue_with_exact_raw_retry() {
    use morrow_agent_session_exec_v1_r2::session::MAX_ORDINARY_SESSION_RECEIPTS;
    let mut f = Fixture::new();
    f.writer();
    for tail in 0..(MAX_ORDINARY_SESSION_RECEIPTS as u64 - 2) {
        assert!(matches!(
            f.append(&format!("ordinary-{tail}"), tail, vec![1]),
            Outcome::Session(_)
        ));
    }
    let tail = MAX_ORDINARY_SESSION_RECEIPTS as u64 - 2;
    assert_eq!(
        f.append("ordinary-overflow", tail, vec![2]),
        Outcome::Rejected(Error::Limit)
    );
    let seal = Request::new(
        "reserved-seal",
        Action::Checkpoint {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: tail,
            state: vec![7; 32 * 1024],
        },
    )
    .unwrap();
    let first = f.request(&seal);
    assert!(
        matches!(&first,Outcome::Session(info) if info.checkpoint_sealed && info.checkpoint_tail==tail)
    );
    assert_eq!(f.request(&seal), first);
    assert_eq!(
        f.append("closing-append", tail, vec![3]),
        Outcome::Rejected(Error::Limit)
    );
    f.host
        .compact(
            &mut f.runtime,
            &f.connection,
            &f.admission,
            SESSION,
            tail,
            1,
        )
        .unwrap();
    assert_eq!(
        f.append("compaction-cannot-reopen", tail, vec![4]),
        Outcome::Rejected(Error::Limit)
    );
    assert!(
        matches!(f.send("continuation",Action::Create{session_id:"child".into(),parent:Some(SESSION.into()),parent_tail:tail}),Outcome::Session(info) if info.parent_checkpoint_sha256==Some(hash(&vec![7;32*1024])))
    );
    assert!(
        matches!(f.send("reserved-archive",Action::Archive{session_id:SESSION.into(),epoch:1,expected_tail:tail}),Outcome::Session(info) if info.archived)
    );
    assert!(
        matches!(f.snapshot(tail,1),Outcome::Snapshot(snapshot) if snapshot.info.archived && snapshot.checkpoint==vec![7;32*1024])
    );
}

#[test]
fn full_ordinary_receipts_recover_writer_after_restart_without_reviving_original_nonce() {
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
    let path = f.temp.path().join("original.sqlite");
    drop(f.runtime);
    let mut runtime =
        HostRuntime::new(Store::open_existing(&path, EventBudget::default()).unwrap()).unwrap();
    let connection = runtime.connect().unwrap();
    let host = SessionExecHost::new(&mut runtime).unwrap();
    let admission = host
        .admit(
            &runtime,
            &connection,
            caps(),
            caps(),
            vec![SESSION.into(), "child".into()],
            "synthetic-local".into(),
            100,
            1,
        )
        .unwrap();
    let old = Request::new(
        "old-writer",
        Action::Append {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: tail,
            events: vec![Event {
                event_id: "old".into(),
                body: vec![],
            }],
        },
    )
    .unwrap();
    let out = host
        .dispatch(&mut runtime, &connection, &f.admission, old.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&old, &out).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
    let writer = Request::new(
        "reserved-recovery",
        Action::OpenWriter {
            session_id: SESSION.into(),
            expected_epoch: 1,
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &admission, writer.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&writer,&bytes).unwrap().outcome,Outcome::Session(info) if info.epoch==2)
    );
    for (id, action) in [
        (
            "recovered-seal",
            Action::Checkpoint {
                session_id: SESSION.into(),
                epoch: 2,
                expected_tail: tail,
                state: b"recovered model".to_vec(),
            },
        ),
        (
            "recovered-archive",
            Action::Archive {
                session_id: SESSION.into(),
                epoch: 2,
                expected_tail: tail,
            },
        ),
    ] {
        let req = Request::new(id, action).unwrap();
        let bytes = host
            .dispatch(&mut runtime, &connection, &admission, req.raw(), || 1)
            .unwrap();
        assert!(matches!(
            Reply::decode_for(&req, &bytes).unwrap().outcome,
            Outcome::Session(_)
        ));
    }
    let bytes = host
        .dispatch(&mut runtime, &connection, &admission, writer.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&writer,&bytes).unwrap().outcome,Outcome::Session(info) if info.epoch==2)
    );
    let second = Request::new(
        "second-recovery",
        Action::OpenWriter {
            session_id: SESSION.into(),
            expected_epoch: 2,
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &admission, second.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&second, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
}

#[test]
fn full_payload_has_already_charged_room_for_max_checkpoint_and_archive() {
    use morrow_agent_session_exec_v1_r2::session::{
        MAX_SESSION_STATE_BYTES, SESSION_CONTROL_RESERVE_BYTES,
    };
    let mut f = Fixture::new();
    f.writer();
    let mut tail = 0;
    loop {
        let out = f.append(&format!("large-{tail}"), tail, vec![9; 32 * 1024]);
        if matches!(out, Outcome::Session(_)) {
            tail += 1;
        } else {
            assert_eq!(out, Outcome::Rejected(Error::Limit));
            break;
        }
    }
    assert!(tail > 0 && tail < 32);
    let domain = hash(b"morrow/agent-session-exec-v1/session/state/2");
    let before = f
        .runtime
        .store_local()
        .load_agent_ledger_local(&domain, SESSION)
        .unwrap()
        .unwrap();
    assert!(before.payload().len() <= MAX_SESSION_STATE_BYTES);
    assert!(before.payload().len() > MAX_SESSION_STATE_BYTES - 2 * SESSION_CONTROL_RESERVE_BYTES);
    let seal = f.send(
        "payload-reserved-seal",
        Action::Checkpoint {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: tail,
            state: vec![5; 32 * 1024],
        },
    );
    assert!(
        matches!(seal,Outcome::Session(info) if info.checkpoint_sha256==hash(&vec![5;32*1024]))
    );
    let after = f
        .runtime
        .store_local()
        .load_agent_ledger_local(&domain, SESSION)
        .unwrap()
        .unwrap();
    assert_eq!(after.payload().len(), before.payload().len());
    assert_eq!(after.retained_bytes(), before.retained_bytes());
    assert!(
        matches!(f.send("payload-reserved-archive",Action::Archive{session_id:SESSION.into(),epoch:1,expected_tail:tail}),Outcome::Session(info) if info.archived)
    );
    let archived = f
        .runtime
        .store_local()
        .load_agent_ledger_local(&domain, SESSION)
        .unwrap()
        .unwrap();
    assert_eq!(archived.retained_bytes(), before.retained_bytes());
}
