//! Check caller obligations and retire each original handle at most once.

use super::*;

impl RetainedJobOwner {
    /// Record that the caller has discharged its parent-side obligations for all
    /// borrowed `PROC_THREAD_ATTRIBUTE_HANDLE_LIST` entries (`stdin`, `stdout`,
    /// `stderr`, and any `extra_inherited` prebirth/bootstrap handles) supplied to
    /// `create_suspended_prepared_host_with_stdio`.
    pub fn confirm_borrowed_stdio_discharged(&mut self) -> io::Result<()> {
        if self.first_error.is_some() {
            let err = invalid("cannot discharge borrowed stdio on a faulted owner");
            self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
            return Err(err);
        }
        if !self.post_create_validated || self.borrowed_stdio_count < STDIO_HANDLE_COUNT {
            let err = invalid("owner has no validated borrowed stdio handles to discharge");
            self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
            return Err(err);
        }
        for i in 0..self.borrowed_stdio_count {
            self.borrowed_stdio[i].caller_parent_copy_discharged = true;
        }
        Ok(())
    }

    /// Record that all succeeded `DuplicateHandle` bootstrap transfers into C
    /// have completed their lifecycle after C exited.
    pub fn confirm_bootstrap_duplications_discharged(&mut self) -> io::Result<()> {
        if self.first_error.is_some() {
            let err = invalid("cannot discharge bootstrap duplications on a faulted owner");
            self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
            return Err(err);
        }
        if !self.observations.process_signaled || self.observations.exit_code.is_none() {
            let err = invalid(
                "bootstrap handle duplication debt can only be discharged after child exit signal",
            );
            self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
            return Err(err);
        }
        for i in 0..self.bootstrap_duplication_count {
            let slot = &mut self.bootstrap_duplications[i];
            if slot.in_flight || slot.failed_or_ambiguous || !slot.succeeded {
                let err =
                    invalid("unresolved or failed bootstrap duplication cannot be discharged");
                self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
            slot.discharged = true;
        }
        Ok(())
    }

    /// Record outer P lifecycle evidence (kept distinct from kernel observations).
    pub fn record_outer_lifecycle_evidence(
        &mut self,
        evidence: OuterLifecycleEvidence,
    ) -> io::Result<()> {
        if self.first_error.is_some() {
            let err = invalid("cannot record outer lifecycle evidence on a faulted owner");
            self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
            return Err(err);
        }
        self.outer_evidence = Some(evidence);
        Ok(())
    }

    fn all_stdio_and_bootstrap_debt_discharged(&self) -> bool {
        for i in 0..self.bootstrap_duplication_count {
            let slot = &self.bootstrap_duplications[i];
            if slot.in_flight || slot.failed_or_ambiguous || !slot.succeeded || !slot.discharged {
                return false;
            }
        }
        self.borrowed_stdio_count >= STDIO_HANDLE_COUNT
            && (0..self.borrowed_stdio_count).all(|i| {
                self.borrowed_stdio[i].inherited_in_create_attempt
                    && self.borrowed_stdio[i].caller_parent_copy_discharged
            })
    }

    /// True only when all real kernel observations, borrowed/bootstrap handle accounting,
    /// and separate outer P lifecycle evidence permit retiring the retained handles.
    pub fn can_retire_handles(&self) -> bool {
        self.first_error.is_none()
            && self.disposition == RetainedDisposition::ActivePending
            && self.phase == RetainedPhase::ChildExitedAwaitingRetirement
            && self.create_attempted
            && self.post_create_validated
            && self.resume_slot.outcome == PrimaryThreadResumeOutcome::ResumedFromSuspendCountOne
            && self.observations.process_signaled
            && self.observations.exit_code.is_some()
            && self.observations.thread_signaled
            && self.observations.post_exit_job_empty_observed
            && self.observations.last_active_processes == Some(0)
            && self.primary_thread.is_open()
            && self.process.is_open()
            && self.job.is_open()
            && self.all_stdio_and_bootstrap_debt_discharged()
            && self
                .outer_evidence
                .as_ref()
                .is_some_and(OuterLifecycleEvidence::all_discharged)
    }

    /// Retire all owned kernel handles (`primary_thread`, `process`, then `job`)
    /// using individually checked `CloseHandle` calls.
    ///
    /// Before each `CloseHandle`, the slot records `CloseInFlight`. On any close
    /// failure or unwind, the exact raw handle debt, `first_error`, and `no_replay`
    /// are retained and no remaining or ambiguous handles are retried.
    pub fn retire_handles(&mut self) -> io::Result<RetainedRetirementReceipt> {
        self.retire_handles_with_ops(&mut RealRetainedNativeOps)
    }

    pub(crate) fn retire_handles_with_ops(
        &mut self,
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<RetainedRetirementReceipt> {
        if self.budgets.retire_attempts >= 1 {
            let err = io::Error::new(
                io::ErrorKind::AlreadyExists,
                "retained handle retirement already attempted",
            );
            self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        if !self.can_retire_handles() {
            let err = io::Error::new(
                io::ErrorKind::WouldBlock,
                "retirement preconditions (signaled process/thread, post-exit empty Job, and outer debt discharge) are not satisfied",
            );
            self.record_error(RetainedOperationStage::OuterDebtVerification, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }

        self.budgets.retire_attempts = self.budgets.retire_attempts.saturating_add(1);
        let identity = self.verified_identity()?;
        let exit_code = self.observations.exit_code.unwrap();
        let outer_evidence = self.outer_evidence.unwrap();

        struct RetireInFlightGuard<'a> {
            owner: &'a mut RetainedJobOwner,
            completed: bool,
        }
        impl Drop for RetireInFlightGuard<'_> {
            fn drop(&mut self) {
                if !self.completed {
                    let err = io::Error::other("CloseHandle unwound during handle retirement");
                    self.owner
                        .record_error(RetainedOperationStage::UnwindDuringOperation, &err);
                    self.owner.phase = RetainedPhase::FaultedRetained;
                }
            }
        }

        let mut guard = RetireInFlightGuard {
            owner: self,
            completed: false,
        };

        // 1. Close original primary thread handle first.
        guard.owner.budgets.close_handle_calls =
            guard.owner.budgets.close_handle_calls.saturating_add(1);
        let closed_primary_thread_raw = match guard.owner.primary_thread.close_once(ops) {
            Ok(raw) => raw,
            Err(err) => {
                guard.completed = true;
                drop(guard);
                self.record_error(RetainedOperationStage::ClosePrimaryThread, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        };

        // 2. Close original child process handle second.
        guard.owner.budgets.close_handle_calls =
            guard.owner.budgets.close_handle_calls.saturating_add(1);
        let closed_process_raw = match guard.owner.process.close_once(ops) {
            Ok(raw) => raw,
            Err(err) => {
                guard.completed = true;
                drop(guard);
                self.record_error(RetainedOperationStage::CloseProcess, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        };

        // 3. Close original Job handle last, after child process/thread are closed and Job is empty.
        guard.owner.budgets.close_handle_calls =
            guard.owner.budgets.close_handle_calls.saturating_add(1);
        let closed_job_raw = match guard.owner.job.close_once(ops) {
            Ok(raw) => raw,
            Err(err) => {
                guard.completed = true;
                drop(guard);
                self.record_error(RetainedOperationStage::CloseJob, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        };

        guard.completed = true;
        drop(guard);

        self.phase = RetainedPhase::Retired;
        self.disposition = RetainedDisposition::RetiredCleanly;
        Ok(RetainedRetirementReceipt {
            identity,
            exit_code,
            kernel_observations: self.observations,
            outer_evidence,
            closed_primary_thread_raw,
            closed_process_raw,
            closed_job_raw,
        })
    }
}
