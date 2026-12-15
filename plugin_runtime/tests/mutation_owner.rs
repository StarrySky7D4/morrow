//! Native mutation commands retain the original managed owner and use real Windows files.
#![cfg(all(windows, feature = "packages", not(target_arch = "wasm32")))]
use morrow_core::{
    dispatch::HostRuntime,
    file_effect::{CreateResult, DeleteResult, ReplaceResult},
    file_mutation::{Disposition, MutationRequest, RequestRecord, Target},
    file_path::RelativeFilePath,
    io_intent::Phase,
    plugin_package::{
        Package,
        catalog::Catalog,
        io::{self, IoCapability},
        registry::Registry,
    },
    store::{FileMutationPlanCheckpoint, Store},
};
use morrow_plugin_runtime::{
    Limits,
    file_target::{Error as TargetError, SelectionScope},
    io_jobs::{
        HostOwner, IoWorker, JobError, JobLimits, MAX_MUTATION_CHUNK, ManagedHostOwner,
        MutationHandle, MutationOutcome, MutationResponse, OwnerCommandError, OwnerCommandPoll,
        WorkerExit,
    },
    manager::Manager,
};
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeSet,
    fs,
    sync::{
        Arc, Mutex, OnceLock,
        atomic::{AtomicU64, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, Instant},
};

const ID: &str = "org.example.mutation-owner";
const SUBJECT: &str = "mutation.owner-test";
const APPROVAL: [u8; 32] = [0x93; 32];
fn serial_effects() -> std::sync::MutexGuard<'static, ()> {
    static SERIAL: OnceLock<Mutex<()>> = OnceLock::new();
    SERIAL
        .get_or_init(|| Mutex::new(()))
        .lock()
        .unwrap_or_else(|e| e.into_inner())
}
const HANDLER: &str = "file.owner-unused";

#[path = "support/mutation_guest_approval.rs"]
mod mutation_guest_approval;
#[path = "support/mutation_guest_budget.rs"]
mod mutation_guest_budget;
#[cfg(feature = "fault-injection")]
#[path = "support/mutation_guest_crash.rs"]
mod mutation_guest_crash;
#[path = "support/mutation_guest_delivery.rs"]
mod mutation_guest_delivery;
#[path = "support/mutation_guest_frame.rs"]
mod mutation_guest_frame;
#[cfg(feature = "fault-injection")]
#[path = "support/mutation_replace_crash.rs"]
mod mutation_replace_crash;
#[path = "support/mutation_sdk_wasm.rs"]
mod mutation_sdk_wasm;

fn caps() -> BTreeSet<IoCapability> {
    BTreeSet::from([
        IoCapability::FileCreate,
        IoCapability::FileDelete,
        IoCapability::FileReplace,
    ])
}
fn guest() -> Vec<u8> {
    wat::parse_str(
        r#"(module
        (import "morrow_task_v1" "read_input" (func $read (param i32 i32) (result i32)))
        (import "morrow_task_v1" "complete" (func $done (param i32 i32) (result i32)))
        (import "morrow_io_v1" "call" (func $io (param i32 i32 i32 i32) (result i32)))
        (memory (export "memory") 4)
        (func (export "morrow_run") (result i32)
          (local $n i32)
          i32.const 0 i32.const 131072 call $read local.set $n
          i32.const 131072 local.get $n call $done drop
          i32.const 0))"#,
    )
    .unwrap()
}

type TestGate = (mpsc::Sender<()>, mpsc::Receiver<()>);

struct Owner {
    host: HostRuntime,
    manager: Manager,
    identity: Arc<()>,
    gate: Option<TestGate>,
    managed_gate: Arc<Mutex<Option<TestGate>>>,
}
impl HostOwner for Owner {
    fn runtime(&self) -> &HostRuntime {
        &self.host
    }
    fn runtime_mut(&mut self) -> &mut HostRuntime {
        &mut self.host
    }
    fn prepare_io(&mut self) -> Result<(), JobError> {
        if let Some((entered, release)) = self.gate.take() {
            entered.send(()).unwrap();
            release.recv().unwrap();
        }
        Ok(())
    }
}
impl ManagedHostOwner for Owner {
    fn manager(&self) -> Option<&Manager> {
        Some(&self.manager)
    }
    fn with_managed_runtime<T>(
        &mut self,
        action: impl FnOnce(&Manager, &mut HostRuntime) -> T,
    ) -> Option<T> {
        let gate = self
            .managed_gate
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .take();
        if let Some((entered, release)) = gate {
            entered.send(()).unwrap();
            release.recv().unwrap();
        }
        Some(action(&self.manager, &mut self.host))
    }
}
struct Fixture {
    dir: tempfile::TempDir,
    owner: Owner,
    clock: Arc<AtomicU64>,
    package_digest: [u8; 32],
    mutation: bool,
}
impl Fixture {
    fn new() -> Self {
        Self::with_wasm(guest(), false)
    }
    fn with_wasm(wasm: Vec<u8>, mutation: bool) -> Self {
        let dir = tempfile::tempdir().unwrap();
        let mut manifest = Package::manifest_for_task(ID, "1.0.0", &wasm, vec![]);
        let mut declaration = io::declaration(caps().into_iter().collect(), vec![HANDLER.into()]);
        let budget = declaration.budget.as_mut().unwrap();
        budget.max_jobs = 4;
        budget.max_resources = 8;
        budget.max_job_bytes = 4 * 1024 * 1024;
        budget.max_bytes = if mutation {
            32 * 1024 * 1024
        } else {
            8 * 1024 * 1024
        };
        budget.max_duration_ms = 30_000;
        manifest.io_declaration = Some(declaration);
        manifest.required_features.push(io::FEATURE.into());
        if mutation {
            manifest
                .required_features
                .push(morrow_core::plugin_package::MUTATION_FEATURE.into());
            manifest.mutation_schema_sha256 = morrow_core::mutation::schema_digest().to_vec();
        }
        let package = Package::build(manifest, &wasm).unwrap();
        let catalog = Catalog::open(&dir.path().join("catalog")).unwrap();
        catalog.install(&package).unwrap();
        let registry = Registry::open(&dir.path().join("registry"), catalog).unwrap();
        let mut manager = Manager::new(registry, Limits::default());
        manager.select(&package, manager.revision()).unwrap();
        manager
            .approve_io(ID, package.digest(), caps(), manager.revision())
            .unwrap();
        manager
            .set_enabled(ID, package.digest(), true, manager.revision())
            .unwrap();
        let host =
            HostRuntime::new(Store::open(&dir.path().join("db"), Default::default()).unwrap())
                .unwrap();
        Self {
            dir,
            owner: Owner {
                host,
                manager,
                identity: Arc::new(()),
                gate: None,
                managed_gate: Arc::new(Mutex::new(None)),
            },
            clock: Arc::new(AtomicU64::new(1)),
            package_digest: package.digest(),
            mutation,
        }
    }
    fn start(mut self) -> (tempfile::TempDir, [u8; 32], IoWorker<Owner>) {
        let instance = self
            .owner
            .manager
            .connect(ID, &mut self.owner.host)
            .unwrap();
        let binding = self
            .owner
            .manager
            .bind_io(
                &self.owner.host,
                &instance,
                instance.package().package().digest(),
                self.owner.manager.revision(),
                &caps(),
                30_000,
                1,
            )
            .unwrap();
        let clock = self.clock;
        let worker = IoWorker::spawn_managed_owner(
            self.owner,
            instance,
            binding,
            move || clock.fetch_add(1, Ordering::SeqCst),
            1,
            JobLimits::new(
                8,
                4 * 1024 * 1024,
                if self.mutation {
                    32 * 1024 * 1024
                } else {
                    8 * 1024 * 1024
                },
            )
            .unwrap(),
        )
        .unwrap();
        (self.dir, self.package_digest, worker)
    }
}
fn ready(handle: &MutationHandle) {
    let until = Instant::now() + Duration::from_secs(10);
    while handle.poll() == OwnerCommandPoll::Pending {
        assert!(Instant::now() < until, "mutation command did not complete");
        thread::sleep(Duration::from_millis(1));
    }
}
fn read(handle: &mut MutationHandle) -> Result<MutationResponse, TargetError> {
    ready(handle);
    handle.read().unwrap().unwrap()
}
fn reclaim(worker: &mut IoWorker<Owner>) -> WorkerExit<Owner> {
    worker.stop();
    let until = Instant::now() + Duration::from_secs(10);
    loop {
        if let Some(exit) = worker.try_reclaim().unwrap() {
            return exit;
        }
        assert!(Instant::now() < until, "mutation worker did not stop");
        thread::sleep(Duration::from_millis(1));
    }
}
fn restart(owner: Owner, clock: Arc<AtomicU64>) -> IoWorker<Owner> {
    restart_with_limits(
        owner,
        clock,
        JobLimits::new(8, 4 * 1024 * 1024, 8 * 1024 * 1024).unwrap(),
    )
}
fn restart_with_limits(
    mut owner: Owner,
    clock: Arc<AtomicU64>,
    limits: JobLimits,
) -> IoWorker<Owner> {
    let now = clock.load(Ordering::SeqCst);
    let instance = owner.manager.connect(ID, &mut owner.host).unwrap();
    let binding = owner
        .manager
        .bind_io(
            &owner.host,
            &instance,
            instance.package().package().digest(),
            owner.manager.revision(),
            &caps(),
            now + 30_000,
            now,
        )
        .unwrap();
    IoWorker::spawn_managed_owner(
        owner,
        instance,
        binding,
        move || clock.fetch_add(1, Ordering::SeqCst),
        1,
        limits,
    )
    .unwrap()
}
fn scope(disposition: Disposition) -> SelectionScope {
    SelectionScope {
        subject: SUBJECT.into(),
        approval_sha256: APPROVAL,
        disposition,
    }
}
fn selected(handle: &mut MutationHandle) -> ([u8; 32], Option<[u8; 32]>) {
    let MutationResponse::Selected {
        reference,
        expected_identity,
    } = read(handle).unwrap()
    else {
        panic!("expected selected target");
    };
    (reference, expected_identity)
}
fn request(
    package_sha256: [u8; 32],
    operation: &str,
    disposition: Disposition,
    reference: [u8; 32],
    relative_path: Option<RelativeFilePath>,
    expected_identity: Option<[u8; 32]>,
    bytes: &[u8],
) -> RequestRecord {
    let (length, digest) = match disposition {
        Disposition::Delete | Disposition::Rename => (0, None),
        _ => (bytes.len() as u64, Some(Sha256::digest(bytes).into())),
    };
    RequestRecord::new(MutationRequest {
        operation_id: operation.into(),
        subject: SUBJECT.into(),
        package_sha256,
        approval_sha256: APPROVAL,
        target: Target {
            reference,
            relative_path,
        },
        disposition,
        expected_identity,
        content_length: length,
        content_sha256: digest,
    })
    .unwrap()
}

fn planned(handle: &mut MutationHandle) -> RequestRecord {
    let MutationResponse::Planned(plan) = read(handle).unwrap() else {
        panic!("expected canonical draft plan");
    };
    plan
}

fn plans(handle: &mut MutationHandle) -> (Vec<RequestRecord>, u32, bool) {
    let (plans, scanned, done, _) = plans_with_checkpoint(handle);
    (plans, scanned, done)
}
fn plans_with_checkpoint(
    handle: &mut MutationHandle,
) -> (
    Vec<RequestRecord>,
    u32,
    bool,
    Option<FileMutationPlanCheckpoint>,
) {
    let MutationResponse::Plans {
        plans,
        scanned,
        done,
        checkpoint,
    } = read(handle).unwrap()
    else {
        panic!("expected discovery page");
    };
    (plans, scanned, done, checkpoint)
}

// Keep the original test names for exact filters and qualification receipts.
include!("mutation_owner/discovery.rs");
include!("mutation_owner/drafts.rs");
include!("mutation_owner/execution.rs");
include!("mutation_owner/owner_and_budget.rs");
include!("mutation_owner/uploads.rs");
include!("mutation_owner/cancellation.rs");
