#[test]
fn append_exact_original_frame_is_idempotent_but_changed_frame_conflicts() {
    let mut f = Fixture::new();
    f.writer();
    let req = Request::new(
        "batch",
        Action::Append {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 0,
            events: vec![Event {
                event_id: "unique".into(),
                body: b"first".to_vec(),
            }],
        },
    )
    .unwrap();
    let first = f.request(&req);
    assert_eq!(f.request(&req), first);
    let changed = Request::new(
        "batch",
        Action::Append {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 0,
            events: vec![Event {
                event_id: "unique".into(),
                body: b"changed".to_vec(),
            }],
        },
    )
    .unwrap();
    assert_eq!(f.request(&changed), Outcome::Rejected(Error::Conflict));
    assert!(matches!(f.snapshot(0,16),Outcome::Snapshot(s) if s.info.tail==1 && s.events.len()==1));
}

#[test]
fn handoff_requires_epoch_cas_and_invalidates_original_writer() {
    let mut f = Fixture::new();
    f.writer();
    let other = f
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
    let req = Request::new(
        "handoff",
        Action::OpenWriter {
            session_id: SESSION.into(),
            expected_epoch: 1,
        },
    )
    .unwrap();
    let bytes = f
        .host
        .dispatch(&mut f.runtime, &f.connection, &other, req.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&req,&bytes).unwrap().outcome,Outcome::Session(info) if info.epoch==2)
    );
    assert_eq!(
        f.append("stale", 0, vec![]),
        Outcome::Rejected(Error::Conflict)
    );
    let stolen = Request::new(
        "steal",
        Action::Append {
            session_id: SESSION.into(),
            epoch: 2,
            expected_tail: 0,
            events: vec![Event {
                event_id: "stolen".into(),
                body: vec![],
            }],
        },
    )
    .unwrap();
    assert_eq!(f.request(&stolen), Outcome::Rejected(Error::Denied));
    assert_eq!(
        f.send(
            "bad-handoff",
            Action::OpenWriter {
                session_id: SESSION.into(),
                expected_epoch: 1
            }
        ),
        Outcome::Rejected(Error::Conflict)
    );
    assert!(
        matches!(f.send("writer",Action::OpenWriter{session_id:SESSION.into(),expected_epoch:0}),Outcome::Session(info) if info.epoch==1)
    );
    assert!(matches!(f.snapshot(0,16),Outcome::Snapshot(s) if s.info.epoch==2));
}

#[test]
fn sealed_checkpoint_retention_reports_gap_and_never_reuses_event_id() {
    let mut f = Fixture::new();
    f.writer();
    f.append("a", 0, b"a".to_vec());
    f.append("b", 1, b"b".to_vec());
    assert_eq!(
        f.host
            .compact(&mut f.runtime, &f.connection, &f.admission, SESSION, 2, 1),
        Err(Error::Conflict)
    );
    f.send(
        "seal",
        Action::Checkpoint {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 2,
            state: b"checkpoint".to_vec(),
        },
    );
    assert_eq!(
        f.host
            .compact(&mut f.runtime, &f.connection, &f.admission, SESSION, 2, 1)
            .unwrap()
            .floor,
        3
    );
    assert!(
        matches!(f.snapshot(0,16),Outcome::Snapshot(s) if s.gap && s.events.is_empty() && s.info.tail==2 && s.checkpoint==b"checkpoint")
    );
    assert!(matches!(f.snapshot(2,16),Outcome::Snapshot(s) if !s.gap));
    assert_eq!(
        f.send(
            "reuse",
            Action::Append {
                session_id: SESSION.into(),
                epoch: 1,
                expected_tail: 2,
                events: vec![Event {
                    event_id: "a".into(),
                    body: b"a".to_vec()
                }]
            }
        ),
        Outcome::Rejected(Error::Conflict)
    );
    f.append("c", 2, b"c".to_vec());
    assert!(matches!(f.snapshot(0,16),Outcome::Snapshot(s) if s.gap && s.events[0].sequence==3));
}

#[test]
fn checkpoint_fence_is_exact_and_immutable_at_the_same_tail() {
    let mut f = Fixture::new();
    f.writer();
    f.append("a", 0, vec![]);
    assert_eq!(
        f.send(
            "bad-seal",
            Action::Checkpoint {
                session_id: SESSION.into(),
                epoch: 1,
                expected_tail: 0,
                state: vec![]
            }
        ),
        Outcome::Rejected(Error::Conflict)
    );
    assert_eq!(
        f.send(
            "unsealed-fork",
            Action::Create {
                session_id: "child".into(),
                parent: Some(SESSION.into()),
                parent_tail: 1
            }
        ),
        Outcome::Rejected(Error::Conflict)
    );
    f.send(
        "seal",
        Action::Checkpoint {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 1,
            state: b"fixed".to_vec(),
        },
    );
    assert_eq!(
        f.send(
            "replace",
            Action::Checkpoint {
                session_id: SESSION.into(),
                epoch: 1,
                expected_tail: 1,
                state: b"changed".to_vec()
            }
        ),
        Outcome::Rejected(Error::Conflict)
    );
    assert_eq!(
        f.send(
            "bad-fork",
            Action::Create {
                session_id: "child".into(),
                parent: Some(SESSION.into()),
                parent_tail: 0
            }
        ),
        Outcome::Rejected(Error::Conflict)
    );
    assert_eq!(f.snapshot(2, 16), Outcome::Rejected(Error::Conflict));
}
