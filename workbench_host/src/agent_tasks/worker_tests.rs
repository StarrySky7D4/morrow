// Ordinary disposable SQLite + WAT qualify owner movement and maintenance;
// they do not exercise ProtectedSession, DPAPI or a native child process.
use super::*;
use morrow_agent_session_exec_v1_r2::{Action, Request, authority::Capabilities};
use morrow_agent_session_process_v1_host::{
    AgentProcessPackage, Declaration,
    catalog::{Approval, Catalog, Revisions},
};
use morrow_core::{
    dispatch::HostRuntime,
    plugin_package::{Package, catalog::Catalog as BaseCatalog, registry::Registry},
    store::{EventBudget, Store},
};
use morrow_plugin_runtime::Limits;
use std::{sync::atomic::AtomicUsize, time::Instant};
use zeroize::Zeroizing;

const ID: &str = "org.example.original-agent-owner";
static SERIAL: Mutex<()> = Mutex::new(());
struct OrdinaryOwner {
    runtime: HostRuntime,
    manager: Manager,
    _catalog: Catalog,
    _temp: tempfile::TempDir,
    identity: Box<u64>,
    imports: Arc<AtomicUsize>,
    fail_prepare: Arc<AtomicBool>,
    fail_finish: Arc<AtomicBool>,
}
impl HostOwner for OrdinaryOwner {
    fn runtime(&self) -> &HostRuntime {
        &self.runtime
    }
    fn runtime_mut(&mut self) -> &mut HostRuntime {
        &mut self.runtime
    }
    fn prepare_io(&mut self) -> Result<(), JobError> {
        self.imports.fetch_add(1, Ordering::SeqCst);
        if self.fail_prepare.load(Ordering::Acquire) {
            return Err(JobError::Unavailable);
        }
        Ok(())
    }
    fn finish_io(&mut self) -> Result<(), JobError> {
        if self.fail_finish.load(Ordering::Acquire) {
            return Err(JobError::Unavailable);
        }
        Ok(())
    }
}
impl ManagedHostOwner for OrdinaryOwner {
    fn manager(&self) -> Option<&Manager> {
        Some(&self.manager)
    }
    fn with_managed_runtime<T>(
        &mut self,
        action: impl FnOnce(&Manager, &mut HostRuntime) -> T,
    ) -> Option<T> {
        Some(action(&self.manager, &mut self.runtime))
    }
}
fn fixture() -> (OrdinaryOwner, CatalogManagedPackage, AgentContext) {
    fixture_with_process(true)
}
fn fixture_with_process(process_read: bool) -> (OrdinaryOwner, CatalogManagedPackage, AgentContext) {
    fixture_with_expiry(process_read, 60_000)
}
fn fixture_with_expiry(process_read: bool, package_expires: u64) -> (OrdinaryOwner, CatalogManagedPackage, AgentContext) {
    let temp = tempfile::tempdir().unwrap();
    let wasm = wat::parse_str(r#"(module
      (import "morrow_task_v1" "read_input" (func $read (param i32 i32) (result i32)))
      (import "morrow_task_v1" "complete" (func $done (param i32 i32) (result i32)))
      (import "morrow_agent_session_process_v1" "call" (func $call (param i32 i32 i32 i32) (result i32)))
      (memory (export "memory") 6)
      (func (export "morrow_run") (result i32) (local $input i32) (local $reply i32)
        (local.set $input (call $read (i32.const 0) (i32.const 131072)))
        (drop (call $call (i32.const 0) (local.get $input) (i32.const 131072) (i32.const 131072)))
        (local.set $reply (call $call (i32.const 0) (local.get $input) (i32.const 131072) (i32.const 131072)))
        (drop (call $done (i32.const 131072) (local.get $reply))) i32.const 0))"#).unwrap();
    let base = Package::build(
        Package::manifest_for_task(ID, "1.0.0", &wasm, vec![]),
        &wasm,
    )
    .unwrap();
    assert!(base.io_declaration().is_none());
    let registry = Registry::open(
        &temp.path().join("registry"),
        BaseCatalog::open(&temp.path().join("packages")).unwrap(),
    )
    .unwrap();
    let mut manager = Manager::new(
        registry,
        Limits {
            fuel: 100_000_000,
            memory_bytes: 16 * 1024 * 1024,
            host_calls: 16,
        },
    );
    manager.install_package(base.archive()).unwrap();
    manager.select(&base, manager.revision()).unwrap();
    manager
        .set_enabled(ID, base.digest(), true, manager.revision())
        .unwrap();
    let mut runtime = HostRuntime::new(
        Store::open(&temp.path().join("ordinary.sqlite"), EventBudget::default()).unwrap(),
    )
    .unwrap();
    let host = Arc::new(SessionExecHost::new(&mut runtime).unwrap());
    let rights = Capabilities {
        session_read: true,
        session_write: true,
        ..Default::default()
    };
    let pc = morrow_agent_process_control_v1::Capabilities {
        read: process_read,
        ..Default::default()
    };
    let wrapper = AgentProcessPackage::build(
        Package::decode(base.archive()).unwrap(),
        Declaration {
            session: rights,
            process: pc,
            sessions: if process_read { vec!["session".into()] }
            else { vec!["session".into(), "session-b".into()] },
            execution_domain: "domain".into(),
        },
    )
    .unwrap();
    let mut catalog = Catalog::open(&temp.path().join("wrappers"), true).unwrap();
    let revisions = |c: &Catalog, m: &Manager| Revisions {
        catalog: c.revision(),
        manager: m.revision(),
    };
    let expected = revisions(&catalog, &manager);
    catalog
        .install(
            wrapper.archive(),
            wrapper.review_sha256(),
            &mut manager,
            expected,
        )
        .unwrap();
    let expected = revisions(&catalog, &manager);
    catalog
        .select(wrapper.review_sha256(), &mut manager, expected)
        .unwrap();
    let expected = revisions(&catalog, &manager);
    catalog
        .approve(
            ID,
            wrapper.review_sha256(),
            Approval {
                session: rights,
                process: pc,
                sessions: if process_read { vec!["session".into()] }
            else { vec!["session".into(), "session-b".into()] },
                execution_domain: "domain".into(),
            },
            &mut manager,
            expected,
        )
        .unwrap();
    let expected = revisions(&catalog, &manager);
    catalog
        .set_enabled(ID, wrapper.review_sha256(), true, &mut manager, expected)
        .unwrap();
    let expected = revisions(&catalog, &manager);
    let package = catalog
        .connect(
            ID,
            wrapper.review_sha256(),
            &mut manager,
            &mut runtime,
            &host,
            expected,
            package_expires,
            1,
        )
        .unwrap();
    let executor_connection = Arc::new(runtime.connect().unwrap());
    let executor_rights = Capabilities {
        session_read: true,
        execute: true,
        ..Default::default()
    };
    let executor_admission = host
        .admit(
            &runtime,
            &executor_connection,
            executor_rights,
            executor_rights,
            if process_read { vec!["session".into()] }
            else { vec!["session".into(), "session-b".into()] },
            "domain".into(),
            60_000,
            1,
        )
        .unwrap();
    let resources = BorrowedNativeResources::for_owner(&runtime).unwrap();
    let context = AgentContext::new(
        host,
        ProcessHost::default(),
        resources,
        None,
        executor_connection,
        executor_admission,
    )
    .unwrap_or_else(|_| panic!("ordinary context rejected"));
    let owner = OrdinaryOwner {
        runtime,
        manager,
        _catalog: catalog,
        _temp: temp,
        identity: Box::new(37),
        imports: Arc::new(AtomicUsize::new(0)),
        fail_prepare: Arc::new(AtomicBool::new(false)),
        fail_finish: Arc::new(AtomicBool::new(false)),
    };
    (owner, package, context)
}
fn spawn(
    owner: OrdinaryOwner,
    package: CatalogManagedPackage,
    context: AgentContext,
) -> AgentWorker<OrdinaryOwner> {
    AgentWorker::spawn(
        owner,
        package,
        context,
        ProductGate::default(),
        AgentLimits::default(),
        60_000,
        Arc::new(|| 6),
    )
    .unwrap_or_else(|_| panic!("ordinary owner spawn failed"))
}
fn join(worker: &mut AgentWorker<OrdinaryOwner>) -> AgentExit<OrdinaryOwner> {
    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        if let Some(exit) = worker.try_reclaim().unwrap() {
            return exit;
        }
        assert!(
            Instant::now() < deadline,
            "actual agent join remained pending"
        );
        std::thread::sleep(Duration::from_millis(2));
    }
}
fn reply(handle: &mut AgentCommandHandle) -> AgentReply {
    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        if let Some(reply) = handle.try_read().unwrap() {
            return reply;
        }
        assert!(Instant::now() < deadline, "reply remained pending");
        std::thread::sleep(Duration::from_millis(2));
    }
}
fn create(package: &CatalogManagedPackage) -> Vec<u8> {
    Request::new_for_generation(
        "original-create",
        package.generation(),
        Action::Create {
            session_id: "session".into(),
            parent: None,
            parent_tail: 0,
        },
    )
    .unwrap()
    .raw()
    .to_vec()
}
#[test]
fn original_owner_moves_and_maintains_each_import_without_io_carrier() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, context) = fixture();
    let address = (&*owner.identity) as *const u64 as usize;
    let binding = owner.runtime.binding();
    let proposer = package.shared_connection();
    let executor = context.executor_connection.clone();
    let imports = owner.imports.clone();
    let input = create(&package);
    let mut worker = spawn(owner, package, context);
    let mut handle = worker
        .submit(AgentCommand::RunFrame(Zeroizing::new(input)))
        .unwrap();
    let answer = reply(&mut handle);
    let AgentReply::Frame(run) = &answer else {
        panic!("expected real WAT task report");
    };
    assert_eq!(run.report.outcome, Ok(0));
    assert_eq!(imports.load(Ordering::SeqCst), 2);
    assert_eq!(worker.progress().imported_frames, 2);
    worker.stop();
    let exit = join(&mut worker);
    assert_eq!(address, (&*exit.owner.identity) as *const u64 as usize);
    assert_eq!(binding, exit.owner.runtime.binding());
    assert!(exit.disconnect.is_ok());
    assert!(exit.owner.runtime.connection_phase(&proposer).is_err());
    assert!(exit.owner.runtime.connection_phase(&executor).is_err());
    assert!(exit.cleanup.is_none());
}
#[test]
fn failed_original_maintenance_prevents_first_import_effect_and_returns_owner() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, context) = fixture();
    let imports = owner.imports.clone();
    let host = context.host.clone();
    owner.fail_prepare.store(true, Ordering::Release);
    let input = create(&package);
    let mut worker = spawn(owner, package, context);
    let mut handle = worker
        .submit(AgentCommand::RunFrame(Zeroizing::new(input)))
        .unwrap();
    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        match handle.try_read() {
            Err(AgentError::Unknown) => break,
            Ok(None) => {}
            _ => panic!("maintenance loss must not deliver success"),
        }
        assert!(Instant::now() < deadline);
        std::thread::sleep(Duration::from_millis(2));
    }
    assert_eq!(imports.load(Ordering::SeqCst), 1);
    worker.stop();
    let mut exit = join(&mut worker);
    assert!(exit.disconnect.is_ok());
    let connection = exit.owner.runtime.connect().unwrap();
    let caps = Capabilities {
        session_read: true,
        ..Default::default()
    };
    // A failed maintenance hook cannot have created the proposed session.
    let grant = host
        .admit(
            &exit.owner.runtime,
            &connection,
            caps,
            caps,
            vec!["session".into()],
            "domain".into(),
            60_000,
            7,
        )
        .unwrap();
    let request = Request::new_for_generation(
        "read-uncreated",
        host.generation(&exit.owner.runtime).unwrap(),
        Action::Snapshot {
            session_id: "session".into(),
            after: 0,
            limit: 1,
        },
    )
    .unwrap();
    let output = host
        .dispatch(
            &mut exit.owner.runtime,
            &connection,
            &grant,
            request.raw(),
            || 7,
        )
        .unwrap();
    assert!(matches!(
        morrow_agent_session_exec_v1_r2::Reply::decode_for(&request, &output)
            .unwrap()
            .outcome,
        morrow_agent_session_exec_v1_r2::Outcome::Rejected(
            morrow_agent_session_exec_v1_r2::Error::NotFound
        )
    ));
    exit.owner.runtime.disconnect(&connection).unwrap();
}
#[test]
fn maintenance_repair_does_not_reclose_confirmed_original_connections() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, context) = fixture();
    let failed = owner.fail_finish.clone();
    failed.store(true, Ordering::Release);
    let mut worker = spawn(owner, package, context);
    worker.stop();
    let mut exit = join(&mut worker);
    assert!(exit.disconnect.is_ok());
    assert_eq!(exit.maintenance, Err(AgentError::Maintenance));
    let mut cleanup = exit.cleanup.take().expect("retained exact cleanup");
    assert!(cleanup.package_closed && cleanup.executor_closed);
    failed.store(false, Ordering::Release);
    cleanup.repair(&mut exit.owner).unwrap();
    assert_eq!(*exit.owner.identity, 37);
}

fn scheduler() -> (Arc<tokio::runtime::Runtime>, Arc<AtomicUsize>) {
    let stopped = Arc::new(AtomicUsize::new(0));
    let observed = stopped.clone();
    let runtime = Arc::new(
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .on_thread_stop(move || {
                observed.fetch_add(1, Ordering::SeqCst);
            })
            .build()
            .unwrap(),
    );
    // Exercise real scheduler threads, not a fake runtime or release counter.
    runtime.block_on(async {
        tokio::spawn(async {}).await.unwrap();
    });
    (runtime, stopped)
}
fn joined_pending(worker: &mut AgentWorker<OrdinaryOwner>) {
    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        assert!(
            worker.try_reclaim().unwrap().is_none(),
            "owner returned before scheduler retirement"
        );
        if worker.pending_exit.is_some() {
            break;
        }
        assert!(Instant::now() < deadline, "actual OS join remained pending");
        std::thread::sleep(Duration::from_millis(2));
    }
    assert!(
        worker.join.is_none(),
        "a pending Exit follows actual OS join"
    );
}
#[test]
fn sole_scheduler_is_synchronously_retired_after_actual_worker_join() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, mut context) = fixture();
    let (runtime, stopped) = scheduler();
    // Private test injection exercises the exact scheduler token without a
    // provisioned child backend. It does not qualify native process behavior.
    context.scheduler =
        Some(SchedulerLease::new(runtime.clone(), context.resources.clone()).unwrap());
    drop(runtime);
    let mut worker = spawn(owner, package, context);
    assert_eq!(stopped.load(Ordering::SeqCst), 0);
    worker.stop();
    let exit = join(&mut worker);
    assert_eq!(*exit.owner.identity, 37);
    assert_eq!(worker.progress().scheduler, AgentSchedulerPhase::Shutdown);
    assert!(
        stopped.load(Ordering::SeqCst) >= 2,
        "real scheduler threads stopped"
    );
}
#[test]
fn external_scheduler_arc_keeps_joined_original_owner_pending() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, mut context) = fixture();
    let address = (&*owner.identity) as *const u64 as usize;
    let (runtime, stopped) = scheduler();
    context.scheduler =
        Some(SchedulerLease::new(runtime.clone(), context.resources.clone()).unwrap());
    let mut worker = spawn(owner, package, context);
    worker.stop();
    joined_pending(&mut worker);
    assert_eq!(
        worker.progress().scheduler,
        AgentSchedulerPhase::WaitingForReferences
    );
    assert_eq!(
        address,
        (&*worker.pending_exit.as_ref().unwrap().owner.identity) as *const u64 as usize
    );
    assert_eq!(stopped.load(Ordering::SeqCst), 0);
    drop(runtime);
    let exit = join(&mut worker);
    assert_eq!(address, (&*exit.owner.identity) as *const u64 as usize);
    assert!(stopped.load(Ordering::SeqCst) >= 2);
}
#[test]
fn tokio_context_cannot_retire_scheduler_or_return_joined_owner() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, mut context) = fixture();
    let (runtime, stopped) = scheduler();
    let handle = runtime.handle().clone();
    context.scheduler =
        Some(SchedulerLease::new(runtime.clone(), context.resources.clone()).unwrap());
    drop(runtime);
    let mut worker = spawn(owner, package, context);
    worker.stop();
    {
        let _entered = handle.enter();
        joined_pending(&mut worker);
        assert_eq!(
            worker.progress().scheduler,
            AgentSchedulerPhase::TokioContext
        );
        assert_eq!(stopped.load(Ordering::SeqCst), 0);
    }
    // A Handle is not a strong Arc<Runtime>; outside its entered context the
    // original token can become sole owner and synchronously shut it down.
    let exit = join(&mut worker);
    assert_eq!(*exit.owner.identity, 37);
    assert_eq!(worker.progress().scheduler, AgentSchedulerPhase::Shutdown);
    assert!(stopped.load(Ordering::SeqCst) >= 2);
}
#[test]
fn repeated_unused_contexts_release_their_keepalive_without_native_effects() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, original) = fixture();
    for _ in 0..8 {
        let (runtime, stopped) = scheduler();
        let mut unused = AgentContext::new(
            original.host.clone(),
            ProcessHost::default(),
            original.resources.clone(),
            None,
            original.executor_connection.clone(),
            original.executor_admission.clone(),
        )
        .unwrap_or_else(|_| panic!("unused context rejected"));
        // Same private token injection as the scheduler-only tests. No
        // backend, worker, grant change or child process is substituted.
        unused.scheduler =
            Some(SchedulerLease::new(runtime.clone(), unused.resources.clone()).unwrap());
        let weak_runtime = Arc::downgrade(&runtime);
        drop(runtime);
        drop(unused);
        assert!(
            weak_runtime.upgrade().is_none(),
            "sole unused scheduler must be synchronously retired"
        );
        assert_eq!(agent_scheduler_status().retained_debts, 0);
        assert!(stopped.load(Ordering::SeqCst) >= 2);
    }
    assert_eq!(owner.imports.load(Ordering::SeqCst), 0);
    assert!(original.resources.is_clean().unwrap());
    let mut worker = spawn(owner, package, original);
    worker.stop();
    assert!(join(&mut worker).disconnect.is_ok());
}
#[test]
fn unused_context_and_lease_keep_async_runtime_alias_until_explicit_reap() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, original) = fixture();
    let binding = owner.runtime.binding();
    assert_eq!(agent_scheduler_status().retained_debts, 0);
    for direct_lease_drop in [false, true] {
        let (runtime, stopped) = scheduler();
        let weak_runtime = Arc::downgrade(&runtime);
        let mut unused = AgentContext::new(
            original.host.clone(),
            ProcessHost::default(),
            original.resources.clone(),
            None,
            original.executor_connection.clone(),
            original.executor_admission.clone(),
        )
        .unwrap_or_else(|_| panic!("unused context rejected"));
        unused.scheduler =
            Some(SchedulerLease::new(runtime.clone(), unused.resources.clone()).unwrap());
        let captured_runtime = runtime.clone();
        let (release, released) = tokio::sync::oneshot::channel();
        let (entered, entered_rx) = mpsc::channel();
        let (finished, finished_rx) = mpsc::channel();
        let task = runtime.spawn(async move {
            assert!(tokio::runtime::Handle::try_current().is_ok());
            entered.send(()).unwrap();
            released.await.unwrap();
            // Actual Tokio task capture outlives the clean native count.
            // Its Arc must never become the last scheduler owner here.
            drop(captured_runtime);
            finished.send(()).unwrap();
        });
        entered_rx.recv_timeout(Duration::from_secs(5)).unwrap();
        assert!(unused.resources.is_clean().unwrap());
        drop(runtime);
        if direct_lease_drop {
            // Also cover token destruction without AgentContext's earlier
            // release_unused call; both paths must retain the same debt.
            drop(unused.scheduler.take());
        }
        drop(unused);
        assert_eq!(agent_scheduler_status().retained_debts, 1);
        assert_eq!(agent_scheduler_status().active_tokens, 0);
        assert_eq!(weak_runtime.strong_count(), 2);
        assert_eq!(stopped.load(Ordering::SeqCst), 0);
        assert_eq!(reap_agent_scheduler_debts().unwrap(), 0);
        assert_eq!(agent_scheduler_status().retained_debts, 1);
        release.send(()).unwrap();
        finished_rx.recv_timeout(Duration::from_secs(5)).unwrap();
        assert_eq!(reap_agent_scheduler_debts().unwrap(), 1);
        assert!(weak_runtime.upgrade().is_none());
        assert!(stopped.load(Ordering::SeqCst) >= 2);
        assert_eq!(agent_scheduler_status().retained_debts, 0);
        drop(task);
    }
    assert_eq!(owner.imports.load(Ordering::SeqCst), 0);
    assert_eq!(owner.runtime.binding(), binding);
    let mut worker = spawn(owner, package, original);
    worker.stop();
    assert!(join(&mut worker).disconnect.is_ok());
}
#[test]
fn scheduler_debt_is_bounded_visible_and_explicitly_reaped_without_core_copy() {
    let _serial = SERIAL.lock().unwrap_or_else(|e| e.into_inner());
    let (owner, package, context) = fixture();
    let binding = owner.runtime.binding();
    assert_eq!(agent_scheduler_status().retained_debts, 0);
    for _ in 0..MAX_AGENT_SCHEDULERS {
        let (runtime, _) = scheduler();
        let lease = SchedulerLease::new(runtime.clone(), context.resources.clone()).unwrap();
        lease.mark_started();
        drop(runtime);
        // Models an uncertain abandoned token. No native child, second Core
        // or protected owner is invented to make its cleanup appear ready.
        drop(lease);
    }
    let status = agent_scheduler_status();
    assert_eq!(status.retained_debts, MAX_AGENT_SCHEDULERS);
    assert_eq!(status.active_tokens, 0);
    let (extra, _) = scheduler();
    assert_eq!(
        SchedulerLease::new(extra.clone(), context.resources.clone()).err(),
        Some(AgentError::Limit)
    );
    assert_eq!(
        Arc::strong_count(&extra),
        1,
        "refused token returns original scheduler ownership"
    );
    drop(extra);
    assert_eq!(owner.runtime.binding(), binding);
    assert_eq!(reap_agent_scheduler_debts().unwrap(), MAX_AGENT_SCHEDULERS);
    assert_eq!(agent_scheduler_status().retained_debts, 0);
    let mut worker = spawn(owner, package, context);
    worker.stop();
    let exit = join(&mut worker);
    assert_eq!(exit.owner.runtime.binding(), binding);
}
include!("native_session_worker_tests.rs");
include!("agent_product_tests.rs");
include!("agent_product_wire_tests.rs");
include!("worker_ledger_lifecycle_tests.rs");
include!("claimed_start_delivery_tests.rs");
