//! Original-owner Windows file mutation commands. A queued command is never a
//! guest grant: the retained target, live binding, and Core history remain the
//! only sources of authority and truth.
use super::*;
use crate::{
    file_target::{self, SelectionScope, TargetBroker, TargetControl},
    io_binding::{self, IoBinding},
    manager::{ManagedInstance, Manager},
};
use morrow_core::{
    dispatch::HostRuntime,
    file_effect::{CreateOutcome, DeleteOutcome, RenameOutcome, ReplaceOutcome},
    file_mutation::{Disposition, RequestRecord},
    file_path::RelativeFilePath,
    io_evidence::Kind,
    io_intent::{Phase as IntentPhase, Record},
    mutation as guest_wire,
    plugin_package::io::IoCapability,
    store::{
        FileMutationPlanCheckpoint, FileMutationPlanCursor,
        MAX_FILE_MUTATION_PLAN_READ_BYTES_PER_CANDIDATE, MAX_FILE_MUTATION_PLAN_SCAN_LIMIT,
    },
};
use sha2::{Digest, Sha256};
use std::{
    collections::{BTreeMap, BTreeSet},
    path::PathBuf,
    sync::atomic::{AtomicU64, Ordering},
};

#[path = "mutation_commands/approval.rs"]
mod approval;
#[path = "mutation_commands/budget.rs"]
mod budget;
#[path = "mutation_commands/discovery.rs"]
mod discovery;
#[path = "mutation_commands/effects.rs"]
mod effects;
#[path = "mutation_commands/guest.rs"]
mod guest;
#[path = "mutation_commands/history.rs"]
mod history;
#[path = "mutation_commands/response.rs"]
mod response;
#[path = "mutation_commands/selection.rs"]
mod selection;
#[path = "mutation_commands/staging.rs"]
mod staging;
#[path = "mutation_commands/submission.rs"]
mod submission;

pub use budget::MutationBudgetEstimate;
pub(super) use guest::dispatch_guest;
pub use response::{MutationOutcome, MutationResponse};

const MAX_MUTATION_SESSIONS: usize = 128;
const MAX_SPOOL_BYTES: usize = 64 * 1024 * 1024;
const MAX_MUTATION_CONTENT: u64 = 16 * 1024 * 1024;
// 16 MiB at 60 KiB/chunk needs 274 submissions, plus preparation,
// commit, execute, history and release. This is a worker-lifetime bound.
const MAX_GUEST_SUBMISSIONS: usize = 512;
const REPLY_RESERVATION: usize = 16 * 1024;
// Eight canonical plan containers, decoded request fields, and one bounded
// opaque checkpoint fit within this fixed, charged queue reply reservation.
const DISCOVERY_REPLY_RESERVATION: usize = 192 * 1024;
const MAX_DISCOVERY_CHECKPOINT_CHARGE: usize = 1024;
/// Leaves room for the fixed command and ticket within the 64 KiB input cap.
pub const MAX_MUTATION_CHUNK: usize = 60 * 1024;
static NEXT_MUTATION: AtomicU64 = AtomicU64::new(1);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MutationSession {
    worker: u64,
    serial: u64,
}

/// Opaque original-worker handle for read-only durable plan discovery.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MutationDiscoverySession {
    worker: u64,
    serial: u64,
}

/// Receipt for one host-reviewed canonical plan on the original selected owner.
/// This value alone is not dispatch authority; the owner checks delivery and
/// the retained target again when authorizing and executing.
#[derive(Clone, Copy, PartialEq, Eq)]
pub struct MutationGuestLease {
    worker: u64,
    serial: u64,
    reference: [u8; 32],
    plan_sha256: [u8; 32],
    capability: morrow_core::plugin_package::io::IoCapability,
}
impl MutationGuestLease {
    pub(crate) fn worker(self) -> u64 {
        self.worker
    }
    pub(crate) fn capability(self) -> morrow_core::plugin_package::io::IoCapability {
        self.capability
    }
    pub fn reference(&self) -> [u8; 32] {
        self.reference
    }
    pub fn plan_sha256(&self) -> [u8; 32] {
        self.plan_sha256
    }
}
impl std::fmt::Debug for MutationGuestLease {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("MutationGuestLease(..)")
    }
}

/// One-way host permission to attempt the effect of an exact prepared plan.
/// Only the original owner can consume its matching stored delivery receipt.
#[derive(Clone, Copy, PartialEq, Eq)]
pub struct MutationGuestExecutionPermit {
    lease: MutationGuestLease,
}

/// The host starts a staging job, reviews the durable plan, then starts a
/// separate execution job carrying the delivered one-shot permit.
#[derive(Clone, Copy, Debug)]
pub enum MutationGuestJobMode {
    Stage(MutationGuestLease),
    Execute(MutationGuestExecutionPermit),
}
impl MutationGuestJobMode {
    pub fn lease(self) -> MutationGuestLease {
        match self {
            Self::Stage(lease) => lease,
            Self::Execute(permit) => permit.lease,
        }
    }

    pub(in crate::io_jobs) fn permits(self, action: &guest_wire::Action) -> bool {
        use guest_wire::Action;
        match self {
            Self::Stage(_) => !matches!(action, Action::Execute),
            Self::Execute(_) => matches!(action, Action::Execute | Action::Query | Action::Release),
        }
    }
}
impl MutationGuestExecutionPermit {
    pub fn lease(&self) -> MutationGuestLease {
        self.lease
    }
}
impl std::fmt::Debug for MutationGuestExecutionPermit {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("MutationGuestExecutionPermit(..)")
    }
}

pub struct MutationHandle {
    inner: OwnerCommandHandle,
}
impl MutationHandle {
    pub fn is_started(&self) -> bool {
        self.inner.is_started()
    }
    pub fn poll(&self) -> OwnerCommandPoll {
        self.inner.poll()
    }
    pub fn cancel(&self) {
        self.inner.cancel();
    }
    /// Outer uncertainty concerns delivery; inspect original history before
    /// inferring anything about a started persistent or native operation.
    pub fn read(
        &mut self,
    ) -> Result<Option<Result<MutationResponse, file_target::Error>>, OwnerCommandError> {
        match self.inner.read_reply()? {
            Some(Reply::Mutation(result)) => Ok(Some(*result)),
            Some(_) => Err(OwnerCommandError::Unknown),
            None => Ok(None),
        }
    }
}

pub(super) type Dispatch<O> = fn(
    &mut O,
    Option<&crate::manager::ManagedInstance>,
    &Control,
    &Ticket,
    &mut Resources,
    Request,
    Option<Zeroizing<Vec<u8>>>,
) -> Result<MutationResponse, file_target::Error>;

pub(super) enum Request {
    SelectExisting {
        id: MutationSession,
        path: PathBuf,
        destination: Option<RelativeFilePath>,
        scope: SelectionScope,
        secret: [u8; 32],
    },
    SelectCreate {
        id: MutationSession,
        root: PathBuf,
        relative: RelativeFilePath,
        scope: SelectionScope,
        secret: [u8; 32],
    },
    BuildPlan {
        id: MutationSession,
        operation_id: String,
        content_length: u64,
        content_sha256: Option<[u8; 32]>,
    },
    IssueGuest {
        id: MutationSession,
        plan: Box<RequestRecord>,
        guest_reference: [u8; 32],
    },
    AuthorizeGuestExecution {
        id: MutationSession,
        plan_sha256: [u8; 32],
    },
    Prepare {
        id: MutationSession,
        request: RequestRecord,
    },
    Reconcile {
        request: RequestRecord,
    },
    OpenDiscovery {
        id: MutationDiscoverySession,
        subject: String,
        disposition: Disposition,
        scan_limit: u16,
        checkpoint: Option<FileMutationPlanCheckpoint>,
    },
    NextDiscovery {
        id: MutationDiscoverySession,
        scan_limit: u16,
    },
    CloseDiscovery {
        id: MutationDiscoverySession,
    },
    Chunk {
        id: MutationSession,
        offset: u64,
        len: usize,
        capacity: usize,
    },
    Commit {
        id: MutationSession,
    },
    Execute {
        id: MutationSession,
    },
    Query {
        id: MutationSession,
    },
    CancelPlan {
        id: MutationSession,
    },
    Release {
        id: MutationSession,
    },
}

struct Resource {
    broker: TargetBroker,
    reference: [u8; 32],
    scope: SelectionScope,
    selection_status: Arc<Mutex<Status>>,
    request: Option<RequestRecord>,
    buffer: Zeroizing<Vec<u8>>,
    durable: bool,
    commit_attempted: bool,
    plan_cancelled: bool,
    guest: Option<GuestApproval>,
}
struct GuestApproval {
    plan: RequestRecord,
    lease: MutationGuestLease,
    issue_status: Arc<Mutex<Status>>,
    permit_status: Option<Arc<Mutex<Status>>>,
    permit_consumed: bool,
}
struct DiscoveryResource {
    id: MutationDiscoverySession,
    cursor: FileMutationPlanCursor,
    subject: String,
    disposition: Disposition,
    package_sha256: [u8; 32],
    page_status: Arc<Mutex<Status>>,
}
#[derive(Default)]
pub(super) struct Resources {
    selections: BTreeMap<u64, Resource>,
    discovery: Option<DiscoveryResource>,
    // Bounded worker-lifetime tombstones. Releasing a selection never makes
    // its guest reference reusable; a fresh worker is needed after 128 issues.
    issued_references: BTreeSet<[u8; 32]>,
    // Submission fingerprints and bounded replies survive Release for exact
    // receipt retrieval. A different call ID may request the same result.
    submissions: BTreeMap<[u8; 32], ([u8; 32], std::time::Instant, Option<guest_wire::Response>)>,
}
impl Resources {
    pub(super) fn reap_cancelled(&mut self) {
        self.selections.retain(|_, resource| {
            let status = resource
                .selection_status
                .lock()
                .unwrap_or_else(|e| e.into_inner());
            !status.cancelled || status.delivered
        });
        if self.discovery.as_ref().is_some_and(|resource| {
            let status = resource
                .page_status
                .lock()
                .unwrap_or_else(|e| e.into_inner());
            status.cancelled && !status.delivered
        }) {
            self.discovery = None;
        }
    }
    fn spool_capacity(&self) -> usize {
        self.selections
            .values()
            .map(|resource| resource.buffer.capacity())
            .sum()
    }
    fn current(&mut self, id: MutationSession) -> Result<&mut Resource, file_target::Error> {
        self.selections
            .get_mut(&id.serial)
            .ok_or(file_target::Error::Missing)
    }
}

struct CommandControl<'a> {
    control: &'a Control,
    source: DispatchSource<'a>,
    latched_cancel: bool,
}
#[derive(Clone, Copy)]
enum DispatchSource<'a> {
    Queued(&'a Ticket),
    Guest(&'a Cancellation),
}
impl<'a> DispatchSource<'a> {
    fn cancelled(self) -> bool {
        match self {
            Self::Queued(ticket) => ticket.lock().cancelled,
            Self::Guest(cancel) => cancel.fault().is_some(),
        }
    }
    fn queued(self) -> Result<&'a Ticket, file_target::Error> {
        match self {
            Self::Queued(ticket) => Ok(ticket),
            Self::Guest(_) => Err(file_target::Error::InvalidSelection),
        }
    }
}
impl TargetControl for CommandControl<'_> {
    fn with<T>(&mut self, action: impl FnOnce(u64, bool) -> T) -> T {
        // Match the original owner lock order. Never call Control::fault here:
        // it would take the clock a second time while state is held.
        let state = self.control.lock();
        let ticket_cancelled = self.source.cancelled();
        let authority = self.control.authority.as_ref().expect("mutation authority");
        self.latched_cancel |= state.phase != Phase::Running
            || self.control.revocation.is_revoked()
            || authority.cancellation.fault().is_some()
            || ticket_cancelled;
        let mut clock = authority.clock.lock().expect("original mutation clock");
        let result = action(clock(), self.latched_cancel);
        drop(clock);
        drop(state);
        result
    }
}

fn same_request(resource: &Resource, request: &RequestRecord) -> Result<(), file_target::Error> {
    if request.request().target.reference != resource.reference
        || request.request().subject != resource.scope.subject
        || request.request().approval_sha256 != resource.scope.approval_sha256
        || request.request().disposition != resource.scope.disposition
    {
        return Err(file_target::Error::Mismatch);
    }
    if let Some(bound) = &resource.request
        && (bound.container() != request.container() || bound.request() != request.request())
    {
        return Err(file_target::Error::Mismatch);
    }
    if let Some(guest) = &resource.guest
        && (guest.plan.container() != request.container()
            || guest.plan.request() != request.request())
    {
        return Err(file_target::Error::Mismatch);
    }
    Ok(())
}

fn plan_sha256(plan: &RequestRecord) -> [u8; 32] {
    Sha256::digest(plan.container()).into()
}

#[allow(clippy::too_many_arguments)]
fn admit_history_read(
    binding: &IoBinding,
    manager: &Manager,
    host: &HostRuntime,
    instance: &ManagedInstance,
    capability: IoCapability,
    bytes: u64,
    now: u64,
) -> io_binding::Result<io_binding::IoLease> {
    if binding.is_mutation_history() {
        binding.admit_mutation_history_read(manager, host, instance, capability, bytes, now)
    } else {
        binding.admit(manager, host, instance, capability, 0, bytes, now)
    }
}

fn dispatch<O: ManagedHostOwner>(
    owner: &mut O,
    instance: Option<&crate::manager::ManagedInstance>,
    control: &Control,
    ticket: &Ticket,
    resources: &mut Resources,
    request: Request,
    input: Option<Zeroizing<Vec<u8>>>,
) -> Result<MutationResponse, file_target::Error> {
    dispatch_with_source(
        owner,
        instance,
        control,
        DispatchSource::Queued(ticket),
        resources,
        request,
        input,
    )
}

fn dispatch_with_source<O: ManagedHostOwner>(
    owner: &mut O,
    instance: Option<&ManagedInstance>,
    control: &Control,
    source: DispatchSource<'_>,
    resources: &mut Resources,
    request: Request,
    input: Option<Zeroizing<Vec<u8>>>,
) -> Result<MutationResponse, file_target::Error> {
    if matches!(source, DispatchSource::Guest(_))
        && !matches!(
            request,
            Request::Reconcile { .. }
                | Request::Prepare { .. }
                | Request::Chunk { .. }
                | Request::Commit { .. }
                | Request::Execute { .. }
                | Request::Query { .. }
                | Request::CancelPlan { .. }
                | Request::Release { .. }
        )
    {
        return Err(file_target::Error::InvalidSelection);
    }
    resources.reap_cancelled();
    let instance = instance.ok_or(file_target::Error::InvalidSelection)?;
    let authority = control
        .authority
        .as_ref()
        .ok_or(file_target::Error::Admission(io_binding::Error::Denied))?;
    // A history binding cannot acquire a target resource or mutate persistent
    // state, even if a caller bypassed the queue's initial allow-list.
    if authority.binding.is_mutation_history() && !request.is_history_only() {
        return Err(file_target::Error::Admission(io_binding::Error::Denied));
    }
    let gate = CommandControl {
        control,
        source,
        latched_cancel: false,
    };
    owner
        .with_managed_runtime(|manager, host| {
            // An opted-in owner must still be the original runtime. Do this before
            // clock sampling, Store access, or any OS selection/effect.
            if host.binding() != control.host {
                return Err(file_target::Error::Mismatch);
            }
            MutationDispatch {
                manager,
                host,
                instance,
                binding: &authority.binding,
                resources,
                gate,
            }
            .handle(request, input)
        })
        .ok_or(file_target::Error::Admission(io_binding::Error::Denied))?
}

type DispatchResult = Result<MutationResponse, file_target::Error>;

/// One borrow of the authenticated owner for exactly one operation. A handler
/// consumes this context so the command cannot be dispatched a second time.
struct MutationDispatch<'a> {
    manager: &'a Manager,
    host: &'a mut HostRuntime,
    instance: &'a ManagedInstance,
    binding: &'a IoBinding,
    resources: &'a mut Resources,
    gate: CommandControl<'a>,
}

impl MutationDispatch<'_> {
    fn handle(self, request: Request, input: Option<Zeroizing<Vec<u8>>>) -> DispatchResult {
        match request {
            Request::OpenDiscovery {
                id,
                subject,
                disposition,
                scan_limit,
                checkpoint,
            } => self.open_discovery(id, subject, disposition, scan_limit, checkpoint),
            Request::NextDiscovery { id, scan_limit } => self.next_discovery(id, scan_limit),
            Request::CloseDiscovery { id } => self.close_discovery(id),
            Request::Reconcile { request } => self.reconcile(&request),
            Request::SelectExisting {
                id,
                path,
                destination,
                scope,
                secret,
            } => self.select_existing(id, path, destination, scope, secret),
            Request::SelectCreate {
                id,
                root,
                relative,
                scope,
                secret,
            } => self.select_create(id, root, relative, scope, secret),
            Request::IssueGuest {
                id,
                plan,
                guest_reference,
            } => self.issue_guest(id, &plan, guest_reference),
            Request::AuthorizeGuestExecution { id, plan_sha256 } => {
                self.authorize_guest_execution(id, plan_sha256)
            }
            Request::BuildPlan {
                id,
                operation_id,
                content_length,
                content_sha256,
            } => self.build_plan(id, operation_id, content_length, content_sha256),
            Request::Prepare { id, request } => self.prepare(id, request),
            Request::Chunk {
                id,
                offset,
                len,
                capacity,
            } => self.stage_chunk(id, offset, len, capacity, input),
            Request::Commit { id } => self.commit(id),
            Request::Execute { id } => self.execute(id),
            Request::CancelPlan { id } => self.cancel_plan(id),
            Request::Query { id } => self.query(id),
            Request::Release { id } => self.release(id),
        }
    }
}
