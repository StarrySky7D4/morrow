use morrow_agent_session_exec_v1_r2::{
    Action, Error, Event, Outcome, Reply, Request,
    authority::{Admission, Capabilities, SessionExecHost},
    hash,
};
use morrow_core::{
    dispatch::{Connection, HostRuntime},
    store::{EventBudget, Store},
};

const SESSION: &str = "session-a";
fn caps() -> Capabilities {
    Capabilities {
        session_read: true,
        session_write: true,
        propose: true,
        execute: true,
        retire: true,
    }
}
struct Fixture {
    temp: tempfile::TempDir,
    runtime: HostRuntime,
    connection: Connection,
    host: SessionExecHost,
    admission: Admission,
}
impl Fixture {
    fn new() -> Self {
        Self::new_with_budget(EventBudget::default())
    }
    fn new_with_budget(budget: EventBudget) -> Self {
        let temp = tempfile::tempdir().unwrap();
        let mut runtime =
            HostRuntime::new(Store::open(&temp.path().join("original.sqlite"), budget).unwrap())
                .unwrap();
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
        Self {
            temp,
            runtime,
            connection,
            host,
            admission,
        }
    }
    fn send(&mut self, id: &str, action: Action) -> Outcome {
        let request = Request::new(id, action).unwrap();
        self.request(&request)
    }
    fn request(&mut self, request: &Request) -> Outcome {
        let bytes = self
            .host
            .dispatch(
                &mut self.runtime,
                &self.connection,
                &self.admission,
                request.raw(),
                || 1,
            )
            .unwrap();
        Reply::decode_for(request, &bytes).unwrap().outcome
    }
    fn create(&mut self) {
        assert!(matches!(
            self.send(
                "create",
                Action::Create {
                    session_id: SESSION.into(),
                    parent: None,
                    parent_tail: 0
                }
            ),
            Outcome::Session(_)
        ));
    }
    fn writer(&mut self) {
        self.create();
        assert!(
            matches!(self.send("writer",Action::OpenWriter{session_id:SESSION.into(),expected_epoch:0}),Outcome::Session(info) if info.epoch==1)
        );
    }
    fn append(&mut self, id: &str, tail: u64, body: Vec<u8>) -> Outcome {
        self.send(
            id,
            Action::Append {
                session_id: SESSION.into(),
                epoch: 1,
                expected_tail: tail,
                events: vec![Event {
                    event_id: id.into(),
                    body,
                }],
            },
        )
    }
    fn snapshot(&mut self, after: u64, limit: u32) -> Outcome {
        self.send(
            "read",
            Action::Snapshot {
                session_id: SESSION.into(),
                after,
                limit,
            },
        )
    }
}

#[test]
fn durable_history_checkpoint_fork_archive_and_reopen() {
    let mut f = Fixture::new();
    f.writer();
    assert!(
        matches!(f.append("event-1",0,b"opaque\0\xff".to_vec()),Outcome::Session(info) if info.tail==1)
    );
    assert!(
        matches!(f.send("seal",Action::Checkpoint{session_id:SESSION.into(),epoch:1,expected_tail:1,state:b"model checkpoint".to_vec()}),Outcome::Session(info) if info.checkpoint_sealed && info.checkpoint_sha256==hash(b"model checkpoint"))
    );
    assert!(
        matches!(f.send("fork",Action::Create{session_id:"child".into(),parent:Some(SESSION.into()),parent_tail:1}),Outcome::Session(info) if info.parent_tail==1 && info.tail==0)
    );
    assert!(
        matches!(f.send("archive",Action::Archive{session_id:SESSION.into(),epoch:1,expected_tail:1}),Outcome::Session(info) if info.archived)
    );
    assert_eq!(
        f.append("event-2", 1, b"denied".to_vec()),
        Outcome::Rejected(Error::Denied)
    );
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
            vec![SESSION.into(), "child".into()],
            "synthetic-local".into(),
            100,
            1,
        )
        .unwrap();
    let req = Request::new(
        "after-reopen",
        Action::Snapshot {
            session_id: SESSION.into(),
            after: 0,
            limit: 16,
        },
    )
    .unwrap();
    let bytes = host
        .dispatch(&mut runtime, &connection, &admission, req.raw(), || 1)
        .unwrap();
    assert!(
        matches!(Reply::decode_for(&req,&bytes).unwrap().outcome,Outcome::Snapshot(s) if s.info.archived && s.events[0].event.body==b"opaque\0\xff" && s.checkpoint==b"model checkpoint")
    );
    assert!(runtime.store_local().card(SESSION).unwrap().is_none());
    runtime.store_local().integrity_check().unwrap();
}

// Keep the original test names for exact filters and qualification receipts.
include!("session/writing_and_checkpoints.rs");
include!("session/admission.rs");
include!("session/fork_and_integrity.rs");

fn reviewed_retirement(f: &Fixture) -> Admission {
    let rights = Capabilities {
        retire: true,
        ..Capabilities::default()
    };
    f.host
        .admit(
            &f.runtime,
            &f.connection,
            rights,
            rights,
            vec![SESSION.into(), "child".into()],
            "synthetic-local".into(),
            100,
            1,
        )
        .unwrap()
}

include!("session/capacity.rs");
include!("session/retirement.rs");
include!("session/generation.rs");
include!("session/compaction.rs");
