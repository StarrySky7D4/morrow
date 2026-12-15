//! Own the original handles from installation through checked retirement.

use super::*;

mod create;
mod observe;
mod resume;
mod retire;

/// Preinstallable retained owner for atomic Job-assigned child creation, narrow
/// original-handle observation/borrowing, at-most-once primary-thread resume,
/// and individually checked handle retirement.
///
/// The caller must install this struct into its bounded parent (P) reservation
/// before invoking any effectful method (`&mut self`). Across every error,
/// timeout, or unwind, the same instance retains the original `Job`, child
/// `hProcess`, primary `hThread`, raw `PROCESS_INFORMATION`, stdio/bootstrap
/// handle accounting, sticky `first_error`, and `no_replay` state without
/// invoking `TerminateProcess`, `TerminateJobObject`, or unchecked `Drop` closes.
pub struct RetainedJobOwner {
    job: RetainedHandleSlot,
    pi_storage: PROCESS_INFORMATION,
    raw_pi: RetainedRawProcessInformation,
    process: RetainedHandleSlot,
    primary_thread: RetainedHandleSlot,
    resume_slot: PrimaryThreadResumeSlot,
    borrowed_stdio: [RetainedBorrowedHandleSlot; MAX_RETAINED_INHERITED_HANDLES],
    borrowed_stdio_count: usize,
    bootstrap_duplications: [RetainedBootstrapDuplicationSlot; MAX_RETAINED_INHERITED_HANDLES],
    bootstrap_duplication_count: usize,
    attribute_storage: Vec<AttributeStorage>,
    attribute_list_initialized: bool,
    attribute_list_deleted: bool,
    attribute_jobs: [HANDLE; JOB_LIST_HANDLE_COUNT],
    attribute_handles: [HANDLE; MAX_RETAINED_INHERITED_HANDLES],
    attribute_handle_count: usize,
    observations: RetainedKernelObservations,
    outer_evidence: Option<OuterLifecycleEvidence>,
    first_error: Option<RetainedErrorRecord>,
    last_error: Option<RetainedErrorRecord>,
    error_count: u32,
    no_replay: bool,
    create_attempted: bool,
    post_create_validated: bool,
    phase: RetainedPhase,
    disposition: RetainedDisposition,
    budgets: RetainedCallBudgets,
}

// SAFETY: All kernel handles and heap allocations inside `RetainedJobOwner` are
// uniquely owned and mutated only through `&mut self`; Windows kernel handles
// are process-wide.
unsafe impl Send for RetainedJobOwner {}

impl RetainedJobOwner {
    /// Transfer the original `Job` into a preinstallable `RetainedJobOwner` before
    /// any child `CreateProcessW` call. Consumes `job` without closing its handle,
    /// preventing ordinary `Job` `Drop` from closing the final `KILL_ON_JOB_CLOSE` handle.
    pub fn from_job(job: Job) -> Self {
        let raw_job = job.into_raw_handle();
        Self::new_with_raw_job(raw_job)
    }

    #[cfg(test)]
    pub(crate) fn from_raw_job_for_test(raw_job: HANDLE) -> Self {
        Self::new_with_raw_job(raw_job)
    }

    fn new_with_raw_job(raw_job: HANDLE) -> Self {
        let job_slot = RetainedHandleSlot::from_open_raw(raw_job);
        let valid_job = job_slot.is_open();
        let mut owner = Self {
            job: job_slot,
            pi_storage: PROCESS_INFORMATION::default(),
            raw_pi: RetainedRawProcessInformation::default(),
            process: RetainedHandleSlot::empty(),
            primary_thread: RetainedHandleSlot::empty(),
            resume_slot: PrimaryThreadResumeSlot::default(),
            borrowed_stdio: [RetainedBorrowedHandleSlot::default(); MAX_RETAINED_INHERITED_HANDLES],
            borrowed_stdio_count: 0,
            bootstrap_duplications: [RetainedBootstrapDuplicationSlot::default();
                MAX_RETAINED_INHERITED_HANDLES],
            bootstrap_duplication_count: 0,
            attribute_storage: Vec::new(),
            attribute_list_initialized: false,
            attribute_list_deleted: false,
            attribute_jobs: [raw_job],
            attribute_handles: [ptr::null_mut(); MAX_RETAINED_INHERITED_HANDLES],
            attribute_handle_count: 0,
            observations: RetainedKernelObservations::default(),
            outer_evidence: None,
            first_error: None,
            last_error: None,
            error_count: 0,
            no_replay: !valid_job,
            create_attempted: false,
            post_create_validated: false,
            phase: if valid_job {
                RetainedPhase::JobInstalledPreCreate
            } else {
                RetainedPhase::FaultedRetained
            },
            disposition: if valid_job {
                RetainedDisposition::ActivePending
            } else {
                RetainedDisposition::UnknownRetained
            },
            budgets: RetainedCallBudgets {
                create_process_calls: 0,
                post_create_validation_calls: 0,
                resume_thread_calls: 0,
                original_handle_borrows: 0,
                bootstrap_duplication_count: 0,
                observation_polls: 0,
                max_observation_polls: DEFAULT_MAX_OBSERVATION_POLLS,
                retire_attempts: 0,
                close_handle_calls: 0,
            },
        };
        if !valid_job {
            let err = invalid("transferred Job handle is null or invalid");
            owner.record_error(RetainedOperationStage::JobTransferValidation, &err);
        }
        owner
    }

    /// Configure the finite non-blocking observation poll budget (`1..=65536`)
    /// in place on an installed pre-creation owner without consuming `self`.
    ///
    /// Restricted to the genuine valid pre-creation phase (`JobInstalledPreCreate`)
    /// with no prior error or creation attempt.
    /// On invalid bounds or late/invalid phase, records the error on `self`,
    /// transitions to `FaultedRetained` (`UnknownRetained`, `no_replay = true`),
    /// and preserves all original handle slots and call counters in the same owner.
    pub fn set_max_observation_polls(&mut self, max_polls: u32) -> io::Result<()> {
        if self.no_replay
            || self.create_attempted
            || self.first_error.is_some()
            || self.disposition != RetainedDisposition::ActivePending
            || self.phase != RetainedPhase::JobInstalledPreCreate
            || !self.job.is_open()
        {
            let err =
                input("observation poll budget configuration requires a valid pre-creation owner");
            self.record_error(RetainedOperationStage::PreCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        if max_polls == 0 || max_polls > MAX_OBSERVATION_POLLS_LIMIT {
            let err = input("observation poll budget must be within 1..=65536");
            self.record_error(RetainedOperationStage::PreCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        self.budgets.max_observation_polls = max_polls;
        Ok(())
    }

    fn record_error(&mut self, stage: RetainedOperationStage, error: &io::Error) {
        self.no_replay = true;
        self.disposition = RetainedDisposition::UnknownRetained;
        self.error_count = self.error_count.saturating_add(1);
        let record = RetainedErrorRecord {
            stage,
            kind: error.kind(),
            raw_os_error: error.raw_os_error(),
            message: error.to_string(),
        };
        if self.first_error.is_none() {
            self.first_error = Some(record.clone());
        }
        self.last_error = Some(record);
    }

    pub fn phase(&self) -> RetainedPhase {
        self.phase
    }

    pub fn disposition(&self) -> RetainedDisposition {
        self.disposition
    }

    pub fn no_replay(&self) -> bool {
        self.no_replay
    }

    pub fn first_error(&self) -> Option<&RetainedErrorRecord> {
        self.first_error.as_ref()
    }

    pub fn last_error(&self) -> Option<&RetainedErrorRecord> {
        self.last_error.as_ref()
    }

    pub fn error_count(&self) -> u32 {
        self.error_count
    }

    pub fn job_handle_slot(&self) -> RetainedHandleSlot {
        self.job
    }

    pub fn process_handle_slot(&self) -> RetainedHandleSlot {
        self.process
    }

    pub fn primary_thread_handle_slot(&self) -> RetainedHandleSlot {
        self.primary_thread
    }

    pub fn raw_process_information(&self) -> RetainedRawProcessInformation {
        self.raw_pi
    }

    pub fn resume_slot(&self) -> PrimaryThreadResumeSlot {
        self.resume_slot
    }

    pub fn kernel_observations(&self) -> RetainedKernelObservations {
        self.observations
    }

    pub fn outer_lifecycle_evidence(&self) -> Option<OuterLifecycleEvidence> {
        self.outer_evidence
    }

    pub fn call_budgets(&self) -> RetainedCallBudgets {
        self.budgets
    }

    pub fn borrowed_stdio_slots(&self) -> &[RetainedBorrowedHandleSlot] {
        &self.borrowed_stdio[..self.borrowed_stdio_count]
    }

    pub fn bootstrap_duplication_slots(&self) -> &[RetainedBootstrapDuplicationSlot] {
        &self.bootstrap_duplications[..self.bootstrap_duplication_count]
    }

    /// True if any owned handle slot, borrowed inherited handle, or bootstrap duplication
    /// has unresolved kernel debt.
    pub fn has_unresolved_debt(&self) -> bool {
        self.job.has_unresolved_debt()
            || self.process.has_unresolved_debt()
            || self.primary_thread.has_unresolved_debt()
            || (0..self.borrowed_stdio_count).any(|i| {
                self.borrowed_stdio[i].inherited_in_create_attempt
                    && !self.borrowed_stdio[i].caller_parent_copy_discharged
            })
            || (0..self.bootstrap_duplication_count).any(|i| {
                let s = &self.bootstrap_duplications[i];
                s.in_flight || s.failed_or_ambiguous || (s.succeeded && !s.discharged)
            })
    }
}

impl Drop for RetainedJobOwner {
    fn drop(&mut self) {
        // Never invoke TerminateProcess, TerminateJobObject, or implicit CloseHandle
        // on any open, in-flight, or failed handle slot.
        // If an unwind occurred while the attribute list was initialized before
        // CreateProcessW returned, retain the attribute storage and handle arrays.
        if self.attribute_list_initialized && !self.attribute_list_deleted {
            let storage = std::mem::take(&mut self.attribute_storage);
            std::mem::forget(storage);
        }
    }
}
