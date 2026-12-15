//! Explicit trusted-host grants for bounded local-memory channels.
//! A declaration never selects a source or grants content, filesystem or network access.
pub mod changes;
mod dispatch;
mod invocation;
mod producer;
mod source;
use crate::{
    Fault,
    manager::{Control, ManagedInstance, Manager},
    monotonic::Instant,
};
use morrow_core::{
    channel::{Budget, Endpoint, Frame, Kind, Status},
    dispatch::{ConnectionBinding, HostBinding, HostRuntime},
    lifecycle::InstancePhase,
};
use sha2::{Digest, Sha256};
pub use source::SourceGrant;
use std::{
    collections::hash_map::RandomState,
    hash::{BuildHasher, Hasher},
    sync::{
        Arc, Condvar, Mutex, Weak,
        atomic::{AtomicBool, Ordering},
    },
    thread::{self, JoinHandle},
    time::Duration,
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error {
    Denied,
    Expired,
    Limit,
    Invalid,
    Closed,
    Unknown,
}
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "channel: {self:?}")
    }
}
impl std::error::Error for Error {}
pub type Result<T> = std::result::Result<T, Error>;

/// Host-selected source properties; this value is never accepted from the guest.
#[derive(Clone, Copy, Debug)]
pub struct Source {
    pub kind: Kind,
    pub duplex: bool,
    /// Durable cursor scope chosen by the trusted supervisor. A checkpoint is not a grant.
    pub checkpoint_scope: Option<[u8; 32]>,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Usage {
    pub channels: u32,
    pub requests: u64,
    pub messages: u64,
    pub bytes: u64,
}
/// Source completion is independent of terminal cause, cursor ACK and resource join proof.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ProducerOutcome {
    Pending,
    Eof,
    Unknown,
}
/// Positive absence of a created thread is distinct from a successful actual join.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CleanupProof {
    Pending,
    NoProducer,
    Joined,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum ProducerState {
    NoProducer,
    Starting,
    Running,
    JoinCompleted,
    StartFailed,
}
struct Ledger {
    approved: Option<Budget>,
    deadline: Option<Instant>,
    expires: u64,
    last_tick: u64,
    usage: Usage,
    counter: u64,
    resources: Vec<Arc<Resource>>,
}
/// One ledger per managed instance. Rebinding, ACK and cleanup never refund totals.
pub(crate) struct ChannelContext {
    ceiling: Budget,
    secret: [u8; 32],
    ledger: Mutex<Ledger>,
}
impl ChannelContext {
    pub(crate) fn new(ceiling: Budget) -> Self {
        // Standard-library per-process keyed entropy; neither pointers nor PIDs enter the wire.
        let random = RandomState::new();
        let mut secret = [0; 32];
        for (i, chunk) in secret.chunks_exact_mut(8).enumerate() {
            let mut hash = random.build_hasher();
            hash.write_usize(i);
            chunk.copy_from_slice(&hash.finish().to_le_bytes());
        }
        Self {
            ceiling,
            secret,
            ledger: Mutex::new(Ledger {
                approved: None,
                deadline: None,
                expires: 0,
                last_tick: 0,
                usage: Usage::default(),
                counter: 0,
                resources: Vec::new(),
            }),
        }
    }
    pub(crate) fn revoke(&self) {
        let resources = self
            .ledger
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .resources
            .clone();
        for resource in resources {
            resource.close(Status::Revoked);
        }
    }
    pub(crate) fn reap(&self) -> usize {
        let resources = self
            .ledger
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .resources
            .clone();
        for resource in &resources {
            let _ = resource.gate();
            let _ = resource.reap();
        }
        let reclaimed: Vec<_> = resources
            .into_iter()
            .filter(|resource| {
                let queue = resource.queues.lock().unwrap_or_else(|e| e.into_inner());
                queue.cause.is_some() && queue.reclaimed
            })
            .collect();
        let mut ledger = self.ledger.lock().unwrap_or_else(|e| e.into_inner());
        ledger
            .resources
            .retain(|resource| !reclaimed.iter().any(|done| Arc::ptr_eq(done, resource)));
        ledger.resources.len()
    }
    fn reserve(&self, messages: u64, bytes: u64, request: bool) -> Result<()> {
        let mut state = self.ledger.lock().map_err(|_| Error::Unknown)?;
        let budget = state.approved.ok_or(Error::Denied)?;
        if state
            .deadline
            .is_none_or(|deadline| Instant::now() >= deadline)
        {
            return Err(Error::Expired);
        }
        let next = Usage {
            channels: state.usage.channels,
            requests: state
                .usage
                .requests
                .checked_add(u64::from(request))
                .ok_or(Error::Limit)?,
            messages: state
                .usage
                .messages
                .checked_add(messages)
                .ok_or(Error::Limit)?,
            bytes: state.usage.bytes.checked_add(bytes).ok_or(Error::Limit)?,
        };
        if next.requests > budget.max_requests
            || next.messages > budget.max_messages
            || next.bytes > budget.max_bytes
        {
            return Err(Error::Limit);
        }
        state.usage = next;
        Ok(())
    }
}
impl Drop for ChannelContext {
    fn drop(&mut self) {
        let ledger = self.ledger.get_mut().unwrap_or_else(|e| e.into_inner());
        for resource in &ledger.resources {
            resource.close(Status::Revoked);
            let _ = resource.reap();
        }
        // Unfinished handles have no positive reclamation proof. The trusted host
        // retains ChannelCleanup when it needs a later actual join after owner exit.
    }
}
struct Queues {
    frame: Option<Frame>,
    delivered: bool,
    sent: Option<(u64, Vec<u8>)>,
    next_sequence: u64,
    last_acked: u64,
    accepted_sequence: u64,
    observed_sequence: u64,
    cause: Option<Status>,
    eof: bool,
    producer_state: ProducerState,
    reclaimed: bool,
    producer_outcome: ProducerOutcome,
    cleanup_proof: CleanupProof,
}
#[derive(Clone)]
enum SourceGuard {
    Network(Arc<source::GrantState>),
    Changes(Arc<changes::GrantState>),
}
impl SourceGuard {
    fn check_authority(&self) -> Result<()> {
        match self {
            Self::Network(state) => state.check_authority(),
            Self::Changes(state) => state.check_authority(),
        }
    }
    fn check_frame(&self, sequence: u64, bytes: &[u8], cursor: &[u8]) -> Result<()> {
        match self {
            Self::Network(_) => Ok(()),
            Self::Changes(state) => state.check_frame(sequence, bytes, cursor),
        }
    }
}
struct Resource {
    context: Weak<ChannelContext>,
    control: Weak<Control>,
    source: Source,
    reference: [u8; 32],
    epoch: [u8; 32],
    scope: [u8; 32],
    deadline: Instant,
    max_frame_bytes: u32,
    queues: Mutex<Queues>,
    changed: Condvar,
    producer: Mutex<Option<JoinHandle<()>>>,
    source_guard: Mutex<Option<SourceGuard>>,
    requires_changes: bool,
    // Terminal business state only: this is never a resource join receipt.
    source_closed: AtomicBool,
}
impl Resource {
    // No queue/Store borrow: safe at the durable transaction's final commit boundary.
    fn live_gate(&self) -> Result<()> {
        if Instant::now() >= self.deadline {
            return Err(Error::Expired);
        }
        let source = self
            .source_guard
            .lock()
            .map_err(|_| Error::Unknown)?
            .clone();
        if self.requires_changes {
            // Dedicated source guard owns pure atomic receiver checks and its
            // original absolute deadline. Never take a clock lock under Store.
            match source {
                Some(SourceGuard::Changes(state)) => state.check_authority()?,
                _ => return Err(Error::Denied),
            }
        } else {
            if self
                .control
                .upgrade()
                .is_none_or(|control| !control.active())
            {
                return Err(Error::Denied);
            }
            if let Some(source) = source {
                source.check_authority()?;
            }
        }
        Ok(())
    }
    fn commit_gate(&self) -> morrow_core::Result<()> {
        self.live_gate()
            .map_err(|_| morrow_core::Error::Invalid("inactive channel commit"))
    }
    fn check_locked(&self, queue: &mut Queues) -> Result<()> {
        let checked = self.live_gate().and_then(|()| {
            if let Some(frame) = &queue.frame {
                let source = self
                    .source_guard
                    .lock()
                    .map_err(|_| Error::Unknown)?
                    .clone();
                if let Some(source) = source {
                    source.check_frame(frame.sequence, &frame.bytes, &frame.cursor)?;
                }
            }
            Ok(())
        });
        if let Err(error) = checked {
            if queue.cause.is_none() {
                queue.cause = Some(match error {
                    Error::Expired => Status::Expired,
                    Error::Denied => Status::Revoked,
                    Error::Closed => Status::Closed,
                    _ => Status::Unknown,
                });
            }
            self.source_closed.store(true, Ordering::Release);
            queue.frame = None;
            queue.sent = None;
            self.changed.notify_all();
            return Err(error);
        }
        Ok(())
    }
    fn close_locked(&self, queue: &mut Queues, cause: Status) {
        if cause == Status::Closed {
            // Cleanup has no authority to mask an original stop or deadline.
            // Observe that gate while owning the same queue lock that records
            // the first cause, rather than checking it before lock acquisition.
            let _ = self.check_locked(queue);
        }
        if queue.cause.is_none() {
            queue.cause = Some(cause);
        }
        self.source_closed.store(true, Ordering::Release);
        queue.frame = None;
        queue.sent = None;
        self.changed.notify_all();
    }
    fn close(&self, cause: Status) {
        let mut queue = self.queues.lock().unwrap_or_else(|e| e.into_inner());
        self.close_locked(&mut queue, cause);
    }
    fn try_close(&self, cause: Status) -> bool {
        let mut queue = match self.queues.try_lock() {
            Ok(queue) => queue,
            Err(_) => return false,
        };
        self.close_locked(&mut queue, cause);
        true
    }
    fn gate(&self) -> Result<()> {
        if let Err(error) = self.live_gate() {
            self.close(match error {
                Error::Expired => Status::Expired,
                Error::Denied => Status::Revoked,
                Error::Closed => Status::Closed,
                _ => Status::Unknown,
            });
            return Err(error);
        }
        Ok(())
    }
    fn reap(&self) -> Status {
        let mut handle = match self.producer.try_lock() {
            Ok(handle) => handle,
            Err(std::sync::TryLockError::Poisoned(error)) => error.into_inner(),
            Err(std::sync::TryLockError::WouldBlock) => return Status::ClosingUnconfirmed,
        };
        // Never wait for a producer or an ACK storage transaction on a control caller.
        let mut queue = match self.queues.try_lock() {
            Ok(queue) => queue,
            Err(std::sync::TryLockError::Poisoned(error)) => error.into_inner(),
            Err(std::sync::TryLockError::WouldBlock) => return Status::ClosingUnconfirmed,
        };
        let finished = handle.as_ref().is_some_and(JoinHandle::is_finished);
        if finished {
            let joined = handle.take().expect("finished real producer").join();
            queue.reclaimed = true;
            queue.producer_state = ProducerState::JoinCompleted;
            queue.cleanup_proof = CleanupProof::Joined;
            if joined.is_err() {
                queue.producer_outcome = ProducerOutcome::Unknown;
                // A failed real join makes the source outcome Unknown, but
                // cannot rewrite an already observed terminal first cause.
                queue.cause.get_or_insert(Status::Unknown);
                self.source_closed.store(true, Ordering::Release);
                queue.frame = None;
                queue.sent = None;
            }
        }
        if queue.cause.is_some()
            && handle.is_none()
            && matches!(
                queue.producer_state,
                ProducerState::NoProducer | ProducerState::StartFailed
            )
        {
            queue.reclaimed = true;
            queue.cleanup_proof = CleanupProof::NoProducer;
        }
        if queue.cause.is_some() && !queue.reclaimed {
            Status::ClosingUnconfirmed
        } else if let Some(cause) = queue.cause {
            cause
        } else {
            Status::Ready
        }
    }
}
/// Producer operations run on the actual trusted source thread, never inside a Wasm callback.
pub struct Producer {
    resource: Arc<Resource>,
    finished: bool,
}

#[derive(Clone, Copy, Debug)]
pub struct Snapshot {
    pub terminal_cause: Option<Status>,
    pub resource_reclaimed: bool,
    pub last_acked: u64,
    pub accepted_sequence: u64,
    pub usage: Usage,
    pub producer_outcome: ProducerOutcome,
    pub cleanup_proof: CleanupProof,
}
/// Nonserializable authority bound to one manager, host, instance and immutable package.
pub struct ChannelBroker {
    manager: Weak<()>,
    host: HostBinding,
    connection: ConnectionBinding,
    control: Weak<Control>,
    digest: [u8; 32],
    budget: Budget,
    context: Arc<ChannelContext>,
    resource: Arc<Resource>,
}
/// A host-retained cleanup owner. It cannot exchange data or advance a checkpoint.
pub struct ChannelCleanup {
    context: Arc<ChannelContext>,
    resource: Arc<Resource>,
}
impl ChannelCleanup {
    /// Cleanup-only control path. A busy original queue keeps its handle pending.
    /// The original cancellation/deadline gate is still checked synchronously.
    pub fn try_cleanup(&self) -> Status {
        if !self.resource.try_close(Status::Closed) {
            return Status::ClosingUnconfirmed;
        }
        self.resource.reap()
    }
    pub fn try_reap(&self) -> Status {
        if let Err(error) = self.resource.live_gate() {
            let cause = if Instant::now() >= self.resource.deadline
                || self.resource.requires_changes && error == Error::Expired
            {
                Status::Expired
            } else {
                Status::Revoked
            };
            if !self.resource.try_close(cause) {
                return Status::ClosingUnconfirmed;
            }
        }
        self.resource.reap()
    }
    pub fn cleanup(&self) -> Status {
        self.resource.close(Status::Closed);
        self.resource.reap()
    }
    pub fn reap(&self) -> Status {
        let _ = self.resource.gate();
        self.resource.reap()
    }
    pub fn resource_reclaimed(&self) -> bool {
        self.resource
            .queues
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .reclaimed
    }
    pub fn cleanup_proof(&self) -> CleanupProof {
        self.resource
            .queues
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .cleanup_proof
    }
    pub fn terminal_cause(&self) -> Option<Status> {
        self.resource
            .queues
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .cause
    }
    pub fn outstanding_resources(&self) -> usize {
        self.context.reap()
    }
}
impl ChannelBroker {
    /// Hold the actual original queue mutex for a deterministic native lock test.
    /// This seam changes no state, authorization, reply or producer outcome.
    #[cfg(feature = "fault-injection")]
    pub fn with_queue_lock_for_fault_test(&self, hold: impl FnOnce()) -> Result<()> {
        let _guard = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
        hold();
        Ok(())
    }
    #[allow(clippy::too_many_arguments)]
    pub(crate) fn bind(
        manager: &Manager,
        host: &HostRuntime,
        instance: &ManagedInstance,
        source: Source,
        budget: Budget,
        expires: u64,
        now: u64,
    ) -> Result<Self> {
        budget.validate().map_err(|_| Error::Limit)?;
        let control = instance.io_control();
        let context = control.channel.as_ref().ok_or(Error::Denied)?.clone();
        let ceiling = context.ceiling;
        if budget.max_channels == 0
            || budget.max_frame_bytes == 0
            || budget.max_bytes == 0
            || budget.max_messages == 0
            || budget.max_requests == 0
            || budget.max_duration_ms == 0
            || budget.max_channels > ceiling.max_channels
            || budget.max_frame_bytes > ceiling.max_frame_bytes
            || budget.max_bytes > ceiling.max_bytes
            || budget.max_messages > ceiling.max_messages
            || budget.max_requests > ceiling.max_requests
            || budget.max_duration_ms > ceiling.max_duration_ms
            || source
                .checkpoint_scope
                .is_some_and(|scope| scope == [0; 32])
            || source.checkpoint_scope.is_some() && source.kind != Kind::Events
        {
            return Err(Error::Invalid);
        }
        let duration = expires
            .checked_sub(now)
            .filter(|duration| *duration > 0)
            .ok_or(Error::Expired)?;
        if duration > budget.max_duration_ms {
            return Err(Error::Limit);
        }
        let mut ledger = context.ledger.lock().map_err(|_| Error::Unknown)?;
        if let Some(approved) = ledger.approved {
            if approved != budget || expires != ledger.expires || now < ledger.last_tick {
                return Err(Error::Denied);
            }
        } else {
            ledger.deadline = Instant::now().checked_add(Duration::from_millis(duration));
            if ledger.deadline.is_none() {
                return Err(Error::Limit);
            }
            ledger.approved = Some(budget);
            ledger.expires = expires;
        }
        let deadline = ledger.deadline.ok_or(Error::Unknown)?;
        if Instant::now() >= deadline || now >= ledger.expires {
            return Err(Error::Expired);
        }
        let channels = ledger.usage.channels.checked_add(1).ok_or(Error::Limit)?;
        if channels > budget.max_channels {
            return Err(Error::Limit);
        }
        let counter = ledger.counter.checked_add(1).ok_or(Error::Limit)?;
        let derive = |domain: &[u8]| -> [u8; 32] {
            let mut hash = Sha256::new();
            hash.update(domain);
            hash.update(context.secret);
            hash.update(instance.package().package().digest());
            hash.update(counter.to_le_bytes());
            hash.finalize().into()
        };
        let resource = Arc::new(Resource {
            context: Arc::downgrade(&context),
            control: Arc::downgrade(control),
            source,
            reference: derive(b"morrow/channel/reference/v1"),
            epoch: derive(b"morrow/channel/epoch/v1"),
            scope: derive(b"morrow/channel/scope/v1"),
            deadline,
            max_frame_bytes: budget.max_frame_bytes,
            queues: Mutex::new(Queues {
                frame: None,
                delivered: false,
                sent: None,
                next_sequence: 0,
                last_acked: 0,
                accepted_sequence: 0,
                observed_sequence: 0,
                cause: None,
                eof: false,
                producer_state: ProducerState::NoProducer,
                reclaimed: false,
                producer_outcome: ProducerOutcome::Pending,
                cleanup_proof: CleanupProof::Pending,
            }),
            changed: Condvar::new(),
            producer: Mutex::new(None),
            source_guard: Mutex::new(None),
            requires_changes: instance
                .package()
                .package()
                .manifest()
                .required_features
                .iter()
                .any(|feature| feature == morrow_core::changes_metadata::FEATURE),
            source_closed: AtomicBool::new(false),
        });
        ledger.counter = counter;
        ledger.last_tick = now;
        ledger.usage.channels = channels;
        ledger.resources.push(resource.clone());
        drop(ledger);
        instance.cancellation().limit_deadline(deadline);
        Ok(Self {
            manager: manager.identity(),
            host: host.binding(),
            connection: instance.connection().binding(),
            control: Arc::downgrade(control),
            digest: instance.package().package().digest(),
            budget,
            context,
            resource,
        })
    }
    pub fn endpoint(&self) -> Endpoint {
        Endpoint {
            reference: self.resource.reference,
            source_epoch: self.resource.epoch,
            kind: self.resource.source.kind,
            budget: self.budget,
        }
    }
    pub fn cleanup_handle(&self) -> ChannelCleanup {
        ChannelCleanup {
            context: self.context.clone(),
            resource: self.resource.clone(),
        }
    }
    pub fn directory(&self) -> morrow_core::channel::Directory {
        morrow_core::channel::Directory {
            scope_sha256: self.resource.scope,
            channels: vec![self.endpoint()],
        }
    }
    /// Install exactly one actual native producer. A callback state is never a cleanup proof.
    pub fn spawn(&self, produce: impl FnOnce(Producer) + Send + 'static) -> Result<()> {
        self.spawn_with_options(None, produce)
    }
    /// Fault qualification only: request a real native stack reservation, never a mocked error.
    #[cfg(feature = "fault-injection")]
    pub fn spawn_with_stack_size(
        &self,
        stack_bytes: usize,
        produce: impl FnOnce(Producer) + Send + 'static,
    ) -> Result<()> {
        self.spawn_with_options(Some(stack_bytes), produce)
    }
    fn spawn_with_options(
        &self,
        stack_bytes: Option<usize>,
        produce: impl FnOnce(Producer) + Send + 'static,
    ) -> Result<()> {
        self.resource.gate()?;
        let mut handle = self.resource.producer.lock().map_err(|_| Error::Unknown)?;
        let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
        if queue.producer_state != ProducerState::NoProducer || queue.cause.is_some() {
            return Err(Error::Closed);
        }
        queue.producer_state = ProducerState::Starting;
        drop(queue);
        let resource = self.resource.clone();
        let mut builder = thread::Builder::new().name("morrow-local-channel".into());
        if let Some(stack_bytes) = stack_bytes {
            builder = builder.stack_size(stack_bytes);
        }
        let spawned = builder
            .spawn(move || {
                produce(Producer {
                    resource,
                    finished: false,
                })
            })
            .map_err(|_| Error::Unknown);
        match spawned {
            Ok(join) => {
                *handle = Some(join);
                self.resource
                    .queues
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .producer_state = ProducerState::Running;
                Ok(())
            }
            Err(error) => {
                let mut queue = self
                    .resource
                    .queues
                    .lock()
                    .unwrap_or_else(|e| e.into_inner());
                queue.producer_state = ProducerState::StartFailed;
                queue.producer_outcome = ProducerOutcome::Unknown;
                drop(queue);
                self.resource.close(Status::Unknown);
                Err(error)
            }
        }
    }
    fn owner(
        &self,
        manager: &Manager,
        host: &HostRuntime,
        instance: &ManagedInstance,
    ) -> Result<()> {
        if !Weak::ptr_eq(&self.manager, &manager.identity())
            || self.manager.upgrade().is_none()
            || self.host != host.binding()
            || self.connection != instance.connection().binding()
            || !Weak::ptr_eq(&self.control, &Arc::downgrade(instance.io_control()))
            || self.digest != instance.package().package().digest()
            || instance.connection().package_digest() != Some(self.digest)
        {
            return Err(Error::Denied);
        }
        // A host identity alone cannot authorize replacing its Store. This
        // preflight is outside all queue locks and original ACK transactions.
        // Once dispatch holds &mut HostRuntime, Store cannot be swapped before
        // final commit; the typed final guard only checks the original lifetime.
        let source = self
            .resource
            .source_guard
            .lock()
            .map_err(|_| Error::Unknown)?
            .clone();
        if let Some(SourceGuard::Changes(state)) = source
            && state.validate_store(host).is_err()
        {
            self.resource.close(Status::Revoked);
            return Err(Error::Denied);
        }
        Ok(())
    }
    fn gate(
        &self,
        manager: &Manager,
        host: &HostRuntime,
        instance: &ManagedInstance,
        now: u64,
    ) -> Result<()> {
        self.owner(manager, host, instance)?;
        if manager.validate_instance(host, instance).is_err()
            || host.connection_phase(instance.connection()) != Ok(InstancePhase::Ready)
        {
            self.resource.close(Status::Revoked);
            return Err(Error::Denied);
        }
        self.resource.gate()?;
        let mut ledger = self.context.ledger.lock().map_err(|_| Error::Unknown)?;
        if now < ledger.last_tick {
            drop(ledger);
            self.resource.close(Status::Unknown);
            return Err(Error::Invalid);
        }
        if now >= ledger.expires {
            drop(ledger);
            self.resource.close(Status::Expired);
            return Err(Error::Expired);
        }
        ledger.last_tick = now;
        Ok(())
    }
    pub fn snapshot(&self) -> Snapshot {
        let queue = self
            .resource
            .queues
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        let usage = self
            .context
            .ledger
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .usage;
        Snapshot {
            terminal_cause: queue.cause,
            resource_reclaimed: queue.reclaimed,
            last_acked: queue.last_acked,
            accepted_sequence: queue.accepted_sequence,
            usage,
            producer_outcome: queue.producer_outcome,
            cleanup_proof: queue.cleanup_proof,
        }
    }
    /// A busy queue/ledger is a pending observation, never a joined resource.
    pub fn try_snapshot(&self) -> Option<Snapshot> {
        let queue = self.resource.queues.try_lock().ok()?;
        let usage = self.context.ledger.try_lock().ok()?.usage;
        Some(Snapshot {
            terminal_cause: queue.cause,
            resource_reclaimed: queue.reclaimed,
            last_acked: queue.last_acked,
            accepted_sequence: queue.accepted_sequence,
            usage,
            producer_outcome: queue.producer_outcome,
            cleanup_proof: queue.cleanup_proof,
        })
    }
    /// Trusted host cleanup carries no permission to receive, send or advance a cursor.
    pub fn cleanup(&self) -> Status {
        self.resource.close(Status::Closed);
        self.resource.reap()
    }
    pub fn reap(&self) -> Status {
        self.resource.reap()
    }
}
impl Drop for ChannelBroker {
    fn drop(&mut self) {
        self.resource.close(Status::Closed);
        let _ = self.resource.reap();
    }
}
