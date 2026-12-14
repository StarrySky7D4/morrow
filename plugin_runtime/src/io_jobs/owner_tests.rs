use super::*;
use morrow_core::{
    plugin_package::{Package, io},
    store::Store,
};

struct Owner {
    runtime: HostRuntime,
    token: Arc<()>,
    finished: bool,
}
impl HostOwner for Owner {
    fn runtime(&self) -> &HostRuntime {
        &self.runtime
    }
    fn runtime_mut(&mut self) -> &mut HostRuntime {
        &mut self.runtime
    }
    fn prepare_io(&mut self) -> Result<(), JobError> {
        panic!("readonly must not trigger write preparation")
    }
    fn finish_io(&mut self) -> Result<(), JobError> {
        self.finished = true;
        Ok(())
    }
}
fn fixture() -> (tempfile::TempDir, Owner, Session) {
    let dir = tempfile::tempdir().unwrap();
    let wasm = wat::parse_str(
        r#"(module
        (import "morrow_task_v1" "complete" (func $done (param i32 i32) (result i32)))
        (memory (export "memory") 1) (data (i32.const 0) "ok")
        (func (export "morrow_run") (result i32)
            i32.const 0 i32.const 2 call $done drop i32.const 0))"#,
    )
    .unwrap();
    let mut manifest = Package::manifest_for_task("org.example.owner.unit", "1.0.0", &wasm, vec![]);
    manifest.required_features.push(io::FEATURE.into());
    manifest.io_declaration = Some(io::declaration(
        vec![IoCapability::FileRead],
        vec!["io.invoke".into()],
    ));
    let package = PreparedPackage::new(
        Package::build(manifest, &wasm).unwrap(),
        crate::Limits::default(),
    )
    .unwrap();
    let mut runtime =
        HostRuntime::new(Store::open(&dir.path().join("db"), Default::default()).unwrap()).unwrap();
    let connection = package.connect(&mut runtime).unwrap();
    (
        dir,
        Owner {
            runtime,
            token: Arc::new(()),
            finished: false,
        },
        Session::Raw(package, connection),
    )
}
#[test]
fn failed_thread_spawn_returns_staged_original_owner() {
    let (_dir, owner, session) = fixture();
    let token = owner.token.clone();
    let binding = owner.runtime.binding();
    spawn::FAIL_OWNER_SPAWN.set(true);
    let failure = match IoWorker::spawn_session_owned(session, owner, None, 1, JobLimits::default())
    {
        Err(failure) => failure,
        Ok(_) => panic!("injected spawn unexpectedly succeeded"),
    };
    assert_eq!(failure.error, JobError::Spawn);
    assert!(Arc::ptr_eq(&failure.owner.token, &token));
    assert_eq!(failure.owner.runtime.binding(), binding);
    assert!(!failure.owner.finished);
}
#[test]
fn readonly_malformed_input_does_not_invoke_owner_write_preparation() {
    let (_dir, owner, session) = fixture();
    let usage = owner.runtime.store_local().pending_usage().unwrap();
    let mut worker =
        IoWorker::spawn_session_owned(session, owner, None, 1, JobLimits::default()).unwrap();
    let mut job = worker
        .submit_routed(vec![1], JobRouter::ReadOnly, Duration::from_secs(10), None)
        .unwrap();
    let deadline = Instant::now() + Duration::from_secs(10);
    loop {
        match job.read(4096) {
            Ok(Some(report)) => {
                assert_eq!(report.task.execution.outcome, Err(Fault::TaskProtocol));
                assert_eq!(report.calls, 0);
                break;
            }
            Ok(None) => {
                assert!(Instant::now() < deadline);
                thread::sleep(Duration::from_millis(1));
            }
            Err(error) => panic!("readonly result {error:?}"),
        }
    }
    worker.stop();
    let exit = loop {
        if let Some(exit) = worker.try_reclaim().unwrap() {
            break exit;
        }
        assert!(Instant::now() < deadline);
        thread::sleep(Duration::from_millis(1));
    };
    assert_eq!(exit.result, Ok(()));
    assert_eq!(exit.maintenance, Ok(()));
    assert!(exit.owner.finished);
    assert_eq!(
        exit.owner.runtime.store_local().pending_usage().unwrap(),
        usage
    );
}
