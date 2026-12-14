//! Exclusive original owner; no replacement Store, Core or protected Session.
use super::commands::{AgentCommand, AgentCommandHandle, AgentError, AgentReply, Command};
use crate::product_gate::{ProductGate, StopRegistration};
use morrow_agent_process_control_v1::{ReadQuery, host::Host as ProcessHost};
use morrow_agent_session_exec_v1_r2::authority::{Admission, SessionExecHost};
use morrow_agent_session_process_v1_host::catalog::CatalogManagedPackage;
use morrow_codex_session_exec_windows_v1::{
    BorrowedNativeResources, BorrowedStopHandle, BorrowedWindowsExecutionPort,
};
use morrow_core::{
    dispatch::{Connection, HostBinding},
    lifecycle::{InstancePhase, Revocation},
};
use morrow_plugin_runtime::{
    io_jobs::{HostOwner, JobError, ManagedHostOwner},
    manager::Manager,
};
use std::{
    collections::BTreeMap,
    panic::{AssertUnwindSafe, catch_unwind},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread::JoinHandle,
    time::Duration,
};

mod scheduler;
use scheduler::SchedulerLease;
pub use scheduler::{
    AgentSchedulerPhase, AgentSchedulerStatus, MAX_AGENT_SCHEDULERS, agent_scheduler_status,
    reap_agent_scheduler_debts,
};

pub const MAX_AGENT_FRAME_BYTES: usize = 128 * 1024;
#[derive(Clone, Copy)]
pub struct AgentLimits {
    pub max_commands: u32,
    pub max_total_bytes: u64,
    pub max_imports: u32,
}
impl Default for AgentLimits {
    fn default() -> Self {
        Self {
            max_commands: 16,
            max_total_bytes: 4 * 1024 * 1024,
            max_imports: 1024,
        }
    }
}
impl AgentLimits {
    pub(super) fn validate(self) -> Result<Self, AgentError> {
        if !(1..=16).contains(&self.max_commands)
            || !(1..=16 * 1024).contains(&self.max_imports)
            || self.max_total_bytes < MAX_AGENT_FRAME_BYTES as u64
            || self.max_total_bytes > 4 * 1024 * 1024
        {
            return Err(AgentError::Limit);
        }
        Ok(self)
    }
}
/// Live objects supplied by the original trusted owner. No persisted record or
/// guest bytes can reconstruct this context or grant executor authority.
pub struct AgentContext {
    pub host: Arc<SessionExecHost>,
    pub processes: ProcessHost,
    pub resources: Arc<BorrowedNativeResources>,
    port: Option<BorrowedWindowsExecutionPort>,
    pub executor_connection: Arc<Connection>,
    pub executor_admission: Admission,
    scheduler: Option<Arc<SchedulerLease>>,
    pub(super) sealed_proposal: Option<super::sealed_proposal::SealedProposalLease>,
    pub(super) lifecycle: Option<super::context_lifecycle::Ticket>,
    pub(super) native_session: Option<morrow_agent_session_process_v1_host::native_session::NativeSessionLease>,
    // Independently approved session-only bridge, retained with the original context.
    native_session_package: Option<CatalogManagedPackage>,
    // Actual OS-worker entry, including port=None contexts with no scheduler.
    worker_started: bool,
}
pub struct AgentContextFailure {
    pub context: AgentContext,
    pub error: AgentError,
}
impl AgentContext {
    pub fn new(
        host: Arc<SessionExecHost>,
        processes: ProcessHost,
        resources: Arc<BorrowedNativeResources>,
        port: Option<BorrowedWindowsExecutionPort>,
        executor_connection: Arc<Connection>,
        executor_admission: Admission,
    ) -> Result<Self, Box<AgentContextFailure>> {
        let mut context = Self {
            host,
            processes,
            resources,
            port,
            executor_connection,
            executor_admission,
            scheduler: None,
            sealed_proposal: None,
            lifecycle: None,
            native_session: None,
            native_session_package: None,
            worker_started: false,
        };
        if let Some(port) = &context.port {
            match SchedulerLease::new(port.scheduler(), context.resources.clone()) {
                Ok(scheduler) => context.scheduler = Some(scheduler),
                Err(error) => return Err(Box::new(AgentContextFailure { context, error })),
            }
        }
        Ok(context)
    }
    /// Attach one real independently approved session-only package before ownership transfer.
    /// Rejection leaves the caller's Option unchanged, including its cleanup obligation.
    pub fn attach_native_session_package(
        &mut self, manager: &Manager, runtime: &morrow_core::dispatch::HostRuntime,
        package: &mut Option<CatalogManagedPackage>, now: u64,
    ) -> Result<(), AgentError> {
        if self.lifecycle.is_some() || self.worker_started || self.native_session.is_some()
            || self.native_session_package.is_some()
            || self.scheduler.as_ref().is_some_and(|s| s.started())
            || self.resources.owner_binding() != runtime.binding() {
            return Err(AgentError::Invalid);
        }
        let candidate = package.as_ref().ok_or(AgentError::Invalid)?;
        candidate.validate_native_session_package(manager, runtime, &self.host, now)
            .map_err(AgentError::Session)?;
        if candidate.shared_connection().binding() == self.executor_connection.binding() {
            return Err(AgentError::Invalid);
        }
        self.native_session_package = package.take();
        Ok(())
    }
    /// Cancel an untracked, never-started secondary attachment. This returns
    /// the same approved package without revoking or renewing any authority.
    /// Caller must close_session on its original owner before discarding it.
    /// Tracked or dirty contexts must use original lifecycle cleanup instead.
    pub fn detach_native_session_package(
        &mut self,
    ) -> Result<Option<CatalogManagedPackage>, AgentError> {
        if self.lifecycle.is_some() || self.worker_started || self.native_session.is_some()
            || self.scheduler.as_ref().is_some_and(|s| s.started())
            || !self.resources.is_clean().map_err(|_| AgentError::Unknown)? {
            return Err(AgentError::Invalid);
        }
        Ok(self.native_session_package.take())
    }
    pub fn port(&self) -> Option<&BorrowedWindowsExecutionPort> {
        self.port.as_ref()
    }
    pub(super) fn validate_sealed_proposer<O: ManagedHostOwner>(
        &self,
        owner: &O,
        operation_id: &str,
        proposal_sha256: [u8; 32],
        checkpoint: &dyn Fn() -> u64,
    ) -> Result<(), AgentError> {
        if let Some(lease) = &self.sealed_proposal {
            lease
                .validate_live(
                    owner,
                    &self.host,
                    operation_id,
                    proposal_sha256,
                    checkpoint(),
                )
                .map_err(|_| AgentError::Unknown)?;
        }
        Ok(())
    }
    pub(super) fn close_sealed(
        &mut self,
        runtime: &mut morrow_core::dispatch::HostRuntime,
    ) -> Result<(), AgentError> {
        if let Some(lease) = &self.native_session {
            lease.close().map_err(AgentError::Session)?;
            self.native_session = None;
        }
        if let Some(package) = &self.native_session_package {
            package.request_stop();
            package.close_session(runtime, &self.host).map_err(AgentError::Session)?;
            self.native_session_package = None;
        }
        if let Some(lease) = &self.sealed_proposal {
            lease.request_stop();
            lease
                .close(runtime, &self.host)
                .map_err(|_| AgentError::Disconnect)?;
            self.sealed_proposal = None;
        }
        Ok(())
    }
    /// Discard a context with no AgentWorker and clean original native facts on
    /// a synchronous caller. Scheduler aliases remain charged in the bounded
    /// debt pool; otherwise returns the same inputs for recovery.
    pub fn try_dispose(self) -> Result<(), Box<Self>> {
        // A tracked context needs original-runtime cleanup, not just native cleanliness.
        if self.lifecycle.is_some() {
            return Err(Box::new(self));
        }
        if tokio::runtime::Handle::try_current().is_ok()
            || self.worker_started
            || self.sealed_proposal.is_some()
            || self.native_session.is_some()
            || self.native_session_package.is_some()
            || !self.resources.is_clean().unwrap_or(false)
            || self
                .scheduler
                .as_ref()
                .is_some_and(|s| s.started())
        {
            return Err(Box::new(self));
        }
        drop(self);
        Ok(())
    }
    pub(super) fn original_authority(&mut self) {
        if let Some(ticket) = &self.lifecycle {
            let original = ticket.original();
            self.host = original.host;
            self.executor_connection = original.connection;
            self.executor_admission = original.admission;
            self.resources = original.resources;
        }
    }
    pub(super) fn attach_lifecycle(&mut self) -> crate::Result<()> {
        if let Some(ticket) = &self.lifecycle {
            ticket.attach(self)?;
        }
        self.original_authority();
        Ok(())
    }
    pub(super) fn native_session_obligations(&self) -> bool {
        self.native_session.is_some() || self.native_session_package.is_some()
    }
    pub(super) fn settle_lifecycle(
        &mut self,
        runtime: &morrow_core::dispatch::HostRuntime,
    ) -> crate::Result<()> {
        if self.port.is_some()
            || self
                .scheduler
                .as_ref()
                .is_some_and(|s| !s.confirmed())
        {
            return Err("context scheduler has not shut down".into());
        }
        if let Some(ticket) = &self.lifecycle {
            ticket.settle(runtime, self)?;
        }
        self.lifecycle = None;
        Ok(())
    }
    pub(super) fn dispose_on_original(
        mut self,
        runtime: &morrow_core::dispatch::HostRuntime,
    ) -> Result<(), Box<Self>> {
        if tokio::runtime::Handle::try_current().is_ok()
            || self.sealed_proposal.is_some()
            || self.native_session.is_some()
            || self.native_session_package.is_some()
            || !self.resources.is_clean().unwrap_or(false)
            || self
                .scheduler
                .as_ref()
                .is_some_and(|s| s.started())
        {
            return Err(Box::new(self));
        }
        self.release_backend();
        if self
            .scheduler
            .as_ref()
            .is_some_and(|s| s.try_shutdown() != AgentSchedulerPhase::Shutdown)
            || self.settle_lifecycle(runtime).is_err()
        {
            return Err(Box::new(self));
        }
        Ok(())
    }
    fn release_backend(&mut self) {
        self.port = None;
    }
}
impl Drop for AgentContext {
    fn drop(&mut self) {
        if let Some(ticket) = self.lifecycle.take() {
            let original = ticket.original();
            let parked = Self {
                host: original.host,
                executor_connection: original.connection,
                executor_admission: original.admission,
                resources: original.resources,
                processes: std::mem::take(&mut self.processes),
                port: self.port.take(),
                scheduler: self.scheduler.take(),
                sealed_proposal: self.sealed_proposal.take(),
                native_session: self.native_session.take(),
                native_session_package: self.native_session_package.take(),
                worker_started: self.worker_started,
                lifecycle: None,
            };
            ticket.park(parked);
            return;
        }
        if let Some(scheduler) = &self.scheduler
            && Arc::strong_count(scheduler) == 1
            && !scheduler.started()
            && tokio::runtime::Handle::try_current().is_err()
            && self.resources.is_clean().unwrap_or(false)
        {
            // No AgentWorker was launched, but the trusted port may have been
            // used already. Release it before checking exclusive scheduler ownership.
            self.port = None;
            scheduler.release_unused();
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AgentPhase {
    Running,
    Stopping,
    Cleanup,
    Joined,
}
#[derive(Clone, Copy, Debug)]
pub struct AgentProgress {
    pub phase: AgentPhase,
    pub accepted_commands: u32,
    pub reserved_bytes: u64,
    pub imported_frames: u32,
    pub cleanup_error: Option<AgentError>,
    pub scheduler: AgentSchedulerPhase,
}
pub(super) struct Control {
    stopped: AtomicBool,
    gate: ProductGate,
    package_stop: Arc<dyn Fn() + Send + Sync>,
    executor_revoke: Revocation,
    package_revoke: Revocation,
    sealed_revoke: Option<Revocation>,
    sealed_stop: Option<Arc<dyn Fn() + Send + Sync>>,
    session_revoke: Option<Revocation>,
    session_stop: Option<Arc<dyn Fn() + Send + Sync>>,
    native: Arc<BorrowedNativeResources>,
    native_stop: Option<BorrowedStopHandle>,
    limits: AgentLimits,
    progress: Mutex<AgentProgress>,
    clock: Arc<dyn Fn() -> u64 + Send + Sync>,
    expires: u64,
    reconcile_requested: AtomicBool,
    reconcile_failed: AtomicBool,
}
impl Control {
    pub(super) fn stop(&self) {
        self.stopped.store(true, Ordering::Release);
        (self.package_stop)();
        if let Some(stop) = &self.sealed_stop {
            stop();
        }
        if let Some(stop) = &self.session_stop { stop(); }
        self.executor_revoke.revoke();
        if let Some(stop) = &self.native_stop {
            stop.request_stop();
        }
        self.native.request_stop();
        self.progress
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .phase = AgentPhase::Stopping;
    }
    pub(super) fn live(&self) -> bool {
        let now = (self.clock)();
        self.live_at(now)
    }
    fn live_at(&self, now: u64) -> bool {
        !self.stopped.load(Ordering::Acquire)
            && !self.executor_revoke.is_revoked()
            && !self.package_revoke.is_revoked()
            && !self
                .sealed_revoke
                .as_ref()
                .is_some_and(Revocation::is_revoked)
            && !self.session_revoke.as_ref().is_some_and(Revocation::is_revoked)
            && !self.gate.closed()
            && now < self.expires
    }
    fn checkpoint(&self) -> Result<(), AgentError> {
        if self.live() {
            Ok(())
        } else {
            self.stop();
            Err(AgentError::Unknown)
        }
    }
    fn permit_import(&self) -> Result<(), AgentError> {
        self.checkpoint()?;
        let mut p = self.progress.lock().unwrap_or_else(|e| e.into_inner());
        if p.imported_frames >= self.limits.max_imports {
            return Err(AgentError::Limit);
        }
        p.imported_frames += 1;
        Ok(())
    }
}
// This wrapper only moves the complete original value. Its hooks borrow that
// same owner and are a budget/maintenance boundary, never IO carrier approval.
struct BudgetOwner<O> {
    original: O,
    control: Arc<Control>,
}
impl<O: ManagedHostOwner> HostOwner for BudgetOwner<O> {
    fn runtime(&self) -> &morrow_core::dispatch::HostRuntime {
        self.original.runtime()
    }
    fn runtime_mut(&mut self) -> &mut morrow_core::dispatch::HostRuntime {
        self.original.runtime_mut()
    }
    fn prepare_io(&mut self) -> Result<(), JobError> {
        if self.control.permit_import().is_err() {
            self.control.stop();
            return Err(JobError::Limit);
        }
        if let Err(error) = self.original.prepare_io() {
            self.control.stop();
            return Err(error);
        }
        self.control.checkpoint().map_err(|_| JobError::Unavailable)
    }
    fn finish_io(&mut self) -> Result<(), JobError> {
        self.original.finish_io()
    }
}
impl<O: ManagedHostOwner> ManagedHostOwner for BudgetOwner<O> {
    fn manager(&self) -> Option<&Manager> {
        self.original.manager()
    }
    fn with_managed_runtime<T>(
        &mut self,
        action: impl FnOnce(&Manager, &mut morrow_core::dispatch::HostRuntime) -> T,
    ) -> Option<T> {
        self.original.with_managed_runtime(action)
    }
}
/// Retained exact bridge/context when original disconnection or maintenance
/// could not be confirmed. Repair first confirms actual native completion.
pub struct AgentCleanup {
    pub package: CatalogManagedPackage,
    pub context: AgentContext,
    package_closed: bool,
    executor_closed: bool,
    executor_grant_revoked: bool,
}
impl AgentCleanup {
    fn new(package: CatalogManagedPackage, context: AgentContext) -> Self {
        Self {
            package,
            context,
            package_closed: false,
            executor_closed: false,
            executor_grant_revoked: false,
        }
    }
    fn disconnect<O: ManagedHostOwner>(&mut self, owner: &mut O) -> Result<(), AgentError> {
        self.context.original_authority();
        if self.context.resources.owner_binding() != owner.runtime().binding() {
            return Err(AgentError::Disconnect);
        }
        self.package.request_stop();
        let mut failed = false;
        if self.context.close_sealed(owner.runtime_mut()).is_err() {
            failed = true;
        }
        if !self.package_closed {
            if self
                .package
                .close(
                    owner.runtime_mut(),
                    &self.context.host,
                    &mut self.context.processes,
                )
                .is_ok()
            {
                self.package_closed = true;
            } else {
                failed = true;
            }
        }
        if !self.executor_grant_revoked {
            if self
                .context
                .host
                .revoke(&self.context.executor_admission)
                .is_ok()
            {
                self.executor_grant_revoked = true;
            } else {
                failed = true;
            }
        }
        if !self.executor_closed {
            if owner
                .runtime_mut()
                .disconnect(&self.context.executor_connection)
                .is_ok()
            {
                self.executor_closed = true;
            } else {
                failed = true;
            }
        }
        if failed {
            Err(AgentError::Disconnect)
        } else {
            if let Some(ticket) = &self.context.lifecycle {
                ticket
                    .authority_retired(owner.runtime())
                    .map_err(|_| AgentError::Disconnect)?;
            }
            Ok(())
        }
    }
    pub fn repair<O: ManagedHostOwner>(&mut self, owner: &mut O) -> Result<(), AgentError> {
        self.context.original_authority();
        if self.context.resources.owner_binding() != owner.runtime().binding()
            || !self
                .context
                .resources
                .is_clean()
                .map_err(|_| AgentError::Unknown)?
        {
            return Err(AgentError::Unknown);
        }
        self.disconnect(owner)?;
        owner.finish_io().map_err(|_| AgentError::Maintenance)?;
        self.context.release_backend();
        if let Some(scheduler) = &self.context.scheduler
            && scheduler.try_shutdown() != AgentSchedulerPhase::Shutdown
        {
            return Err(AgentError::Busy);
        }
        self.context
            .settle_lifecycle(owner.runtime())
            .map_err(|_| AgentError::Disconnect)?;
        Ok(())
    }
}
pub struct AgentExit<O: ManagedHostOwner> {
    pub owner: O,
    pub execution: Result<(), AgentError>,
    pub disconnect: Result<(), AgentError>,
    pub maintenance: Result<(), AgentError>,
    pub cleanup: Option<AgentCleanup>,
    retired_context: Option<AgentContext>,
    // Returned with the owner and dropped by StateSlot only after actual join.
    _stop_registration: Option<StopRegistration>,
}
pub struct AgentSpawnFailure<O: ManagedHostOwner> {
    pub owner: O,
    pub cleanup: AgentCleanup,
    pub error: AgentError,
}
pub struct AgentWorker<O: ManagedHostOwner> {
    sender: mpsc::SyncSender<Command>,
    control: Arc<Control>,
    join: Option<JoinHandle<AgentExit<O>>>,
    pending_exit: Option<AgentExit<O>>,
    scheduler: Option<Arc<SchedulerLease>>,
}
/// Cloneable queue lease; the single original worker remains the exclusive owner.
#[derive(Clone)]
pub(super) struct NativeCommandQueue {
    sender: mpsc::SyncSender<Command>,
    control: Arc<Control>,
}
impl NativeCommandQueue {
    pub(super) fn submit(&self, value: AgentCommand) -> Result<AgentCommandHandle, AgentError> {
        submit_command(&self.sender, &self.control, value)
    }
    pub(super) fn now_millis(&self) -> u64 { (self.control.clock)() }
    pub(super) fn live_at(&self, now: u64) -> bool { self.control.live_at(now) }
}
fn submit_command(sender: &mpsc::SyncSender<Command>, control: &Arc<Control>,
    value: AgentCommand) -> Result<AgentCommandHandle, AgentError> {
    control.checkpoint()?;
    let input = value.input_bytes();
    if input > MAX_AGENT_FRAME_BYTES { return Err(AgentError::Limit); }
    let reserved = (input + MAX_AGENT_FRAME_BYTES) as u64;
    let mut p = control.progress.lock().unwrap_or_else(|e| e.into_inner());
    let bytes = p.reserved_bytes.checked_add(reserved).ok_or(AgentError::Limit)?;
    if p.accepted_commands >= control.limits.max_commands
        || bytes > control.limits.max_total_bytes { return Err(AgentError::Limit); }
    let (command, handle) = AgentCommandHandle::pair(value, control.clone());
    sender.try_send(command).map_err(|e| match e {
        mpsc::TrySendError::Full(_) => AgentError::Busy,
        mpsc::TrySendError::Disconnected(_) => AgentError::Unavailable,
    })?;
    p.accepted_commands += 1;
    p.reserved_bytes = bytes;
    Ok(handle)
}
impl<O: ManagedHostOwner> AgentWorker<O> {
    #[allow(clippy::too_many_arguments)]
    pub fn spawn(
        owner: O,
        package: CatalogManagedPackage,
        context: AgentContext,
        gate: ProductGate,
        limits: AgentLimits,
        expires: u64,
        clock: Arc<dyn Fn() -> u64 + Send + Sync>,
    ) -> Result<Self, Box<AgentSpawnFailure<O>>> {
        let scheduler = context.scheduler.clone();
        let failed = |owner, package, context, error| {
            Box::new(AgentSpawnFailure {
                owner,
                cleanup: AgentCleanup::new(package, context),
                error,
            })
        };
        let setup = catch_unwind(AssertUnwindSafe(|| {
            let limits = limits.validate()?;
            let now = clock();
            if context.port.is_none() && !context.resources.is_clean().unwrap_or(false) {
                return Err(AgentError::Unknown);
            }
            if expires <= now
                || expires - now > 60_000
                || gate.closed()
                || context.resources.owner_binding() != owner.runtime().binding()
                || context.port.is_some() && context.scheduler.is_none()
                || context
                    .port
                    .as_ref()
                    .is_some_and(|port| port.owner_binding() != owner.runtime().binding())
                || package.shared_connection().binding() == context.executor_connection.binding()
                || owner
                    .runtime()
                    .connection_phase(&package.shared_connection())
                    != Ok(InstancePhase::Ready)
                || owner
                    .runtime()
                    .connection_phase(&context.executor_connection)
                    != Ok(InstancePhase::Ready)
                || context.host.generation(owner.runtime()).ok() != Some(package.generation())
            {
                return Err(AgentError::Invalid);
            }
            if let Some(session) = &context.native_session_package {
                session.validate_native_session_package(
                    owner.manager().ok_or(AgentError::Unavailable)?, owner.runtime(),
                    &context.host, now).map_err(AgentError::Session)?;
                if session.shared_connection().binding() == package.shared_connection().binding() {
                    return Err(AgentError::Invalid);
                }
            }
            let executor_revoke = owner
                .runtime()
                .revocation(&context.executor_connection)
                .map_err(|_| AgentError::Invalid)?;
            let package_revoke = owner
                .runtime()
                .revocation(&package.shared_connection())
                .map_err(|_| AgentError::Invalid)?;
            let sealed_revoke = context
                .sealed_proposal
                .as_ref()
                .map(|lease| lease.revocation(owner.runtime()))
                .transpose()
                .map_err(|_| AgentError::Invalid)?;
            let control = Arc::new(Control {
                stopped: AtomicBool::new(false),
                gate: gate.clone(),
                package_stop: package.stop_handle(),
                executor_revoke,
                package_revoke,
                sealed_revoke,
                sealed_stop: context
                    .sealed_proposal
                    .as_ref()
                    .map(|lease| lease.stop_handle()),
                session_revoke: context.native_session_package.as_ref()
                    .map(|p| p.revocation(owner.runtime())).transpose().map_err(AgentError::Session)?,
                session_stop: context.native_session_package.as_ref().map(|p| p.stop_handle()),
                native: context.resources.clone(),
                native_stop: context.port.as_ref().map(|port| port.stop_handle()),
                limits,
                clock: clock.clone(),
                expires,
                reconcile_requested: AtomicBool::new(false),
                reconcile_failed: AtomicBool::new(false),
                progress: Mutex::new(AgentProgress {
                    phase: AgentPhase::Running,
                    accepted_commands: 0,
                    reserved_bytes: 0,
                    imported_frames: 0,
                    cleanup_error: None,
                    scheduler: if scheduler.is_some() {
                        AgentSchedulerPhase::Retained
                    } else {
                        AgentSchedulerPhase::NotRequired
                    },
                }),
            });
            let stopping = control.clone();
            let registration = gate
                .register_scoped(Arc::new(move || stopping.stop()))
                .map_err(|_| AgentError::Unavailable)?;
            Ok((control, registration))
        }))
        .unwrap_or(Err(AgentError::Unavailable));
        let (control, registration) = match setup {
            Ok(value) => value,
            Err(error) => {
                package.request_stop();
                if let Some(session) = &context.native_session_package { session.request_stop(); }
                return Err(failed(owner, package, context, error));
            }
        };
        let (sender, receiver) = mpsc::sync_channel(limits.max_commands as usize);
        let staged = Arc::new(Mutex::new(Some((owner, package, context, registration))));
        let staged_worker = staged.clone();
        let worker_control = control.clone();
        let join = std::thread::Builder::new()
            .name("morrow-agent-owner".into())
            .spawn(move || {
                let (owner, mut package, mut context, registration) = staged_worker
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .take()
                    .expect("only original staged agent owner");
                let binding = owner.runtime().binding();
                context.worker_started = true;
                if let Some(ticket) = &context.lifecycle {
                    ticket.worker_started();
                }
                if let Some(scheduler) = &context.scheduler {
                    scheduler.mark_started();
                }
                let mut owner = BudgetOwner {
                    original: owner,
                    control: worker_control.clone(),
                };
                let execution = catch_unwind(AssertUnwindSafe(|| {
                    execute(
                        &mut owner,
                        &mut package,
                        &mut context,
                        &receiver,
                        &worker_control,
                        binding,
                        expires,
                        &clock,
                    )
                }))
                .unwrap_or(Err(AgentError::Unknown));
                // Stop never asserts native exit. The complete owner and scheduler
                // stay inside this thread while actual cleanup/facts remain charged.
                let _ = catch_unwind(AssertUnwindSafe(|| worker_control.stop()));
                while let Ok(command) = receiver.try_recv() {
                    let _ = command.reply.send(Err(AgentError::Cancelled));
                }
                let mut cursors = BTreeMap::new();
                let mut reconcile = !worker_control.reconcile_failed.load(Ordering::Acquire);
                loop {
                    worker_control
                        .progress
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .phase = AgentPhase::Cleanup;
                    let step = catch_unwind(AssertUnwindSafe(|| {
                        if worker_control
                            .reconcile_requested
                            .swap(false, Ordering::AcqRel)
                        {
                            reconcile = true;
                        }
                        cleanup_step(
                            &mut owner.original,
                            &package,
                            &mut context,
                            &mut cursors,
                            binding,
                            reconcile,
                        )
                    }))
                    .unwrap_or(Err(AgentError::Unknown));
                    match step {
                        Ok(true) => break,
                        Ok(false) => {}
                        Err(error) => {
                            reconcile = false;
                            worker_control
                                .progress
                                .lock()
                                .unwrap_or_else(|e| e.into_inner())
                                .cleanup_error = Some(error);
                        }
                    }
                    // No cleanup deadline fabricates exit/EOF or returns the owner.
                    std::thread::sleep(Duration::from_millis(5));
                }
                let mut cleanup = AgentCleanup::new(package, context);
                let disconnect =
                    catch_unwind(AssertUnwindSafe(|| cleanup.disconnect(&mut owner.original)))
                        .unwrap_or(Err(AgentError::Disconnect));
                let maintenance = catch_unwind(AssertUnwindSafe(|| owner.original.finish_io()))
                    .unwrap_or(Err(JobError::Unavailable))
                    .map_err(|_| AgentError::Maintenance);
                let (cleanup, retired_context) = if disconnect.is_err() || maintenance.is_err() {
                    (Some(cleanup), None)
                } else {
                    (None, Some(cleanup.context))
                };
                AgentExit {
                    owner: owner.original,
                    execution,
                    disconnect,
                    maintenance,
                    cleanup,
                    retired_context,
                    _stop_registration: Some(registration),
                }
            });
        let join = match join {
            Ok(join) => join,
            Err(_) => {
                let (owner, package, context, registration) = staged
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .take()
                    .expect("failed spawn retains original agent owner");
                let _ = catch_unwind(AssertUnwindSafe(|| control.stop()));
                drop(registration);
                return Err(failed(owner, package, context, AgentError::Unavailable));
            }
        };
        Ok(Self {
            sender,
            control,
            join: Some(join),
            pending_exit: None,
            scheduler,
        })
    }
    // Crate-internal lease only; no owner/runtime/authority is reconstructed.
    pub(super) fn native_command_queue(&self) -> NativeCommandQueue {
        NativeCommandQueue { sender: self.sender.clone(), control: self.control.clone() }
    }
    pub fn submit(&self, value: AgentCommand) -> Result<AgentCommandHandle, AgentError> {
        submit_command(&self.sender, &self.control, value)
    }
    /// Concrete factory for a bounded native Codex-style session port.
    pub fn native_session_port(&self) -> Result<super::native_session::NativeSessionPort, AgentError> {
        super::native_session::NativeSessionPort::open(NativeCommandQueue {
            sender: self.sender.clone(), control: self.control.clone(),
        })
    }
    pub fn stop(&self) {
        self.control.stop();
    }
    /// Explicitly retry only original cleanup/maintenance/facts, never a command.
    pub fn retry_cleanup(&self) {
        self.control
            .reconcile_requested
            .store(true, Ordering::Release);
    }
    pub fn progress(&self) -> AgentProgress {
        *self
            .control
            .progress
            .lock()
            .unwrap_or_else(|e| e.into_inner())
    }
    pub fn try_reclaim(&mut self) -> Result<Option<AgentExit<O>>, AgentError> {
        if self.pending_exit.is_none() {
            let join = self.join.as_ref().ok_or(AgentError::Invalid)?;
            if !join.is_finished() {
                return Ok(None);
            }
            self.pending_exit = Some(
                self.join
                    .take()
                    .ok_or(AgentError::Invalid)?
                    .join()
                    .map_err(|_| AgentError::Unavailable)?,
            );
        }
        let exit = self.pending_exit.as_mut().ok_or(AgentError::Invalid)?;
        if let Some(context) = exit
            .retired_context
            .as_ref()
            .or_else(|| exit.cleanup.as_ref().map(|c| &c.context))
            && let Some(ticket) = &context.lifecycle
        {
            ticket
                .worker_joined(exit.owner.runtime())
                .map_err(|_| AgentError::Disconnect)?;
        }
        // A real Agent OS-thread join has happened. Retain the original owner
        // here until the scheduler itself can be synchronously shut down.
        if tokio::runtime::Handle::try_current().is_ok() && self.scheduler.is_some() {
            self.control
                .progress
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .scheduler = AgentSchedulerPhase::TokioContext;
            return Ok(None);
        }
        if exit
            .retired_context
            .as_ref()
            .or_else(|| exit.cleanup.as_ref().map(|c| &c.context))
            .is_some_and(|c| !c.resources.is_clean().unwrap_or(false))
        {
            return Ok(None);
        }
        if let Some(context) = &mut exit.retired_context {
            context.release_backend();
        }
        if let Some(cleanup) = &mut exit.cleanup {
            cleanup.context.release_backend();
        }
        if let Some(scheduler) = &self.scheduler {
            let phase = scheduler.try_shutdown();
            self.control
                .progress
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .scheduler = phase;
            if phase != AgentSchedulerPhase::Shutdown {
                return Ok(None);
            }
        }
        if let Some(context) = &mut exit.retired_context {
            context
                .settle_lifecycle(exit.owner.runtime())
                .map_err(|_| AgentError::Disconnect)?;
        }
        exit.retired_context = None;
        self.control
            .progress
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .phase = AgentPhase::Joined;
        Ok(self.pending_exit.take())
    }
}
impl<O: ManagedHostOwner> Drop for AgentWorker<O> {
    fn drop(&mut self) {
        let _ = catch_unwind(AssertUnwindSafe(|| self.stop()));
    }
}
// A known port denial is an actual command result. It must reach the same
// command receiver; returning from execute would silently drop that sender.
// This error carries no native/SDK/cleanup authority. Other port failures remain
// Unknown, and the common sender/receiver liveness gates still apply.
fn complete_claimed_start<P>(
    started: Result<P, morrow_agent_session_exec_v1_r2::Error>,
    diagnostic: &super::commands::CommandDiagnostic,
    register: impl FnOnce(P) -> Result<AgentReply, AgentError>,
) -> Result<AgentReply, AgentError> {
    match started {
        Ok(provider) => register(provider).map_err(|_| AgentError::Unknown),
        Err(error) => {
            diagnostic.worker(super::commands::diagnostic_stage::PORT_REJECTED,
                super::commands::diagnostic_session_error(error));
            Err(if error == morrow_agent_session_exec_v1_r2::Error::Denied {
                AgentError::Session(error)
            } else { AgentError::Unknown })
        }
    }
}
fn deliver_command_result(
    reply: &mpsc::SyncSender<Result<AgentReply, AgentError>>,
    diagnostic: &super::commands::CommandDiagnostic,
    control: &Control,
    result: Result<AgentReply, AgentError>,
) {
    let result = if !control.live() {
        diagnostic.worker(super::commands::diagnostic_stage::CONTROL_VETO,
            super::commands::diagnostic_error(AgentError::Unknown));
        Err(AgentError::Unknown)
    } else { result };
    let uncertain = result.as_ref().is_err_and(|error| *error == AgentError::Unknown);
    let delivery_failed = reply.send(result).is_err();
    if delivery_failed {
        diagnostic.delivery(super::commands::diagnostic_stage::REPLY_SEND_FAILED,
            super::commands::diagnostic_error(AgentError::Unknown));
    }
    if delivery_failed || uncertain { control.stop(); }
}
#[allow(clippy::too_many_arguments)]
fn execute<O: ManagedHostOwner>(
    owner: &mut BudgetOwner<O>,
    package: &mut CatalogManagedPackage,
    context: &mut AgentContext,
    receiver: &mpsc::Receiver<Command>,
    control: &Arc<Control>,
    binding: HostBinding,
    expires: u64,
    clock: &Arc<dyn Fn() -> u64 + Send + Sync>,
) -> Result<(), AgentError> {
    while control.live() {
        if clock() >= expires {
            control.stop();
            break;
        }
        let command = match receiver.recv_timeout(Duration::from_millis(5)) {
            Ok(command) => command,
            Err(mpsc::RecvTimeoutError::Timeout) => continue,
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
        };
        command.diagnostic.worker(super::commands::diagnostic_stage::RECEIVED, 0);
        if command.cancel.load(Ordering::Acquire) {
            command.diagnostic.worker(super::commands::diagnostic_stage::CANCELLED, super::commands::diagnostic_error(AgentError::Cancelled));
            let _ = command.reply.send(Err(AgentError::Cancelled));
            continue;
        }
        if matches!(&command.value, AgentCommand::StartClaimed { .. }) && context.port.is_none() {
            command.diagnostic.worker(super::commands::diagnostic_stage::PORT_ABSENT, super::commands::diagnostic_error(AgentError::Unavailable));
            let _ = command.reply.send(Err(AgentError::Unavailable));
            continue;
        }
        command.started.store(true, Ordering::Release);
        command.diagnostic.flag(1 << 32);
        command.diagnostic.worker(super::commands::diagnostic_stage::COMMAND_STARTED, 0);
        if command.cancel.load(Ordering::Acquire) {
            control.stop();
        }
        command.diagnostic.worker(super::commands::diagnostic_stage::CHECKPOINT, 0);
        control.checkpoint().inspect_err(|&error| { command.diagnostic.worker(super::commands::diagnostic_stage::CHECKPOINT, super::commands::diagnostic_error(error)); })?;
        if owner.runtime().binding() != binding {
            command.diagnostic.worker(super::commands::diagnostic_stage::OWNER_MISMATCH, super::commands::diagnostic_error(AgentError::Unknown));
            return Err(AgentError::Unknown);
        }
        let checkpoint = || {
            if command.cancel.load(Ordering::Acquire) || !control.live() || clock() >= expires {
                control.stop();
            }
            clock()
        };
        let result = match command.value {
            AgentCommand::OpenNativeSession => (|| {
                owner.prepare_io().map_err(|_| AgentError::Maintenance)?;
                if context.native_session.is_none() {
                    let lease = owner.with_managed_runtime(|manager, runtime| {
                        context.native_session_package.as_ref().unwrap_or(package)
                            .open_native_session(manager, runtime, context.host.clone(), checkpoint())
                    }).ok_or(AgentError::Unavailable)?.map_err(AgentError::Session)?;
                    context.native_session = Some(lease);
                }
                Ok(AgentReply::NativeEndpoint(context.native_session.as_ref()
                    .ok_or(AgentError::Unavailable)?.control()))
            })(),
            AgentCommand::NativeSessionWriter { session_id } => (|| {
                owner.prepare_io().map_err(|_| AgentError::Maintenance)?;
                let lease = context.native_session.as_mut().ok_or(AgentError::Unavailable)?;
                owner.with_managed_runtime(|manager, runtime| {
                    context.native_session_package.as_ref().unwrap_or(package)
                        .native_session_writer(manager, runtime, lease, &context.host,
                        &session_id, checkpoint())
                }).ok_or(AgentError::Unavailable)?.map(AgentReply::NativeEndpoint)
                    .map_err(AgentError::Session)
            })(),
            AgentCommand::NativeSessionExchange { endpoint, canonical } => (|| {
                owner.prepare_io().map_err(|_| AgentError::Maintenance)?;
                let lease = context.native_session.as_ref().ok_or(AgentError::Unavailable)?;
                owner.with_managed_runtime(|manager, runtime| {
                    context.native_session_package.as_ref().unwrap_or(package)
                        .exchange_native_session(manager, runtime, lease, &context.host,
                        endpoint, &canonical, checkpoint)
                }).ok_or(AgentError::Unavailable)?.map(|bytes|
                    AgentReply::NativeSession(zeroize::Zeroizing::new(bytes)))
                    .map_err(AgentError::Session)
            })(),
            AgentCommand::RunSealedProposal { request_sha256 } => {
                let lease = context
                    .sealed_proposal
                    .as_mut()
                    .ok_or(AgentError::Unavailable)?;
                if lease.request_sha256() != request_sha256 {
                    Err(AgentError::Invalid)
                } else {
                    lease
                        .run_owned(owner, &context.host, checkpoint)
                        .map_err(|_| AgentError::Unknown)
                        .and_then(|mut run| {
                            if run
                                .completion
                                .as_ref()
                                .is_some_and(|b| b.len() > MAX_AGENT_FRAME_BYTES)
                                || !control.live()
                            {
                                erase_run(&mut run);
                                control.stop();
                                return Err(AgentError::Unknown);
                            }
                            Ok(AgentReply::Frame(run))
                        })
                }
            }
            AgentCommand::ReviewTool { operation_id } => {
                super::trusted::review(owner, context, &operation_id, &checkpoint)
            }
            AgentCommand::ApproveClaim {
                request_id,
                operation_id,
                proposal_sha256,
                intent_sha256,
                expected_record_revision,
                expected_record_sha256,
            } => super::trusted::approve_claim(
                owner,
                context,
                &request_id,
                &operation_id,
                proposal_sha256,
                intent_sha256,
                expected_record_revision,
                expected_record_sha256,
                &checkpoint,
            ),
            AgentCommand::RunFrame(input) => package
                .run_owned(
                    owner,
                    &context.host,
                    &mut context.processes,
                    &input,
                    checkpoint,
                )
                .map_err(|_| AgentError::Unknown)
                .and_then(|mut run| {
                    if run
                        .completion
                        .as_ref()
                        .is_some_and(|b| b.len() > MAX_AGENT_FRAME_BYTES)
                    {
                        erase_run(&mut run);
                        control.stop();
                        return Err(AgentError::Unknown);
                    }
                    if !control.live() {
                        erase_run(&mut run);
                        return Err(AgentError::Unknown);
                    }
                    Ok(AgentReply::Frame(run))
                }),
            AgentCommand::StartClaimed {
                reviewed,
                claim,
                capabilities,
                budget,
            } => {
                command.diagnostic.worker(super::commands::diagnostic_stage::PREPARE_IO, 0);
                owner.prepare_io().map_err(|_| { command.diagnostic.worker(super::commands::diagnostic_stage::PREPARE_IO, super::commands::diagnostic_error(AgentError::Maintenance)); AgentError::Maintenance })?;
                control.checkpoint().inspect_err(|&error| { command.diagnostic.worker(super::commands::diagnostic_stage::CHECKPOINT, super::commands::diagnostic_error(error)); })?;
                let port = context.port.as_ref().ok_or(AgentError::Unavailable)?;
                command.diagnostic.worker(super::commands::diagnostic_stage::PORT_START, 0);
                let started = port
                    .start_claimed(
                        owner.runtime_mut(),
                        context.executor_connection.clone(),
                        &context.executor_admission,
                        *reviewed,
                        claim,
                        checkpoint,
                        || control.live(),
                    );
                complete_claimed_start(started, &command.diagnostic, |provider| {
                    command.diagnostic.flag(1 << 33);
                    command.diagnostic.worker(super::commands::diagnostic_stage::PROVIDER_OBSERVED, 0);
                    let identity = provider.observed_identity().clone();
                    command.diagnostic.worker(super::commands::diagnostic_stage::REGISTER_PROCESS, 0);
                    owner
                        .with_managed_runtime(|manager, runtime| {
                            package.register_process(
                                manager,
                                runtime,
                                &context.host,
                                &mut context.processes,
                                identity,
                                context.executor_connection.clone(),
                                &context.executor_admission,
                                capabilities,
                                budget,
                                Box::new(provider),
                                checkpoint,
                            )
                        })
                    .ok_or_else(|| { command.diagnostic.worker(super::commands::diagnostic_stage::REGISTER_REJECTED, super::commands::diagnostic_error(AgentError::Unavailable)); AgentError::Unavailable })?
                    .map(AgentReply::Started)
                    .map_err(|_| { command.diagnostic.worker(super::commands::diagnostic_stage::REGISTER_REJECTED, 19); AgentError::Unknown })
                })
            }
        };
        deliver_command_result(&command.reply, &command.diagnostic, control, result);
        if !control.live() {
            break;
        }
        // Historical completion facts are drained on this same owner only.
        if let Err(error) = drain_ready(&mut owner.original, context) {
            control.reconcile_failed.store(true, Ordering::Release);
            return Err(error);
        }
    }
    Ok(())
}
fn cleanup_step<O: ManagedHostOwner>(
    owner: &mut O,
    package: &CatalogManagedPackage,
    context: &mut AgentContext,
    cursors: &mut BTreeMap<[u8; 32], u64>,
    binding: HostBinding,
    reconcile: bool,
) -> Result<bool, AgentError> {
    if owner.runtime().binding() != binding {
        return Err(AgentError::Unknown);
    }
    context.resources.request_stop();
    for handle in package
        .owned_handles(owner.runtime())
        .map_err(|_| AgentError::Unknown)?
    {
        let seq = *cursors.get(&handle.nonce).unwrap_or(&0);
        match context.processes.trusted_observe(
            handle,
            ReadQuery {
                after_seq: seq,
                max_bytes: 32768,
                max_events: 16,
                wait_ms: 0,
            },
        ) {
            Ok(page) => {
                cursors.insert(handle.nonce, page.next_seq);
                if page.closed && page.exited {
                    context
                        .processes
                        .finish(handle)
                        .map_err(|_| AgentError::Unknown)?;
                }
            }
            Err(morrow_agent_process_control_v1::Error::NotFound) => {}
            Err(_) => return Err(AgentError::Unknown),
        }
    }
    // Sealing remains on the original protected owner, independent of guest authority.
    if reconcile {
        drain_ready(owner, context)?;
    }
    context
        .resources
        .reap_cleanup()
        .map_err(|_| AgentError::Unknown)?;
    context
        .resources
        .is_clean()
        .map_err(|_| AgentError::Unknown)
}
fn erase_run(run: &mut morrow_plugin_runtime::TaskRun) {
    if let Some(bytes) = &mut run.completion {
        bytes.fill(0);
    }
    run.completion = None;
}
fn drain_ready<O: ManagedHostOwner>(
    owner: &mut O,
    context: &AgentContext,
) -> Result<(), AgentError> {
    let pending = context
        .resources
        .pending_facts()
        .map_err(|_| AgentError::Unknown)?;
    if !pending.iter().any(|p| p.facts.is_some()) {
        return Ok(());
    }
    owner.prepare_io().map_err(|_| AgentError::Maintenance)?;
    let report = context
        .resources
        .drain_completed(owner.runtime_mut(), &context.host)
        .map_err(|_| AgentError::Unknown)?;
    if !report.errors.is_empty()
        || report.retained != 0
            && context
                .resources
                .pending_facts()
                .map_err(|_| AgentError::Unknown)?
                .iter()
                .any(|p| p.facts.is_some())
    {
        return Err(AgentError::Unknown);
    }
    Ok(())
}

#[cfg(test)]
#[path = "worker_tests.rs"]
mod tests;

// Test-only genuine worker: no WorkbenchState, protected owner, package, native
// port or OS child is created. The real JoinHandle remains pending until the
// test releases it, then panics to exercise the real failed-join branch.
#[cfg(all(test, target_os = "windows"))]
impl AgentWorker<crate::WorkbenchState> {
    pub(crate) fn test_pending_join(
        runtime: &mut morrow_core::dispatch::HostRuntime,
    ) -> (Self, mpsc::Sender<()>, Arc<std::sync::atomic::AtomicUsize>) {
        let executor = runtime.connect().unwrap();
        let package = runtime.connect().unwrap();
        let executor_revoke = runtime.revocation(&executor).unwrap();
        let package_revoke = runtime.revocation(&package).unwrap();
        let stop_calls = Arc::new(std::sync::atomic::AtomicUsize::new(0));
        let calls = stop_calls.clone();
        let control = Arc::new(Control {
            stopped: AtomicBool::new(false),
            gate: ProductGate::default(),
            package_stop: Arc::new(move || { calls.fetch_add(1, Ordering::SeqCst); }),
            executor_revoke,
            package_revoke,
            sealed_revoke: None,
            sealed_stop: None,
            session_revoke: None,
            session_stop: None,
            native: BorrowedNativeResources::for_owner(runtime).unwrap(),
            native_stop: None,
            limits: AgentLimits::default(),
            progress: Mutex::new(AgentProgress {
                phase: AgentPhase::Running,
                accepted_commands: 0,
                reserved_bytes: 0,
                imported_frames: 0,
                cleanup_error: None,
                scheduler: AgentSchedulerPhase::NotRequired,
            }),
            clock: Arc::new(|| 0),
            expires: u64::MAX,
            reconcile_requested: AtomicBool::new(false),
            reconcile_failed: AtomicBool::new(false),
        });
        let (release, wait) = mpsc::channel();
        let join = std::thread::spawn(move || -> AgentExit<crate::WorkbenchState> {
            let _ = wait.recv();
            panic!("synthetic AgentWorker join failure");
        });
        let (sender, _receiver) = mpsc::sync_channel(1);
        (Self { sender, control, join: Some(join), pending_exit: None, scheduler: None },
            release, stop_calls)
    }
}
