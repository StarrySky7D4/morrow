//! Scheduler ownership, debt accounting and explicit retirement.
use super::AgentError;
use morrow_codex_session_exec_windows_v1::BorrowedNativeResources;
use std::{
    collections::BTreeMap,
    panic::{AssertUnwindSafe, catch_unwind},
    sync::{
        Arc, Mutex, Weak,
        atomic::{AtomicBool, AtomicU64, Ordering},
    },
};

/// This token owns exactly one independent Arc to the port's actual scheduler.
/// Cloning the token never clones Core, Store, backend or Runtime ownership.
pub(super) struct SchedulerLease {
    id: u64,
    runtime: Mutex<Option<Arc<tokio::runtime::Runtime>>>,
    confirmed: AtomicBool,
    started: AtomicBool,
    released_unused: AtomicBool,
    resources: Arc<BorrowedNativeResources>,
}
pub const MAX_AGENT_SCHEDULERS: usize = 16;
static NEXT_SCHEDULER: AtomicU64 = AtomicU64::new(1);
static SCHEDULERS: Mutex<BTreeMap<u64, SchedulerRecord>> = Mutex::new(BTreeMap::new());
struct SchedulerRecord {
    runtime_pointer: usize,
    lease: Weak<SchedulerLease>,
    resources: Arc<BorrowedNativeResources>,
    debt: Option<Arc<tokio::runtime::Runtime>>,
    uncertain: bool,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct AgentSchedulerStatus {
    pub active_tokens: usize,
    pub retained_debts: usize,
    pub uncertain_debts: usize,
    pub capacity: usize,
}
pub fn agent_scheduler_status() -> AgentSchedulerStatus {
    let slots = SCHEDULERS.lock().unwrap_or_else(|e| e.into_inner());
    let active_tokens = slots
        .values()
        .filter(|r| r.lease.strong_count() != 0)
        .count();
    AgentSchedulerStatus {
        active_tokens,
        retained_debts: slots.len() - active_tokens,
        uncertain_debts: slots
            .values()
            .filter(|r| r.uncertain && r.lease.strong_count() == 0)
            .count(),
        capacity: MAX_AGENT_SCHEDULERS,
    }
}
/// Explicit scheduler-only recovery. It cannot acknowledge facts, restore a
/// missing owner, restart a command or repair ProtectedSession storage.
pub fn reap_agent_scheduler_debts() -> Result<usize, AgentError> {
    if tokio::runtime::Handle::try_current().is_ok() {
        return Err(AgentError::Busy);
    }
    let ids: Vec<_> = SCHEDULERS
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .iter()
        .filter(|(_, r)| r.lease.strong_count() == 0 && r.debt.is_some())
        .map(|(id, _)| *id)
        .collect();
    let mut reaped = 0;
    for id in ids {
        let item = {
            let mut slots = SCHEDULERS.lock().unwrap_or_else(|e| e.into_inner());
            slots
                .get_mut(&id)
                .and_then(|r| r.debt.take().map(|runtime| (runtime, r.resources.clone())))
        };
        let Some((runtime, resources)) = item else {
            continue;
        };
        let runtime = if resources.is_clean().unwrap_or(false) {
            match Arc::try_unwrap(runtime) {
                Ok(runtime) => {
                    if catch_unwind(AssertUnwindSafe(|| drop(runtime))).is_ok() {
                        SCHEDULERS
                            .lock()
                            .unwrap_or_else(|e| e.into_inner())
                            .remove(&id);
                        reaped += 1;
                    } else if let Some(r) = SCHEDULERS
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .get_mut(&id)
                    {
                        r.uncertain = true;
                    }
                    continue;
                }
                Err(runtime) => runtime,
            }
        } else {
            runtime
        };
        if let Some(r) = SCHEDULERS
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get_mut(&id)
        {
            r.debt = Some(runtime);
        }
    }
    Ok(reaped)
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AgentSchedulerPhase {
    NotRequired,
    Retained,
    WaitingForReferences,
    TokioContext,
    Shutdown,
    Unknown,
}
impl SchedulerLease {
    pub(super) fn started(&self) -> bool {
        self.started.load(Ordering::Acquire)
    }

    pub(super) fn mark_started(&self) {
        self.started.store(true, Ordering::Release);
    }

    pub(super) fn confirmed(&self) -> bool {
        self.confirmed.load(Ordering::Acquire)
    }

    pub(super) fn new(
        runtime: Arc<tokio::runtime::Runtime>,
        resources: Arc<BorrowedNativeResources>,
    ) -> Result<Arc<Self>, AgentError> {
        let pointer = Arc::as_ptr(&runtime) as usize;
        let mut slots = SCHEDULERS.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(record) = slots.values().find(|r| r.runtime_pointer == pointer) {
            if !Arc::ptr_eq(&record.resources, &resources) {
                return Err(AgentError::Invalid);
            }
            return record.lease.upgrade().ok_or(AgentError::Busy);
        }
        if slots.len() >= MAX_AGENT_SCHEDULERS {
            return Err(AgentError::Limit);
        }
        let id = NEXT_SCHEDULER
            .fetch_update(Ordering::AcqRel, Ordering::Acquire, |n| n.checked_add(1))
            .map_err(|_| AgentError::Limit)?;
        let lease = Arc::new(Self {
            id,
            runtime: Mutex::new(Some(runtime)),
            confirmed: AtomicBool::new(false),
            started: AtomicBool::new(false),
            released_unused: AtomicBool::new(false),
            resources: resources.clone(),
        });
        slots.insert(
            id,
            SchedulerRecord {
                runtime_pointer: pointer,
                lease: Arc::downgrade(&lease),
                resources,
                debt: None,
                uncertain: false,
            },
        );
        Ok(lease)
    }
    pub(super) fn release_unused(&self) {
        if self.started()
            || tokio::runtime::Handle::try_current().is_ok()
            || !self.resources.is_clean().unwrap_or(false)
        {
            return;
        }
        // Native clean counts do not prove that async captures have dropped.
        // Keep the original anchor when another Runtime Arc remains.
        if self.try_shutdown() == AgentSchedulerPhase::Shutdown {
            self.released_unused.store(true, Ordering::Release);
        }
    }
    /// The caller must first have actually joined AgentWorker and released its
    /// retired backend. A native resource count is not an async-task join proof.
    pub(super) fn try_shutdown(&self) -> AgentSchedulerPhase {
        if tokio::runtime::Handle::try_current().is_ok() {
            return AgentSchedulerPhase::TokioContext;
        }
        let mut slot = self.runtime.lock().unwrap_or_else(|e| e.into_inner());
        let Some(runtime) = slot.take() else {
            return if self.confirmed() {
                AgentSchedulerPhase::Shutdown
            } else {
                AgentSchedulerPhase::Unknown
            };
        };
        match Arc::try_unwrap(runtime) {
            Err(runtime) => {
                *slot = Some(runtime);
                AgentSchedulerPhase::WaitingForReferences
            }
            Ok(runtime) => {
                // Runtime::Drop synchronously shuts down its scheduler threads.
                // No deadline or shutdown_background can stand in for this.
                if catch_unwind(AssertUnwindSafe(|| drop(runtime))).is_err() {
                    return AgentSchedulerPhase::Unknown;
                }
                self.confirmed.store(true, Ordering::Release);
                SCHEDULERS
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .remove(&self.id);
                AgentSchedulerPhase::Shutdown
            }
        }
    }
}
impl Drop for SchedulerLease {
    fn drop(&mut self) {
        self.release_unused();
        if let Some(runtime) = self
            .runtime
            .get_mut()
            .unwrap_or_else(|e| e.into_inner())
            .take()
        {
            // This token already owns a reserved bounded slot. Quarantine keeps
            // it alive; explicit synchronous reap can retire it after facts/jobs
            // are actually clean and all external Runtime Arcs have gone.
            if let Some(record) = SCHEDULERS
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .get_mut(&self.id)
            {
                record.debt = Some(runtime);
                record.uncertain = true;
            }
        } else {
            let mut slots = SCHEDULERS.lock().unwrap_or_else(|e| e.into_inner());
            if self.confirmed()
                || self.released_unused.load(Ordering::Acquire)
            {
                slots.remove(&self.id);
            } else if let Some(record) = slots.get_mut(&self.id) {
                record.uncertain = true;
            }
        }
    }
}
