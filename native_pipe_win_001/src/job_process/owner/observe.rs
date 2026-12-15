//! Bounded exit, primary thread and Job observations.

use super::*;

impl RetainedJobOwner {
    fn consume_observation_poll_budget(&mut self, stage: RetainedOperationStage) -> io::Result<()> {
        if self.budgets.observation_polls >= self.budgets.max_observation_polls {
            let err = io::Error::new(
                io::ErrorKind::TimedOut,
                "retained observation poll budget exhausted",
            );
            self.record_error(stage, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        self.budgets.observation_polls = self.budgets.observation_polls.saturating_add(1);
        Ok(())
    }

    /// Non-blocking observation of the original child `hProcess`.
    /// Preserves the full 32-bit exit status only after `WAIT_OBJECT_0` is observed
    /// on the original `hProcess` handle (so exit code `259` / `STILL_ACTIVE` is
    /// never confused with a running process).
    pub fn poll_process_exit(&mut self) -> io::Result<Option<u32>> {
        self.poll_process_exit_with_ops(&mut RealRetainedNativeOps)
    }

    pub(crate) fn poll_process_exit_with_ops(
        &mut self,
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<Option<u32>> {
        if self.first_error.is_some() {
            let err = invalid("cannot poll process exit on a faulted retained owner");
            self.record_error(RetainedOperationStage::ObserveProcessWait, &err);
            return Err(err);
        }
        if !matches!(
            self.phase,
            RetainedPhase::Running | RetainedPhase::ChildExitedAwaitingRetirement
        ) {
            let err = invalid("process exit observation requires a resumed running child");
            self.record_error(RetainedOperationStage::ObserveProcessWait, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        if let Some(code) = self.observations.exit_code {
            return Ok(Some(code));
        }
        self.consume_observation_poll_budget(RetainedOperationStage::ObserveProcessWait)?;
        let Some(raw_proc) = self.process.open_raw_handle() else {
            let err = invalid("original process handle is not open for wait observation");
            self.record_error(RetainedOperationStage::ObserveProcessWait, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        };
        let signaled = match ops.wait_handle_signaled_nonblocking(raw_proc) {
            Ok(v) => v,
            Err(err) => {
                self.record_error(RetainedOperationStage::ObserveProcessWait, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        };
        if !signaled {
            return Ok(None);
        }
        self.observations.process_signaled = true;
        let code = match ops.process_exit_code(raw_proc) {
            Ok(c) => c,
            Err(err) => {
                self.record_error(RetainedOperationStage::ObserveProcessExitCode, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        };
        self.observations.exit_code = Some(code);
        self.phase = RetainedPhase::ChildExitedAwaitingRetirement;
        Ok(Some(code))
    }

    /// Convenience wrapper returning `ExitStatus::from_raw(code)` only after signal observation.
    pub fn poll_process_exit_status(&mut self) -> io::Result<Option<ExitStatus>> {
        Ok(self.poll_process_exit()?.map(ExitStatus::from_raw))
    }

    /// Non-blocking observation of whether the original primary `hThread` is signaled.
    pub fn poll_primary_thread_signaled(&mut self) -> io::Result<bool> {
        self.poll_primary_thread_signaled_with_ops(&mut RealRetainedNativeOps)
    }

    pub(crate) fn poll_primary_thread_signaled_with_ops(
        &mut self,
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<bool> {
        if self.first_error.is_some() {
            let err = invalid("cannot poll primary thread on a faulted retained owner");
            self.record_error(RetainedOperationStage::ObservePrimaryThreadWait, &err);
            return Err(err);
        }
        if !matches!(
            self.phase,
            RetainedPhase::Running | RetainedPhase::ChildExitedAwaitingRetirement
        ) {
            let err = invalid("primary thread wait observation requires a resumed child");
            self.record_error(RetainedOperationStage::ObservePrimaryThreadWait, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        if self.observations.thread_signaled {
            return Ok(true);
        }
        self.consume_observation_poll_budget(RetainedOperationStage::ObservePrimaryThreadWait)?;
        let Some(raw_thread) = self.primary_thread.open_raw_handle() else {
            let err = invalid("original primary-thread handle is not open for wait observation");
            self.record_error(RetainedOperationStage::ObservePrimaryThreadWait, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        };
        match ops.wait_handle_signaled_nonblocking(raw_thread) {
            Ok(signaled) => {
                if signaled {
                    self.observations.thread_signaled = true;
                }
                Ok(signaled)
            }
            Err(err) => {
                self.record_error(RetainedOperationStage::ObservePrimaryThreadWait, &err);
                self.phase = RetainedPhase::FaultedRetained;
                Err(err)
            }
        }
    }

    /// Query the original `Job`'s current `ActiveProcesses` count.
    /// `post_exit_job_empty_observed` becomes `true` only when `active == 0` is
    /// observed after both the original `hProcess` and `hThread` have signaled.
    pub fn poll_job_active_processes(&mut self) -> io::Result<u32> {
        self.poll_job_active_processes_with_ops(&mut RealRetainedNativeOps)
    }

    pub(crate) fn poll_job_active_processes_with_ops(
        &mut self,
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<u32> {
        if self.first_error.is_some() {
            let err = invalid("cannot query Job accounting on a faulted retained owner");
            self.record_error(RetainedOperationStage::ObserveJobAccounting, &err);
            return Err(err);
        }
        self.consume_observation_poll_budget(RetainedOperationStage::ObserveJobAccounting)?;
        let Some(raw_job) = self.job.open_raw_handle() else {
            let err = invalid("original Job handle is not open for accounting observation");
            self.record_error(RetainedOperationStage::ObserveJobAccounting, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        };
        match ops.job_active_processes(raw_job) {
            Ok(active) => {
                self.observations.last_active_processes = Some(active);
                if active == 0
                    && self.observations.process_signaled
                    && self.observations.exit_code.is_some()
                    && self.observations.thread_signaled
                {
                    self.observations.post_exit_job_empty_observed = true;
                }
                Ok(active)
            }
            Err(err) => {
                self.record_error(RetainedOperationStage::ObserveJobAccounting, &err);
                self.phase = RetainedPhase::FaultedRetained;
                Err(err)
            }
        }
    }

    /// Perform one combined non-blocking observation pass of process exit,
    /// primary thread signal, and Job active-process accounting.
    pub fn poll_lifecycle_observations(&mut self) -> io::Result<RetainedKernelObservations> {
        self.poll_lifecycle_observations_with_ops(&mut RealRetainedNativeOps)
    }

    pub(crate) fn poll_lifecycle_observations_with_ops(
        &mut self,
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<RetainedKernelObservations> {
        let _ = self.poll_process_exit_with_ops(ops)?;
        let _ = self.poll_primary_thread_signaled_with_ops(ops)?;
        let _ = self.poll_job_active_processes_with_ops(ops)?;
        Ok(self.observations)
    }
}
