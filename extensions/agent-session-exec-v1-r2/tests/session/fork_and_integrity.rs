#[test]
fn fork_retains_its_sealed_baseline_when_parent_advances_and_reopens() {
    let mut f = Fixture::new();
    f.writer();
    f.append("a", 0, b"parent event".to_vec());
    f.send(
        "seal-first",
        Action::Checkpoint {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 1,
            state: b"fork baseline".to_vec(),
        },
    );
    assert!(
        matches!(f.send("fork",Action::Create{session_id:"child".into(),parent:Some(SESSION.into()),parent_tail:1}),Outcome::Session(info) if info.checkpoint_sealed && info.parent_checkpoint_sha256==Some(hash(b"fork baseline")))
    );
    f.append("parent-next", 1, vec![]);
    f.send(
        "seal-second",
        Action::Checkpoint {
            session_id: SESSION.into(),
            epoch: 1,
            expected_tail: 2,
            state: b"new parent checkpoint".to_vec(),
        },
    );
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
            vec!["child".into()],
            "domain".into(),
            100,
            1,
        )
        .unwrap();
    let req = Request::new(
        "child-recovery",
        Action::Snapshot {
            session_id: "child".into(),
            after: 0,
            limit: 16,
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &admission, req.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&req,&bytes).unwrap().outcome,Outcome::Snapshot(s) if s.info.parent_tail==1 && s.info.checkpoint_tail==0 && s.info.tail==0 && s.checkpoint==b"fork baseline" && s.info.parent_checkpoint_sha256==Some(hash(b"fork baseline")))
    );
}

#[test]
fn replacing_original_store_with_same_persisted_identity_does_not_transfer_authority() {
    let mut f = Fixture::new();
    f.writer();
    f.append("secret", 0, b"original session data".to_vec());
    let replacement = Store::open_existing(
        &f.temp.path().join("original.sqlite"),
        EventBudget::default(),
    )
    .unwrap();
    assert_eq!(
        replacement.tls_store_identity().unwrap(),
        f.runtime.store_local().tls_store_identity().unwrap()
    );
    let original = std::mem::replace(f.runtime.store_local_mut(), replacement);
    assert_eq!(f.snapshot(0, 16), Outcome::Rejected(Error::Denied));
    let _replacement = std::mem::replace(f.runtime.store_local_mut(), original);
    assert!(
        matches!(f.snapshot(0,16),Outcome::Snapshot(s) if s.events[0].event.body==b"original session data")
    );
}

#[test]
fn corrupt_canonical_state_overflow_and_parent_hash_return_rejection_without_panic() {
    use prost::Message;
    #[derive(Clone, PartialEq, Message)]
    struct Corrupt {
        #[prost(string, tag = "1")]
        id: String,
        #[prost(string, optional, tag = "2")]
        parent: Option<String>,
        #[prost(uint64, tag = "5")]
        tail: u64,
        #[prost(uint64, tag = "6")]
        floor: u64,
        #[prost(uint64, tag = "8")]
        revision: u64,
        #[prost(uint64, tag = "9")]
        checkpoint_tail: u64,
        #[prost(bool, tag = "16")]
        checkpoint_sealed: bool,
        #[prost(bytes = "vec", tag = "17")]
        parent_checkpoint: Vec<u8>,
    }
    for bad_parent in [false, true] {
        let mut f = Fixture::new();
        let corrupt = if bad_parent {
            Corrupt {
                id: SESSION.into(),
                parent: Some("parent".into()),
                tail: 0,
                floor: 1,
                revision: 1,
                checkpoint_tail: 0,
                checkpoint_sealed: false,
                parent_checkpoint: vec![1],
            }
        } else {
            Corrupt {
                id: SESSION.into(),
                parent: None,
                tail: u64::MAX,
                floor: 2,
                revision: 1,
                checkpoint_tail: u64::MAX,
                checkpoint_sealed: true,
                parent_checkpoint: vec![],
            }
        };
        let row = morrow_core::agent_ledger::Record::new(
            hash(b"morrow/agent-session-exec-v1/session/state/2"),
            SESSION,
            1,
            corrupt.encode_to_vec(),
        )
        .unwrap();
        // Corrupt the original live Store through SQLite itself. Production
        // ledger APIs must keep denying legacy writes while its owner is live;
        // this fixture deliberately bypasses that API without replacing owner.
        let database = rusqlite::Connection::open(f.temp.path().join("original.sqlite")).unwrap();
        assert_eq!(
            database
                .execute(
                    "INSERT INTO agent_ledger(domain,id,revision,payload) VALUES(?1,?2,?3,?4)",
                    rusqlite::params![
                        row.domain().as_slice(),
                        row.id(),
                        row.revision() as i64,
                        row.container()
                    ],
                )
                .unwrap(),
            1
        );
        drop(database);
        assert_eq!(
            f.runtime
                .store_local()
                .load_agent_ledger_local(&row.domain(), row.id())
                .unwrap()
                .unwrap()
                .container(),
            row.container()
        );
        let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| f.snapshot(0, 16)));
        assert!(matches!(
            outcome.unwrap(),
            Outcome::Rejected(Error::Invalid | Error::Limit)
        ));
    }
}
