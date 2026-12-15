//! Ordinary real Core Store qualification. No SDK-owned OS sandbox/backend.
use morrow_agent_session_exec_v1_r2::{
    Action, Error, ExecutionFacts, Intent, Outcome, Reply, Request, ToolPhase,
    authority::{Admission, Capabilities, SessionExecHost},
    hash,
};
use morrow_core::{
    dispatch::{Connection, HostRuntime},
    store::{EventBudget, Store},
};
use std::{
    path::PathBuf,
    sync::{
        Arc,
        atomic::{AtomicUsize, Ordering},
    },
};

const SESSION: &str = "session";
const OP: &str = "fixed-operation";
const EXPIRES: u64 = 1000;
const FIXED_ARTIFACT: &[u8] = b"fixed synthetic artifact for logical execution callbacks";
struct Fixture {
    _temp: tempfile::TempDir,
    path: PathBuf,
    artifact_path: PathBuf,
    runtime: HostRuntime,
    host: SessionExecHost,
    proposer_connection: Connection,
    executor_connection: Connection,
    proposer: Admission,
    executor: Admission,
}
fn proposer_capabilities() -> Capabilities {
    Capabilities {
        session_read: true,
        session_write: true,
        propose: true,
        execute: false,
        retire: false,
    }
}
fn executor_capabilities() -> Capabilities {
    Capabilities {
        session_read: true,
        session_write: false,
        propose: false,
        execute: true,
        retire: false,
    }
}
impl Fixture {
    fn new() -> Self {
        let temp = tempfile::tempdir().unwrap();
        let path = temp.path().join("single-core.sqlite");
        let runtime =
            HostRuntime::new(Store::open(&path, EventBudget::default()).unwrap()).unwrap();
        Self::from_runtime(temp, path, runtime)
    }
    fn from_runtime(temp: tempfile::TempDir, path: PathBuf, mut runtime: HostRuntime) -> Self {
        // Logical callbacks inspect immutable intent data; they never launch this artifact.
        let artifact_path = temp.path().join("fixed-artifact.bin");
        assert!(artifact_path.is_absolute());
        std::fs::write(&artifact_path, FIXED_ARTIFACT).unwrap();
        let proposer_connection = runtime.connect().unwrap();
        let executor_connection = runtime.connect().unwrap();
        let host = SessionExecHost::new(&mut runtime).unwrap();
        let proposer = host
            .admit(
                &runtime,
                &proposer_connection,
                proposer_capabilities(),
                proposer_capabilities(),
                vec![SESSION.into()],
                "test-domain".into(),
                EXPIRES,
                0,
            )
            .unwrap();
        let executor = host
            .admit(
                &runtime,
                &executor_connection,
                executor_capabilities(),
                executor_capabilities(),
                vec![SESSION.into()],
                "test-domain".into(),
                EXPIRES,
                0,
            )
            .unwrap();
        let mut fixture = Self {
            _temp: temp,
            path,
            artifact_path,
            runtime,
            host,
            proposer_connection,
            executor_connection,
            proposer,
            executor,
        };
        let request = Request::new(
            "create",
            Action::Create {
                session_id: SESSION.into(),
                parent: None,
                parent_tail: 0,
            },
        )
        .unwrap();
        assert!(matches!(
            fixture.dispatch(&request, false, 1),
            Outcome::Session(_)
        ));
        fixture
    }
    #[cfg(unix)]
    fn real_printf() -> Self {
        let mut fixture = Self::new();
        fixture.artifact_path = PathBuf::from("/usr/bin/printf");
        fixture
    }
    fn intent(&self) -> Intent {
        Intent {
            operation_id: OP.into(),
            program: self.artifact_path.to_str().unwrap().into(),
            argv: vec!["fixed-output".into()],
            cwd: self._temp.path().to_str().unwrap().into(),
            env: vec![morrow_agent_session_exec_v1_r2::Environment {
                name: "MORROW_FIXED".into(),
                value: "approved".into(),
            }],
            input: b"immutable-input".to_vec(),
            execution_domain: "test-domain".into(),
            max_runtime_ms: 1000,
            artifact_sha256: hash(&std::fs::read(&self.artifact_path).unwrap()),
        }
    }
    fn dispatch(&mut self, request: &Request, executor: bool, now: u64) -> Outcome {
        let (connection, admission) = if executor {
            (&self.executor_connection, &self.executor)
        } else {
            (&self.proposer_connection, &self.proposer)
        };
        let bytes = self
            .host
            .dispatch(
                &mut self.runtime,
                connection,
                admission,
                request.raw(),
                || now,
            )
            .unwrap();
        Reply::decode_for(request, &bytes).unwrap().outcome
    }
    fn propose(&mut self) -> Request {
        let request = Request::new(
            "propose",
            Action::Propose {
                session_id: SESSION.into(),
                intent: self.intent(),
            },
        )
        .unwrap();
        assert!(
            matches!(self.dispatch(&request,false,2),Outcome::Tool(info) if info.phase==ToolPhase::Proposed)
        );
        request
    }
    fn approve(&mut self) -> [u8; 32] {
        let review = self.host.review_tool(&self.runtime, OP, 3).unwrap();
        assert_eq!(review.intent, self.intent());
        assert_eq!(review.session_id, SESSION);
        assert_eq!(review.session_epoch, 0);
        self.host
            .approve(
                &mut self.runtime,
                &self.executor_connection,
                &self.executor,
                OP,
                review.proposal_sha256,
                review.intent_sha256,
                3,
            )
            .unwrap()
    }
    fn claim(&mut self, permit: [u8; 32]) -> [u8; 32] {
        let request = Request::new(
            "claim",
            Action::Claim {
                operation_id: OP.into(),
                permit,
            },
        )
        .unwrap();
        match self.dispatch(&request, true, 4) {
            Outcome::Claimed {
                info,
                intent,
                claim,
            } => {
                assert_eq!(info.phase, ToolPhase::DispatchUnknown);
                assert_eq!(intent, self.intent());
                claim
            }
            _ => panic!("first claim must win"),
        }
    }
    fn inspect(&mut self) -> ToolPhase {
        // R2 host clocks are monotonic across admissions. Historical phase
        // review uses current native ownership rather than stale admissions.
        self.host
            .inspect_tool_record(&self.runtime, OP)
            .unwrap()
            .phase
    }
}
fn facts() -> ExecutionFacts {
    ExecutionFacts {
        exit_code: Some(0),
        output_closed: true,
        stdout_sha256: hash(b"fixed-output"),
        stderr_sha256: hash(&[]),
        stdout_bytes: 12,
        stderr_bytes: 0,
    }
}
fn rejected(outcome: Outcome) {
    assert!(
        matches!(outcome, Outcome::Rejected(_)),
        "expected refusal: {outcome:?}"
    );
}

#[test]
fn proposal_and_approval_have_no_effect_and_claim_is_once() {
    let mut f = Fixture::new();
    f.propose();
    let permit = f.approve();
    let count = AtomicUsize::new(0);
    let claim = f.claim(permit);
    let request = Request::new(
        "claim-again",
        Action::Claim {
            operation_id: OP.into(),
            permit,
        },
    )
    .unwrap();
    rejected(f.dispatch(&request, true, 5));
    assert_eq!(count.load(Ordering::SeqCst), 0);
    let expected_intent = f.intent();
    let observed = f
        .host
        .execute_claimed(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            claim,
            || 6,
            |input| {
                assert_eq!(input, &expected_intent);
                assert_eq!(input.input, b"immutable-input");
                count.fetch_add(1, Ordering::SeqCst);
                Ok(facts())
            },
        )
        .unwrap();
    assert_eq!(observed, facts());
    assert!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || 7,
                |_| {
                    count.fetch_add(1, Ordering::SeqCst);
                    Ok(facts())
                }
            )
            .is_err()
    );
    assert_eq!(count.load(Ordering::SeqCst), 1);
    assert_eq!(f.inspect(), ToolPhase::DispatchUnknown);
}

// Keep the original test names for exact filters and qualification receipts.
include!("safe_exec/reports.rs");
include!("safe_exec/timeouts_and_restarts.rs");
include!("safe_exec/claim_authority.rs");
include!("safe_exec/unix_callback.rs");

fn retirement_admission(f: &Fixture, now: u64) -> Admission {
    let caps = Capabilities {
        session_read: true,
        retire: true,
        ..Capabilities::default()
    };
    f.host
        .admit(
            &f.runtime,
            &f.executor_connection,
            caps,
            caps,
            vec![SESSION.into()],
            "test-domain".into(),
            now + EXPIRES,
            now,
        )
        .unwrap()
}
fn record_review(f: &Fixture) -> morrow_agent_session_exec_v1_r2::safe_exec::ToolObservation {
    f.host.inspect_tool_record(&f.runtime, OP).unwrap()
}
fn run_observed(f: &mut Fixture, observed: ExecutionFacts) -> [u8; 32] {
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
            |_| Ok(observed),
        )
        .unwrap();
    claim
}
fn assert_no_callback(f: &mut Fixture, claim: [u8; 32], now: u64) {
    let calls = AtomicUsize::new(0);
    assert!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || now,
                |_| {
                    calls.fetch_add(1, Ordering::SeqCst);
                    Ok(facts())
                }
            )
            .is_err()
    );
    assert_eq!(calls.load(Ordering::SeqCst), 0);
}

include!("safe_exec/reconciliation.rs");
include!("safe_exec/retirement.rs");
