#[test]
fn admission_ceilings_scope_connection_and_revocation_are_enforced() {
    let mut f = Fixture::new();
    f.writer();
    let read = Capabilities {
        session_read: true,
        ..Capabilities::default()
    };
    assert!(matches!(
        f.host.admit(
            &f.runtime,
            &f.connection,
            read,
            caps(),
            vec![SESSION.into()],
            "domain".into(),
            100,
            1
        ),
        Err(Error::Denied)
    ));
    let reader = f
        .host
        .admit(
            &f.runtime,
            &f.connection,
            read,
            read,
            vec![SESSION.into()],
            "domain".into(),
            100,
            1,
        )
        .unwrap();
    let req = Request::new(
        "forbidden-write",
        Action::OpenWriter {
            session_id: SESSION.into(),
            expected_epoch: 1,
        },
    )
    .unwrap();
    let bytes = f
        .host
        .dispatch(&mut f.runtime, &f.connection, &reader, req.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
    assert_eq!(
        f.send(
            "outside",
            Action::Create {
                session_id: "not-nominated".into(),
                parent: None,
                parent_tail: 0
            }
        ),
        Outcome::Rejected(Error::Denied)
    );
    let foreign = f.runtime.connect().unwrap();
    let req = Request::new("foreign", Action::List).unwrap();
    let bytes = f
        .host
        .dispatch(&mut f.runtime, &foreign, &f.admission, req.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
    f.host.revoke(&f.admission).unwrap();
    assert_eq!(f.snapshot(0, 16), Outcome::Rejected(Error::Denied));
}

#[test]
fn restart_never_restores_writer_or_original_admission() {
    let mut f = Fixture::new();
    f.writer();
    let path = f.temp.path().join("original.sqlite");
    drop(f.runtime);
    let mut runtime =
        HostRuntime::new(Store::open(&path, EventBudget::default()).unwrap()).unwrap();
    let connection = runtime.connect().unwrap();
    let host = SessionExecHost::new(&mut runtime).unwrap();
    let admission = host
        .admit(
            &runtime,
            &connection,
            caps(),
            caps(),
            vec![SESSION.into()],
            "domain".into(),
            100,
            1,
        )
        .unwrap();
    let req = Request::new(
        "old-writer",
        Action::Append {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 0,
            events: vec![Event {
                event_id: "a".into(),
                body: vec![],
            }],
        },
    )
    .unwrap();
    let out = host
        .dispatch(&mut runtime, &connection, &admission, req.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &out).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
    let out = host
        .dispatch(&mut runtime, &connection, &f.admission, req.raw(), || 1)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &out).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
    let req = Request::new(
        "new-writer",
        Action::OpenWriter {
            session_id: SESSION.into(),
            expected_epoch: 1,
        },
    )
    .unwrap();
    let out = host
        .dispatch(&mut runtime, &connection, &admission, req.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&req,&out).unwrap().outcome,Outcome::Session(info) if info.epoch==2)
    );
}

#[test]
fn final_read_expiry_withholds_plaintext_and_lost_write_ack_is_unknown() {
    let mut f = Fixture::new();
    f.writer();
    f.append("a", 0, b"must not escape".to_vec());
    let req = Request::new(
        "expiring-read",
        Action::Snapshot {
            session_id: SESSION.into(),
            after: 0,
            limit: 16,
        },
    )
    .unwrap();
    let mut ticks = [1, 100].into_iter();
    let bytes = f
        .host
        .dispatch(
            &mut f.runtime,
            &f.connection,
            &f.admission,
            req.raw(),
            || ticks.next().unwrap(),
        )
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
    assert!(
        !bytes
            .windows(b"must not escape".len())
            .any(|b| b == b"must not escape")
    );
    let mut f = Fixture::new();
    f.writer();
    f.append("a", 0, b"committed source".to_vec());
    let req = Request::new(
        "lost-ack",
        Action::Append {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 1,
            events: vec![Event {
                event_id: "b".into(),
                body: b"committed".to_vec(),
            }],
        },
    )
    .unwrap();
    let mut ticks = [1, 1, 100].into_iter();
    let bytes = f
        .host
        .dispatch(
            &mut f.runtime,
            &f.connection,
            &f.admission,
            req.raw(),
            || ticks.next().unwrap(),
        )
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::CommitUnknown)
    );
    let read = Capabilities {
        session_read: true,
        ..Capabilities::default()
    };
    let reader = f
        .host
        .admit(
            &f.runtime,
            &f.connection,
            read,
            read,
            vec![SESSION.into()],
            "domain".into(),
            1000,
            100,
        )
        .unwrap();
    let inspect = Request::new(
        "current-recovery",
        Action::Snapshot {
            session_id: SESSION.into(),
            after: 0,
            limit: 16,
        },
    )
    .unwrap();
    let bytes = f
        .host
        .dispatch(
            &mut f.runtime,
            &f.connection,
            &reader,
            inspect.raw(),
            || 100,
        )
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&inspect,&bytes).unwrap().outcome,Outcome::Snapshot(snapshot) if snapshot.info.tail==2)
    );
    let bytes = f
        .host
        .dispatch(
            &mut f.runtime,
            &f.connection,
            &f.admission,
            req.raw(),
            || 100,
        )
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
}

#[test]
fn aggregate_reply_limit_rejects_without_partial_plaintext() {
    let mut f = Fixture::new();
    f.writer();
    for index in 0..4 {
        assert!(matches!(
            f.append(&format!("event-{index}"), index, vec![b'x'; 32 * 1024]),
            Outcome::Session(_)
        ));
    }
    assert_eq!(f.snapshot(0, 16), Outcome::Rejected(Error::Limit));
    assert!(matches!(f.snapshot(0,2),Outcome::Snapshot(s) if s.events.len()==2));
}

#[test]
fn list_is_bounded_to_host_nominations_and_clock_regression_denies() {
    let mut f = Fixture::new();
    f.create();
    assert!(
        matches!(f.send("list",Action::List),Outcome::Sessions(s) if s.len()==1 && s[0].session_id==SESSION)
    );
    let req = Request::new("backward", Action::List).unwrap();
    let bytes = f
        .host
        .dispatch(&mut f.runtime, &f.connection, &f.admission, req.raw(), || 0)
        .unwrap();
    assert_eq!(
        Reply::decode_for(&req, &bytes).unwrap().outcome,
        Outcome::Rejected(Error::Denied)
    );
    f.runtime.disconnect(&f.connection).unwrap();
    assert_eq!(f.snapshot(0, 16), Outcome::Rejected(Error::Denied));
}
