//! Capture native outputs before validation can fail or unwind.

use super::*;

impl RetainedJobOwner {
    fn capture_pi_outputs_immediately(
        &mut self,
        create_returned_true: bool,
        create_last_error: Option<u32>,
    ) {
        let raw_proc = self.pi_storage.hProcess;
        let raw_thread = self.pi_storage.hThread;
        self.raw_pi = RetainedRawProcessInformation {
            h_process: raw_proc as isize,
            h_thread: raw_thread as isize,
            dw_process_id: self.pi_storage.dwProcessId,
            dw_thread_id: self.pi_storage.dwThreadId,
            create_attempted: true,
            create_returned_true,
            create_last_error,
        };
        self.process.capture_raw_output(raw_proc);
        self.primary_thread.capture_raw_output(raw_thread);
    }

    /// Create the suspended child atomically inside the retained `Job` using
    /// caller-owned borrowed stdio and optional extra inherited originals
    /// (`RetainedChildStdio`) and a `PreparedTrustedHostEnvironment`.
    pub fn create_suspended_prepared_host_with_stdio(
        &mut self,
        exe: &Path,
        args: &[String],
        cwd: &Path,
        prepared: PreparedTrustedHostEnvironment,
        stdio: RetainedChildStdio<'_>,
    ) -> io::Result<RetainedChildIdentity> {
        self.create_suspended_prepared_host_with_stdio_and_ops(
            exe,
            args,
            cwd,
            prepared,
            stdio,
            &mut RealRetainedNativeOps,
        )
    }

    pub(crate) fn create_suspended_prepared_host_with_stdio_and_ops(
        &mut self,
        exe: &Path,
        args: &[String],
        cwd: &Path,
        prepared: PreparedTrustedHostEnvironment,
        stdio: RetainedChildStdio<'_>,
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<RetainedChildIdentity> {
        let mut raw_handles = [ptr::null_mut(); MAX_RETAINED_INHERITED_HANDLES];
        let count = STDIO_HANDLE_COUNT + stdio.extra_inherited.len();
        if count > MAX_RETAINED_INHERITED_HANDLES {
            let err = input("explicit inherited handle list exceeds 32-handle maximum");
            self.record_error(RetainedOperationStage::PreCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        raw_handles[0] = stdio.stdin.as_raw_handle();
        raw_handles[1] = stdio.stdout.as_raw_handle();
        raw_handles[2] = stdio.stderr.as_raw_handle();
        for (idx, extra) in stdio.extra_inherited.iter().enumerate() {
            raw_handles[STDIO_HANDLE_COUNT + idx] = extra.as_raw_handle();
        }
        self.create_with_raw_borrowed_stdio_and_ops(
            exe,
            args,
            cwd,
            prepared,
            &raw_handles[..count],
            ops,
        )
    }

    pub(crate) fn create_with_raw_borrowed_stdio_and_ops(
        &mut self,
        exe: &Path,
        args: &[String],
        cwd: &Path,
        prepared: PreparedTrustedHostEnvironment,
        borrowed_handles: &[HANDLE],
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<RetainedChildIdentity> {
        if self.phase != RetainedPhase::JobInstalledPreCreate || self.borrowed_stdio_count != 0 {
            let err = io::Error::new(
                io::ErrorKind::AlreadyExists,
                "retained child creation cannot be replayed on this owner",
            );
            self.record_error(RetainedOperationStage::PreCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        self.create_inner_with_raw_handles(exe, args, cwd, prepared, borrowed_handles, ops)
    }

    fn create_inner_with_raw_handles(
        &mut self,
        exe: &Path,
        args: &[String],
        cwd: &Path,
        prepared: PreparedTrustedHostEnvironment,
        inherited_handles: &[HANDLE],
        ops: &mut impl RetainedNativeOps,
    ) -> io::Result<RetainedChildIdentity> {
        if self.no_replay || self.create_attempted || self.first_error.is_some() {
            let err = io::Error::new(
                io::ErrorKind::AlreadyExists,
                "retained child creation cannot be replayed on this owner",
            );
            self.record_error(RetainedOperationStage::PreCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        if self.budgets.create_process_calls >= MAX_CREATE_PROCESS_CALLS {
            let err = invalid("retained CreateProcessW call budget exhausted");
            self.record_error(RetainedOperationStage::PreCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }

        let Some(raw_job) = self.job.open_raw_handle() else {
            let err = invalid("retained Job handle is not open before creation");
            self.record_error(RetainedOperationStage::JobTransferValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        };

        // Validate inputs and Job containment before touching any process creation API.
        let mut launch = match PreparedChildLaunch::prepare(exe, args, cwd, prepared) {
            Ok(v) => v,
            Err(err) => {
                self.record_error(RetainedOperationStage::PreCreationValidation, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        };

        if inherited_handles.len() < STDIO_HANDLE_COUNT
            || inherited_handles.len() > MAX_RETAINED_INHERITED_HANDLES
        {
            let err = input("inherited handle list must contain between 3 and 32 handles");
            self.record_error(RetainedOperationStage::PreCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }

        for (i, &h) in inherited_handles.iter().enumerate() {
            if h.is_null() || h == INVALID_HANDLE_VALUE || (h as isize) <= 0 {
                let err = input("inherited stdio/bootstrap handle is null, invalid, or pseudo");
                self.record_error(RetainedOperationStage::PreCreationValidation, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
            if h == raw_job {
                let err = input("Job handle must never appear in inherited HANDLE_LIST");
                self.record_error(RetainedOperationStage::PreCreationValidation, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
            if inherited_handles[..i].contains(&h) {
                let err = input("duplicate handle in explicit PROC_THREAD_ATTRIBUTE_HANDLE_LIST");
                self.record_error(RetainedOperationStage::PreCreationValidation, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        }

        if let Err(err) = ops.verify_job_containment(raw_job) {
            self.record_error(RetainedOperationStage::JobTransferValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }

        for &h in inherited_handles {
            match ops.handle_inheritable(h) {
                Ok(true) => {}
                Ok(false) => {
                    let err = invalid("explicit HANDLE_LIST entry is not marked inheritable");
                    self.record_error(RetainedOperationStage::PreCreationValidation, &err);
                    self.phase = RetainedPhase::FaultedRetained;
                    return Err(err);
                }
                Err(err) => {
                    self.record_error(RetainedOperationStage::PreCreationValidation, &err);
                    self.phase = RetainedPhase::FaultedRetained;
                    return Err(err);
                }
            }
        }

        self.borrowed_stdio_count = inherited_handles.len();
        for (idx, &h) in inherited_handles.iter().enumerate() {
            self.borrowed_stdio[idx] = RetainedBorrowedHandleSlot {
                raw: h as isize,
                inherited_in_create_attempt: true,
                caller_parent_copy_discharged: false,
            };
        }

        self.attribute_jobs = [raw_job];
        self.attribute_handle_count = inherited_handles.len();
        for (idx, &h) in inherited_handles.iter().enumerate() {
            self.attribute_handles[idx] = h;
        }

        // Preinstall in-flight creation state before invoking native CreateProcessW.
        self.pi_storage = PROCESS_INFORMATION::default();
        self.raw_pi = RetainedRawProcessInformation {
            create_attempted: true,
            ..Default::default()
        };
        self.create_attempted = true;
        self.no_replay = true;
        self.phase = RetainedPhase::CreateInFlight;
        self.budgets.create_process_calls = self.budgets.create_process_calls.saturating_add(1);

        struct CreateInFlightGuard<'a> {
            owner: &'a mut RetainedJobOwner,
            captured: bool,
        }
        impl Drop for CreateInFlightGuard<'_> {
            fn drop(&mut self) {
                if !self.captured {
                    self.owner.capture_pi_outputs_immediately(false, None);
                    let err = io::Error::other("CreateProcessW unwound after in-flight attempt");
                    self.owner
                        .record_error(RetainedOperationStage::UnwindDuringOperation, &err);
                    self.owner.phase = RetainedPhase::FaultedRetained;
                }
            }
        }

        let mut guard = CreateInFlightGuard {
            owner: self,
            captured: false,
        };
        let handle_count = guard.owner.attribute_handle_count;
        let call_result = ops.create_process_atomic(
            &launch.executable,
            &mut launch.command,
            &launch.environment,
            &launch.directory,
            &mut guard.owner.attribute_storage,
            &mut guard.owner.attribute_list_initialized,
            &mut guard.owner.attribute_list_deleted,
            &guard.owner.attribute_jobs,
            &guard.owner.attribute_handles[..handle_count],
            &mut guard.owner.pi_storage,
        );
        // Capture both raw PI outputs immediately before any fallible error check or validation,
        // including when CreateProcessW returns FALSE with partial outputs.
        if call_result.create_invoked
            || !guard.owner.pi_storage.hProcess.is_null()
            || !guard.owner.pi_storage.hThread.is_null()
            || guard.owner.pi_storage.dwProcessId != 0
            || guard.owner.pi_storage.dwThreadId != 0
        {
            guard.owner.capture_pi_outputs_immediately(
                call_result.create_ok,
                call_result.create_last_error,
            );
        }
        guard.captured = true;
        drop(guard);

        if let Some(setup_err) = call_result.setup_error {
            self.record_error(RetainedOperationStage::AttributeListSetup, &setup_err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(setup_err);
        }
        if !call_result.create_ok {
            let code = call_result.create_last_error.unwrap_or(0) as i32;
            let create_err = io::Error::from_raw_os_error(code);
            self.record_error(RetainedOperationStage::CreateProcess, &create_err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(create_err);
        }
        if let Some(cleanup_err) = call_result.cleanup_error {
            self.record_error(RetainedOperationStage::AttributeListCleanup, &cleanup_err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(cleanup_err);
        }

        // Post-CreateProcess validation on the captured original handles.
        // Never calls job.terminate(), TerminateProcess, or CloseHandle on error.
        if self.budgets.post_create_validation_calls >= MAX_POST_CREATE_VALIDATION_CALLS {
            let err = invalid("post-create validation budget exhausted");
            self.record_error(RetainedOperationStage::PostCreationValidation, &err);
            self.phase = RetainedPhase::FaultedRetained;
            return Err(err);
        }
        self.budgets.post_create_validation_calls =
            self.budgets.post_create_validation_calls.saturating_add(1);

        struct PostValidateGuard<'a> {
            owner: &'a mut RetainedJobOwner,
            completed: bool,
        }
        impl Drop for PostValidateGuard<'_> {
            fn drop(&mut self) {
                if !self.completed {
                    let err = io::Error::other("post-CreateProcess validation unwound");
                    self.owner
                        .record_error(RetainedOperationStage::UnwindDuringOperation, &err);
                    self.owner.phase = RetainedPhase::FaultedRetained;
                }
            }
        }

        let mut val_guard = PostValidateGuard {
            owner: self,
            completed: false,
        };
        let validation_result = (|| -> io::Result<RetainedChildIdentity> {
            let raw_proc = val_guard
                .owner
                .process
                .open_raw_handle()
                .ok_or_else(|| invalid("CreateProcessW returned invalid process handle"))?;
            let raw_thread = val_guard
                .owner
                .primary_thread
                .open_raw_handle()
                .ok_or_else(|| invalid("CreateProcessW returned invalid primary-thread handle"))?;
            if raw_proc == raw_thread {
                return Err(invalid(
                    "CreateProcessW returned identical process and primary-thread handles",
                ));
            }
            let expected_pid = val_guard.owner.raw_pi.dw_process_id;
            let expected_tid = val_guard.owner.raw_pi.dw_thread_id;
            if expected_pid == 0 || expected_tid == 0 {
                return Err(invalid("CreateProcessW returned zero PID or TID"));
            }

            ops.set_handle_inheritable(raw_proc, false)?;
            if ops.handle_inheritable(raw_proc)? {
                return Err(invalid("created process handle remains inheritable"));
            }
            val_guard.owner.observations.process_noninherited_confirmed = true;

            ops.set_handle_inheritable(raw_thread, false)?;
            if ops.handle_inheritable(raw_thread)? {
                return Err(invalid("created primary-thread handle remains inheritable"));
            }
            val_guard.owner.observations.thread_noninherited_confirmed = true;

            let actual_pid = ops.process_id(raw_proc)?;
            if actual_pid != expected_pid {
                return Err(invalid("created process PID mismatch"));
            }
            let creation_ft = ops.process_creation_filetime(raw_proc)?;
            if creation_ft == 0 {
                return Err(invalid("process creation identity missing"));
            }
            val_guard.owner.observations.creation_filetime = Some(creation_ft);

            let owner_pid = ops.thread_process_id(raw_thread)?;
            if owner_pid != actual_pid {
                return Err(invalid("primary thread process identity mismatch"));
            }
            let actual_tid = ops.thread_id(raw_thread)?;
            if actual_tid != expected_tid {
                return Err(invalid("created primary thread ID mismatch"));
            }
            if !ops.is_process_in_job(raw_proc, raw_job)? {
                return Err(invalid("atomic child Job membership not confirmed"));
            }
            val_guard.owner.observations.job_member_confirmed = true;

            ops.verify_job_containment(raw_job)?;
            if ops.wait_handle_signaled_nonblocking(raw_proc)? {
                val_guard.owner.observations.process_signaled = true;
                return Err(invalid(
                    "suspended child exited before validation completed",
                ));
            }

            val_guard.owner.observations.verified_pid = Some(actual_pid);
            val_guard.owner.observations.verified_tid = Some(actual_tid);
            Ok(RetainedChildIdentity {
                pid: actual_pid,
                primary_thread_id: actual_tid,
                creation_filetime: creation_ft,
                job_member_confirmed: true,
                process_noninherited_confirmed: true,
                thread_noninherited_confirmed: true,
            })
        })();
        val_guard.completed = true;
        drop(val_guard);

        let identity = match validation_result {
            Ok(id) => id,
            Err(err) => {
                self.record_error(RetainedOperationStage::PostCreationValidation, &err);
                self.phase = RetainedPhase::FaultedRetained;
                return Err(err);
            }
        };

        self.post_create_validated = true;
        self.phase = RetainedPhase::CreatedSuspendedValidated;
        Ok(identity)
    }
}
