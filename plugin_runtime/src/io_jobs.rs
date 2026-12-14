//! Bounded IO job executor: submit, poll, read and cancel on one native thread.
//! Each job carries a trusted-host contract router for its IO calls; this module
//! performs no external network/file operations itself, never retries a call, and never delivers a
//! result that outlived its authorization or deadline as a success.
use crate::{
    Cancellation, Fault, MAX_TASK_BYTES, Report,
    io_binding::{
        Error as BindingError, IoBinding, IoJobLease, ServiceRunBudget, ServiceRunSnapshot,
        ServiceRunUsage,
    },
    io_execution::{self, Broker},
    io_history::OperationHistoryGrant,
    manager::{ManagedInstance, Manager},
    package::{PreparedPackage, TaskReport},
    service_content::ServiceContentAccess,
    service_history::{self, ServiceJournal},
    service_io::{ListenerGrant, ServiceGrant},
    worker::TaskId,
};
#[cfg(windows)]
use morrow_core::mutation as mutation_wire;
use morrow_core::{
    dispatch::{Connection, HostBinding, HostRuntime},
    io::{Action, HttpOutcome, MAX_FRAME_BYTES, OperationOutcome, Request, Response},
    io_evidence::{Kind, Material},
    io_intent::{Command, Phase as IntentPhase, Record},
    plugin_package::io::IoCapability,
    service,
};
use std::{
    collections::BTreeMap,
    panic::{AssertUnwindSafe, catch_unwind},
    sync::{
        Arc, Mutex,
        atomic::{AtomicU64, Ordering},
        mpsc::{self, Receiver, RecvTimeoutError, SyncSender},
    },
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};
#[cfg(windows)]
use zeroize::Zeroize;
use zeroize::Zeroizing;

mod admission;
mod control;
mod deferred;
mod execution;
#[cfg(windows)]
mod mutation_frame;
mod owner_commands;
#[cfg(test)]
mod owner_tests;
mod report;
mod routing;
mod service_admission;
mod service_execution;
mod spawn;
mod transport_task;
mod worker_loop;

pub use admission::JobHandle;
use report::{cancelled_report, suppress};
pub use service_admission::{ServiceUpdate, ServiceUpdateHandle};

pub use owner_commands::{
    BlobCommandHandle, BlobCommandKind, BlobResponse, BlobUploadOwner, CommandOwner,
    FileCommandError, FileCommandHandle, FileResponse, FileSession, MAX_OWNER_COMMAND_INPUT,
    MAX_OWNER_COMMAND_REPLY, MAX_OWNER_COMMANDS, OwnerCommandError, OwnerCommandHandle,
    OwnerCommandPoll, ServiceRunRenewalHandle,
};
#[cfg(windows)]
pub use owner_commands::{
    DIRECTORY_COMMAND_FIXED_BYTES, DIRECTORY_FINISH_CHARGE, DIRECTORY_PAGE_CHARGE,
    DirectoryCommandError, DirectoryCommandHandle, DirectoryGuestHandle, DirectoryGuestResult,
    DirectoryResponse, DirectorySession, MAX_DIRECTORY_OBSERVATIONS, MAX_MUTATION_CHUNK,
    MutationBudgetEstimate, MutationDiscoverySession, MutationGuestExecutionPermit,
    MutationGuestJobMode, MutationGuestLease, MutationHandle, MutationOutcome, MutationResponse,
    MutationSession,
};

pub const MAX_PENDING: usize = 64;
pub const MAX_TIMEOUT: Duration = Duration::from_secs(3600);
pub const MAX_CALLS: u32 = 1024;
pub const MAX_JOB_BYTES: u64 = 16 * 1024 * 1024;
pub const MAX_TOTAL_BYTES: u64 = 64 * 1024 * 1024;
/// Exact envelope and response reservation beyond a history read's original
/// content length. This is available only to a read-only history binding.
pub const MAX_MUTATION_HISTORY_METADATA_BYTES: u64 =
    morrow_core::file_mutation::MAX_HISTORY_METADATA_BYTES;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum JobError {
    InvalidOptions,
    Busy,
    Closed,
    Unavailable,
    Consumed,
    ReadBound,
    Limit,
    Spawn,
    Disconnect,
}
/// Trusted owner of the original runtime and its storage/identity guards. The
/// returned runtime must remain the same for this owner's complete lifetime;
/// hooks must not replace it, revive grants, or re-enter worker handles.
pub trait HostOwner: Send + 'static {
    fn runtime(&self) -> &HostRuntime;
    fn runtime_mut(&mut self) -> &mut HostRuntime;
    fn prepare_io(&mut self) -> Result<(), JobError> {
        Ok(())
    }
    fn finish_io(&mut self) -> Result<(), JobError> {
        Ok(())
    }
}
/// Complete application owner retaining its original plugin manager. This
/// allows admission to borrow the manager before moving the owner as a whole.
pub trait ManagedHostOwner: HostOwner {
    fn manager(&self) -> Option<&Manager>;
    /// Opt-in split borrow of the original manager and mutable runtime. The
    /// default keeps existing owners unchanged and never invokes the action.
    fn with_managed_runtime<T>(
        &mut self,
        _action: impl FnOnce(&Manager, &mut HostRuntime) -> T,
    ) -> Option<T>
    where
        Self: Sized,
    {
        None
    }
}
impl HostOwner for HostRuntime {
    fn runtime(&self) -> &HostRuntime {
        self
    }
    fn runtime_mut(&mut self) -> &mut HostRuntime {
        self
    }
}
/// Execution and maintenance are independent: sealing failure cannot undo an
/// already committed effect. Reclamation never grants permission to replay it.
#[derive(Default)]
pub struct NativeRetirement {
    // Default is deliberately incomplete, never a manufactured success.
    complete: bool,
    #[cfg(windows)]
    directories: Vec<Arc<crate::directory_io::retirement::Ledger>>,
}
impl NativeRetirement {
    /// Original-worker native closure, independent of thread join or storage
    /// maintenance. An incomplete record never authorizes retry or reuse.
    pub fn is_complete(&self) -> bool {
        self.complete
    }
    #[cfg(windows)]
    pub fn directory_snapshots(&self) -> Vec<crate::directory_io::DirectoryRetirementSnapshot> {
        self.directories
            .iter()
            .map(|ledger| ledger.snapshot())
            .collect()
    }
}

pub struct WorkerExit<O: HostOwner> {
    pub owner: O,
    pub result: Result<(), JobError>,
    pub maintenance: Result<(), JobError>,
    /// Original unresolved records stay with this returned owner. Successful
    /// storage maintenance cannot settle ambiguous native resource ownership.
    pub native_retirement: NativeRetirement,
    /// Failed cleanup is separate from execution. The exact managed instance is
    /// retained only when its disconnection could not be confirmed.
    pub disconnect: Result<(), JobError>,
    pub instance: Option<ManagedInstance>,
}
/// Admission did not start a worker. The original owner and managed instance
/// remain available for explicit cleanup; neither is silently reconstructed.
pub struct SpawnFailure<O: HostOwner> {
    pub owner: O,
    pub instance: Option<ManagedInstance>,
    pub error: JobError,
}
impl<O: HostOwner> std::fmt::Debug for SpawnFailure<O> {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("SpawnFailure")
            .field("error", &self.error)
            .finish_non_exhaustive()
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Running,
    Draining,
    Stopping,
    Stopped,
    Failed,
}
/// Nonblocking observation. `Pending` is not failure; `Unavailable` means the
/// executor ended without delivering an authoritative result.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Poll {
    Pending,
    Ready,
    Consumed,
    Unavailable,
}

/// Why a routed call did not produce a broker response. Denial and quota are
/// local; `Unknown` means an external effect may have happened and must be
/// reconciled, never retried.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RouterFault {
    Denied,
    Limit,
    Unknown,
}
/// Trusted-host resource-authorizing router supplied per job, not a guest grant.
/// Calls arrive in guest order and are never replayed. The router must bound its
/// own allocations and blocking work; cancellation cannot interrupt a synchronous
/// external effect already in progress. This executor does not implement network IO.
pub trait Router: Send {
    fn route(&mut self, call: u32, request: &[u8]) -> Result<Vec<u8>, RouterFault>;
}
/// Trusted resource-authorizing adapter. Its actual effect must go through the
/// supplied context; returning invented success without dispatch is rejected.
pub enum RouteStart {
    Ready(Result<Vec<u8>, RouterFault>),
    /// The context owns exactly one prepared transport. The worker launches it.
    Deferred,
}
pub trait BrokerRouter: Send {
    fn begin(
        &mut self,
        context: &mut RouteContext<'_>,
        call: u32,
        request: &Request,
    ) -> RouteStart {
        RouteStart::Ready(self.route(context, call, request))
    }

    fn route(
        &mut self,
        context: &mut RouteContext<'_>,
        call: u32,
        request: &Request,
    ) -> Result<Vec<u8>, RouterFault>;
}

enum JobRouter {
    /// History queries have no executable resource adapter.
    ReadOnly,
    /// Authenticated historical HTTP metadata only; no resource adapter or claim.
    OperationHistory(OperationHistoryGrant),
    Raw(Box<dyn Router>),
    Brokered(Box<dyn BrokerRouter>),
    #[cfg(windows)]
    Mutation(Box<MutationJob>),
}
impl JobRouter {
    fn operation_history(&self) -> Option<OperationHistoryGrant> {
        match self {
            Self::OperationHistory(grant) => Some(grant.clone()),
            _ => None,
        }
    }
}

#[cfg(windows)]
type MutationDispatch = fn(
    &mut dyn std::any::Any,
    Option<&ManagedInstance>,
    &Control,
    &mut owner_commands::FileResources,
    &Cancellation,
    Instant,
    MutationGuestJobMode,
    &mutation_wire::Request,
) -> Result<mutation_wire::Response, crate::file_target::Error>;
#[cfg(windows)]
struct MutationJob {
    mode: MutationGuestJobMode,
    dispatch: MutationDispatch,
}
/// Scope of one actual guest IO import. Private fields prevent a router from
/// substituting a host, managed identity, request or job reservation.
pub struct RouteContext<'a> {
    host: &'a mut HostRuntime,
    instance: &'a ManagedInstance,
    broker: &'a Broker,
    control: &'a Arc<Control>,
    lease: &'a Arc<IoJobLease>,
    cancel: &'a Cancellation,
    request: &'a Request,
    reserved: &'a mut u64,
    used: bool,
    expected: Option<Vec<u8>>,
    uncertain: bool,
    deferred: Option<deferred::PendingDispatch>,
    http_guard: Option<crate::http_io::HttpCallGuard>,
    service_validity: Option<&'a service_history::Validity>,
    service_content: Option<&'a ServiceContentAccess>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct JobLimits {
    pub max_calls: u32,
    pub max_job_bytes: u64,
    pub max_total_bytes: u64,
}
impl Default for JobLimits {
    fn default() -> Self {
        Self {
            max_calls: 16,
            max_job_bytes: MAX_JOB_BYTES,
            max_total_bytes: MAX_TOTAL_BYTES,
        }
    }
}
impl JobLimits {
    pub fn new(max_calls: u32, max_job_bytes: u64, max_total_bytes: u64) -> Result<Self, JobError> {
        if !(1..=MAX_CALLS).contains(&max_calls)
            || !(1..=MAX_JOB_BYTES).contains(&max_job_bytes)
            || !(max_job_bytes..=MAX_TOTAL_BYTES).contains(&max_total_bytes)
        {
            return Err(JobError::InvalidOptions);
        }
        Ok(Self {
            max_calls,
            max_job_bytes,
            max_total_bytes,
        })
    }
    /// Explicit mutation-only profile. A caller cannot activate these larger
    /// values by choosing them: managed worker spawn also requires the exact
    /// package declaration and live manager-approved mutation binding.
    pub fn mutation(
        max_calls: u32,
        max_job_bytes: u64,
        max_total_bytes: u64,
    ) -> Result<Self, JobError> {
        if !(1..=MAX_CALLS).contains(&max_calls)
            || !(1..=morrow_core::plugin_package::MAX_MUTATION_JOB_BYTES).contains(&max_job_bytes)
            || !(max_job_bytes..=morrow_core::plugin_package::MAX_MUTATION_BYTES)
                .contains(&max_total_bytes)
        {
            return Err(JobError::InvalidOptions);
        }
        Ok(Self {
            max_calls,
            max_job_bytes,
            max_total_bytes,
        })
    }
    /// Per-read history limit from the original ordinary content ceiling plus
    /// the exact bounded plan/response reservation. It does not raise the
    /// cumulative ordinary ceiling or enable guest/native file effects.
    pub fn mutation_history(
        max_calls: u32,
        max_content_bytes: u64,
        max_total_bytes: u64,
    ) -> Result<Self, JobError> {
        let max_job_bytes = max_content_bytes
            .checked_add(MAX_MUTATION_HISTORY_METADATA_BYTES)
            .ok_or(JobError::InvalidOptions)?;
        if !(1..=MAX_CALLS).contains(&max_calls)
            || !(1..=MAX_JOB_BYTES).contains(&max_content_bytes)
            || !(max_job_bytes..=MAX_TOTAL_BYTES).contains(&max_total_bytes)
        {
            return Err(JobError::InvalidOptions);
        }
        Ok(Self {
            max_calls,
            max_job_bytes,
            max_total_bytes,
        })
    }
}

/// Read-only, non-transactional snapshots of the two cumulative mutation
/// byte ledgers. No capacity is reserved or authority conferred.
#[cfg(windows)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MutationBudgetUsage {
    pub worker_bytes: u64,
    pub instance_bytes: u64,
}
/// Historical request handling does not imply the guest executed on this attempt.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ServicePersistenceStatus {
    Completed,
    Replayed,
    /// No matching historical request; querying did not prepare one.
    Missing,
    /// A retained request has not crossed its dispatch boundary.
    Prepared,
    /// A retained cancellation before dispatch.
    Cancelled,
    /// A read-only query returned the validated original completion.
    Observed,
    Unknown,
    Expired,
    Conflict,
    Unavailable,
}
pub struct JobReport {
    /// Execution facts; content imports require an explicit durable service access.
    pub task: TaskReport,
    /// The last brokered IO response, decoded against its own request.
    pub response: Option<Response>,
    #[cfg(windows)]
    pub mutation_response: Option<mutation_wire::Response>,
    /// Exact validated guest completion, retained without re-encoding a reply.
    /// Present only alongside a successfully correlated mutation response.
    #[cfg(windows)]
    pub mutation_frame: Option<Vec<u8>>,
    /// HTTP result, validated against its exact submission frame.
    pub http_response: Option<HttpOutcome>,
    /// Historical status correlated to the new query, not a new side effect.
    pub operation_response: Option<OperationOutcome>,
    /// Exact bounded query reply, retained only after successful guest correlation.
    pub operation_frame: Option<Vec<u8>>,
    operation_read_only: bool,
    /// Service completion bound to its original request, independent of IO responses.
    pub service_response: Option<service::Reply>,
    pub service_persistence: Option<ServicePersistenceStatus>,
    service_validity: Option<service_history::Validity>,
    /// Admitted IO calls, in guest order.
    pub calls: u32,
    /// Cumulatively charged request + response bytes for this job.
    pub bytes: u64,
    /// Authorization, cancellation or deadline prevented result delivery.
    pub cancelled: bool,
    /// The last routed call had an unknown external outcome; reconcile.
    pub unknown: bool,
}

/// Slots remain charged through Ready until read/drop. An abandoned running
/// job keeps its slot until the synchronous router actually returns.
struct Slot {
    cancel: Cancellation,
    report: Option<JobReport>,
    abandoned: bool,
    _lease: Option<Arc<IoJobLease>>,
    http_guards: Vec<crate::http_io::HttpCallGuard>,
    service_grant: Option<ServiceGrant>,
    service_content: Option<ServiceContentAccess>,
    operation_history: Option<OperationHistoryGrant>,
}
struct State {
    phase: Phase,
    next: u64,
    jobs: BTreeMap<u64, Slot>,
    pending_service_updates: usize,
    bytes: u64,
    owner_commands: usize,
    owner_command_bytes: usize,
    owner_command_status: Vec<std::sync::Weak<Mutex<owner_commands::Status>>>,
}
struct Authority {
    cancellation: Cancellation,
    binding: IoBinding,
    clock: crate::http_io::SharedClock,
}
impl Authority {
    // Serialize sampling AND validation in the original host clock domain.
    fn with_time<T>(
        &self,
        f: impl FnOnce(u64) -> Result<T, BindingError>,
    ) -> Result<T, BindingError> {
        let mut clock = self.clock.lock().map_err(|_| BindingError::Denied)?;
        f(clock())
    }
    fn with_execution_time<T>(
        &self,
        f: impl FnOnce(u64) -> io_execution::Result<T>,
    ) -> io_execution::Result<T> {
        let mut clock = self.clock.lock().map_err(|_| io_execution::Error::Denied)?;
        f(clock())
    }
}

/// Retain the complete managed instance so its original Control stays live;
/// dropping/closing it revokes the connection, including all late handles.
enum Session {
    Raw(PreparedPackage, Connection),
    Managed(ManagedInstance),
}
impl Session {
    fn package(&self) -> &PreparedPackage {
        match self {
            Self::Raw(p, _) => p,
            Self::Managed(i) => i.package(),
        }
    }
    fn connection(&self) -> &Connection {
        match self {
            Self::Raw(_, c) => c,
            Self::Managed(i) => i.connection(),
        }
    }
    fn instance(&self) -> Option<&ManagedInstance> {
        match self {
            Self::Managed(instance) => Some(instance),
            Self::Raw(..) => None,
        }
    }
}

struct Control {
    host: HostBinding,
    authority: Option<Authority>,
    revocation: morrow_core::lifecycle::Revocation,
    id: u64,
    capacity: usize,
    limits: JobLimits,
    timeout: Duration,
    #[cfg(windows)]
    directory_request_enabled: bool,
    mutation_enabled: bool,
    mutation_history: bool,
    state: Mutex<State>,
    #[cfg(windows)]
    directories: Mutex<owner_commands::directories::Admission>,
}

struct ServiceJob {
    request: service::Request,
    grant: ServiceGrant,
    persistence: Option<ServicePersistence>,
    content: Option<ServiceContentAccess>,
}
struct ServicePersistence {
    read_only: bool,
    journal: ServiceJournal,
    key: String,
}
struct Job {
    serial: u64,
    cancel: Cancellation,
    input: Zeroizing<Vec<u8>>,
    router: JobRouter,
    lease: Option<Arc<IoJobLease>>,
    service: Option<Box<ServiceJob>>,
}
enum Message {
    Job(Job),
    ServiceUpdate(Box<ServiceUpdate>, SyncSender<morrow_core::Result<()>>),
    Wake,
}

/// One bounded executor owning its package, connection and core on a dedicated
/// thread. Ordinary IO jobs deny content exchange; durable content service jobs
/// use original object grants. Routers execute outside caller transactions.
pub struct IoWorker<O: HostOwner = HostRuntime> {
    sender: SyncSender<Message>,
    owner_sender: SyncSender<owner_commands::Command<O>>,
    control: Arc<Control>,
    join: Option<JoinHandle<WorkerExit<O>>>,
    service_authority: morrow_core::store::ServiceAuthorityControl,
}

impl<O: HostOwner> IoWorker<O> {
    /// Stop admission and shorten every outstanding deadline. A queued job
    /// whose deadline passed is never started.
    pub fn drain(&self, timeout: Duration) -> Result<(), JobError> {
        if timeout.is_zero() || timeout > MAX_TIMEOUT {
            return Err(JobError::InvalidOptions);
        }
        let deadline = Instant::now()
            .checked_add(timeout)
            .ok_or(JobError::InvalidOptions)?;
        let mut state = self.control.lock();
        if !matches!(state.phase, Phase::Running | Phase::Draining) {
            return Err(JobError::Closed);
        }
        state.phase = Phase::Draining;
        owner_commands::clear_sensitive(&mut state);
        for slot in state.jobs.values_mut() {
            slot.cancel.limit_deadline(deadline);
            self.control.refresh(slot);
        }
        drop(state);
        let _ = self.sender.try_send(Message::Wake);
        Ok(())
    }
    /// Revoke first, then cancel every job. Late results are never delivered as
    /// successes by `read`.
    /// Trusted cancellation only: no owner, result or join proof is transferred.
    pub fn stop_handle(&self) -> std::sync::Arc<dyn Fn() + Send + Sync> {
        let control = self.control.clone();
        let sender = self.sender.clone();
        std::sync::Arc::new(move || {
            control.stop();
            let _ = sender.try_send(Message::Wake);
        })
    }
    pub fn stop(&self) {
        self.control.stop();
        let _ = self.sender.try_send(Message::Wake);
    }
    pub fn phase(&self) -> Phase {
        self.control.lock().phase
    }
    pub fn pending(&self) -> usize {
        self.control.lock().jobs.len()
    }
    /// Cumulative admitted bytes; releasing a job never refunds them.
    pub fn bytes(&self) -> u64 {
        self.control.lock().bytes
    }
    /// Two read-only cumulative counters. This is not an atomic reservation;
    /// callers must ensure no concurrent jobs when comparing snapshots.
    #[cfg(windows)]
    pub fn mutation_budget_usage(&self) -> Option<MutationBudgetUsage> {
        if !self.control.mutation_enabled {
            return None;
        }
        let authority = self.control.authority.as_ref()?;
        authority.binding.mutation_budget()?;
        let worker_bytes = self.control.lock().bytes;
        Some(MutationBudgetUsage {
            worker_bytes,
            instance_bytes: authority.binding.usage().bytes,
        })
    }
    /// Returns exclusive core ownership only after the thread ended.
    pub fn try_reclaim(&mut self) -> Result<Option<WorkerExit<O>>, JobError> {
        let join = self.join.as_ref().ok_or(JobError::Consumed)?;
        if !join.is_finished() {
            return Ok(None);
        }
        self.join
            .take()
            .unwrap()
            .join()
            .map_err(|_| JobError::Unavailable)
            .map(Some)
    }
}

impl<O: HostOwner> Drop for IoWorker<O> {
    fn drop(&mut self) {
        self.stop();
    }
}

fn checked_runtime<O: HostOwner>(
    owner: &mut O,
    original: HostBinding,
) -> Result<&mut HostRuntime, JobError> {
    let runtime = owner.runtime_mut();
    if runtime.binding() != original {
        return Err(JobError::InvalidOptions);
    }
    Ok(runtime)
}
