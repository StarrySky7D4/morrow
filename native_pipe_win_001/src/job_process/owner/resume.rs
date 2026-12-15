//! Borrow exact handles, account for bootstrap copies and resume at most once.

use super::*;

impl RetainedJobOwner {
    /// Read the verified child identity (PID, TID, full 64-bit creation FILETIME,
    /// Job membership, and noninheritance) established from the original handles.
    pub fn verified_identity(&self) -> io::Result<RetainedChildIdentity> {
        if !self.post_create_validated {
            return Err(invalid(
                "child identity has not completed post-create validation",
            ));
        }
        let pid = self
            .observations
            .verified_pid
            .ok_or_else(|| invalid("verified child PID missing"))?;
        let tid = self
            .observations
            .verified_tid
            .ok_or_else(|| invalid("verified primary thread ID missing"))?;
        let creation_filetime = self
            .observations
            .creation_filetime
            .ok_or_else(|| invalid("verified child creation FILETIME missing"))?;
        Ok(RetainedChildIdentity {
            pid,
            primary_thread_id: tid,
            creation_filetime,
            job_member_confirmed: self.observations.job_member_confirmed,
            process_noninherited_confirmed: self.observations.process_noninherited_confirmed,
            thread_noninherited_confirmed: self.observations.thread_noninherited_confirmed,
        })
    }

    /// Borrow the original created child `hProcess` within the finite borrow budget.
    /// Originals remain owned by `RetainedJobOwner`.
    pub fn borrow_original_process_handle(
        &mut self,
    ) -> io::Result<OriginalProcessHandleBorrow<'_>> {
        if !self.post_create_validated || self.first_error.is_some() {
            let err = invalid("original process handle borrow requires validated active owner");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        }
        if self.budgets.original_handle_borrows >= MAX_ORIGINAL_HANDLE_BORROWS {
            let err = invalid("original handle borrow budget exhausted");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        }
        let Some(raw) = self.process.open_raw_handle() else {
            let err = invalid("original process handle is not open");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        };
        self.budgets.original_handle_borrows =
            self.budgets.original_handle_borrows.saturating_add(1);
        Ok(OriginalProcessHandleBorrow {
            raw,
            _owner: PhantomData,
        })
    }

    /// Borrow the original created child primary `hThread` within the finite borrow budget.
    pub fn borrow_original_primary_thread_handle(
        &mut self,
    ) -> io::Result<OriginalThreadHandleBorrow<'_>> {
        if !self.post_create_validated || self.first_error.is_some() {
            let err = invalid("original thread handle borrow requires validated active owner");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        }
        if self.budgets.original_handle_borrows >= MAX_ORIGINAL_HANDLE_BORROWS {
            let err = invalid("original handle borrow budget exhausted");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        }
        let Some(raw) = self.primary_thread.open_raw_handle() else {
            let err = invalid("original primary-thread handle is not open");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        };
        self.budgets.original_handle_borrows =
            self.budgets.original_handle_borrows.saturating_add(1);
        Ok(OriginalThreadHandleBorrow {
            raw,
            _owner: PhantomData,
        })
    }

    /// Borrow the original `Job` handle within the finite borrow budget.
    pub fn borrow_original_job_handle(&mut self) -> io::Result<OriginalJobHandleBorrow<'_>> {
        if self.first_error.is_some() {
            let err = invalid("original Job handle borrow requires non-faulted owner");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        }
        if self.budgets.original_handle_borrows >= MAX_ORIGINAL_HANDLE_BORROWS {
            let err = invalid("original handle borrow budget exhausted");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        }
        let Some(raw) = self.job.open_raw_handle() else {
            let err = invalid("original Job handle is not open");
            self.record_error(RetainedOperationStage::OriginalHandleBorrow, &err);
            return Err(err);
        };
        self.budgets.original_handle_borrows =
            self.budgets.original_handle_borrows.saturating_add(1);
        Ok(OriginalJobHandleBorrow {
            raw,
            _owner: PhantomData,
        })
    }

    /// Pre-register an in-flight `DuplicateHandle` capability transfer into C
    /// from a lifetime-bound `BorrowedHandle` before invoking `DuplicateHandle`.
    /// Bounded to `<= 32` total slots.
    pub fn begin_bootstrap_borrowed_handle_duplication(
        &mut self,
        source_handle: BorrowedHandle<'_>,
    ) -> io::Result<usize> {
        self.begin_bootstrap_handle_duplication(source_handle.as_raw_handle() as isize)
    }

    /// Pre-register an in-flight `DuplicateHandle` capability transfer into C
    /// before the caller invokes `DuplicateHandle`. Bounded to `<= 32` total slots.
    pub fn begin_bootstrap_handle_duplication(
        &mut self,
        source_raw_handle: isize,
    ) -> io::Result<usize> {
        if !self.post_create_validated || self.first_error.is_some() {
            let err = invalid("bootstrap duplication requires validated created child");
            self.record_error(RetainedOperationStage::BootstrapHandleAccounting, &err);
            return Err(err);
        }
        if source_raw_handle <= 0 || (source_raw_handle as HANDLE) == INVALID_HANDLE_VALUE {
            let err = input("bootstrap duplication source handle is invalid or pseudo");
            self.record_error(RetainedOperationStage::BootstrapHandleAccounting, &err);
            return Err(err);
        }
        if self.bootstrap_duplication_count >= MAX_RETAINED_INHERITED_HANDLES {
            let err = input("bootstrap handle duplication exceeds 32-handle maximum");
            self.record_error(RetainedOperationStage::BootstrapHandleAccounting, &err);
            return Err(err);
        }
        let idx = self.bootstrap_duplication_count;
        self.bootstrap_duplication_count += 1;
        self.budgets.bootstrap_duplication_count =
            self.budgets.bootstrap_duplication_count.saturating_add(1);
        self.bootstrap_duplications[idx] = RetainedBootstrapDuplicationSlot {
            source_raw: source_raw_handle,
            in_flight: true,
            succeeded: false,
            failed_or_ambiguous: false,
            discharged: false,
        };
        Ok(idx)
    }

    /// Complete a pre-registered `DuplicateHandle` bootstrap slot. On failure,
    /// retains the remote duplication debt and marks `UnknownRetained` / `no_replay`.
    pub fn complete_bootstrap_handle_duplication(
        &mut self,
        slot_index: usize,
        outcome: io::Result<()>,
    ) -> io::Result<()> {
        if slot_index >= self.bootstrap_duplication_count {
            let err = input("bootstrap duplication slot index out of bounds");
            self.record_error(RetainedOperationStage::BootstrapHandleAccounting, &err);
            return Err(err);
        }
        let slot = &mut self.bootstrap_duplications[slot_index];
        if !slot.in_flight {
            let err = invalid("bootstrap duplication slot is not in flight");
            self.record_error(RetainedOperationStage::BootstrapHandleAccounting, &err);
            return Err(err);
        }
        slot.in_flight = false;
        match outcome {
            Ok(()) => {
                slot.succeeded = true;
                Ok(())
            }
            Err(err) => {
                slot.failed_or_ambiguous = true;
                self.record_error(RetainedOperationStage::BootstrapHandleAccounting, &err);
                self.phase = RetainedPhase::FaultedRetained;
                Err(err)
            }
        }
    }

    /// Resume the original primary thread at most once, recording the attempt in
    /// `resume_slot` before invoking `ResumeThread`. Keeps the original primary
    /// thread handle in `self.primary_thread` across success, failure, unexpected
    /// suspend count, or unwind; never takes-and-drops it.
    pub fn resume_primary_thread(&mut self) -> io::Result<()> {
        self.resume_primary_thread_with_ops(&mut RealRetainedNativeOps)
    }

    pub(crate) fn resume_primary_thread_with_ops(
        &mut self,
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<()> {
        if self.resume_slot.attempted || self.budgets.resume_thread_calls >= MAX_RESUME_THREAD_CALLS
        {
            let err = io::Error::new(
                io::ErrorKind::AlreadyExists,
                "primary thread resume already attempted",
            );
            self.record_error(RetainedOperationStage::ResumePrimaryThread, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        if !self.post_create_validated
            || self.first_error.is_some()
            || self.phase != RetainedPhase::CreatedSuspendedValidated
        {
            let err = io::Error::new(
                io::ErrorKind::InvalidInput,
                "primary thread resume requires a validated suspended child with no prior error",
            );
            self.record_error(RetainedOperationStage::ResumePrimaryThread, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        for i in 0..self.bootstrap_duplication_count {
            let slot = &self.bootstrap_duplications[i];
            if slot.in_flight || slot.failed_or_ambiguous {
                let err = invalid("unresolved bootstrap duplication debt blocks child resume");
                self.record_error(RetainedOperationStage::ResumePrimaryThread, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        }
        let Some(raw_thread) = self.primary_thread.open_raw_handle() else {
            let err = invalid("original primary-thread handle is not open for resume");
            self.record_error(RetainedOperationStage::ResumePrimaryThread, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        };

        // Record attempt before invoking native ResumeThread; never take the handle out of `self`.
        self.resume_slot.attempted = true;
        self.resume_slot.call_count = self.resume_slot.call_count.saturating_add(1);
        self.resume_slot.outcome = PrimaryThreadResumeOutcome::InFlight;
        self.budgets.resume_thread_calls = self.budgets.resume_thread_calls.saturating_add(1);

        struct ResumeInFlightGuard<'a> {
            owner: &'a mut RetainedJobOwner,
            completed: bool,
        }
        impl Drop for ResumeInFlightGuard<'_> {
            fn drop(&mut self) {
                if !self.completed {
                    self.owner.resume_slot.outcome = PrimaryThreadResumeOutcome::Unwound;
                    let err = io::Error::other("ResumeThread unwound after in-flight attempt");
                    self.owner
                        .record_error(RetainedOperationStage::UnwindDuringOperation, &err);
                    self.owner.phase = RetainedPhase::FaultedRetained;
                }
            }
        }

        let mut guard = ResumeInFlightGuard {
            owner: self,
            completed: false,
        };
        let resume_result = ops.resume_thread(raw_thread);
        guard.completed = true;
        drop(guard);

        match resume_result {
            Ok(1) => {
                self.resume_slot.previous_suspend_count = Some(1);
                self.resume_slot.outcome = PrimaryThreadResumeOutcome::ResumedFromSuspendCountOne;
                self.phase = RetainedPhase::Running;
                Ok(())
            }
            Ok(other_count) => {
                self.resume_slot.previous_suspend_count = Some(other_count);
                self.resume_slot.outcome =
                    PrimaryThreadResumeOutcome::UnexpectedSuspendCount(other_count);
                let err = invalid("primary thread previous suspend count was not one");
                self.record_error(RetainedOperationStage::ResumePrimaryThread, &err);
                self.phase = RetainedPhase::FaultedRetained;
                Err(err)
            }
            Err(os_code) => {
                self.resume_slot.previous_suspend_count = Some(u32::MAX);
                self.resume_slot.outcome = PrimaryThreadResumeOutcome::NativeError(os_code);
                let err = io::Error::from_raw_os_error(os_code as i32);
                self.record_error(RetainedOperationStage::ResumePrimaryThread, &err);
                self.phase = RetainedPhase::FaultedRetained;
                Err(err)
            }
        }
    }
}
