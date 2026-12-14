//! Authenticate the original owner and preserve it across spawn failure and retirement.
use super::*;

static NEXT_EXECUTOR: AtomicU64 = AtomicU64::new(1);

impl IoWorker<HostRuntime> {
    /// Low-level trusted callback executor; no managed IO authorization is implied.
    pub fn spawn(
        package: PreparedPackage,
        host: HostRuntime,
        connection: Connection,
        _clock: impl FnMut() -> u64 + Send + 'static,
        capacity: usize,
        limits: JobLimits,
    ) -> Result<Self, JobError> {
        Self::spawn_session_owned(
            Session::Raw(package, connection),
            host,
            None,
            capacity,
            limits,
        )
        .map_err(|failure| failure.error)
    }
    /// Authenticate the exact managed owner before handing it to the worker.
    /// Manager remains on the calling side: approval changes and Drop revoke the
    /// original Control immediately, without waiting for a synchronous router.
    /// The clock must be a bounded, non-reentrant monotonic time source: it runs
    /// inside serialized authorization and must not call worker/handle methods.
    #[allow(clippy::too_many_arguments)]
    pub fn spawn_managed(
        manager: &Manager,
        host: HostRuntime,
        instance: ManagedInstance,
        binding: IoBinding,
        clock: impl FnMut() -> u64 + Send + 'static,
        capacity: usize,
        limits: JobLimits,
    ) -> Result<Self, JobError> {
        Self::spawn_managed_owned(manager, host, instance, binding, clock, capacity, limits)
            .map_err(|failure| failure.error)
    }

    /// Compatibility path. Use `try_reclaim` with a containing owner when its
    /// storage guards must be recovered even after worker failure.
    pub fn try_finish(&mut self) -> Result<Option<HostRuntime>, JobError> {
        match self.try_reclaim()? {
            None => Ok(None),
            Some(exit) => {
                exit.result?;
                exit.maintenance?;
                Ok(Some(exit.owner))
            }
        }
    }
}

impl<O: HostOwner> IoWorker<O> {
    /// Move the complete original host owner into the executor. The instance
    /// must be admitted independently; a borrowed Pool root cannot be detached.
    #[allow(clippy::too_many_arguments)]
    pub fn spawn_managed_owned(
        manager: &Manager,
        owner: O,
        instance: ManagedInstance,
        binding: IoBinding,
        mut clock: impl FnMut() -> u64 + Send + 'static,
        capacity: usize,
        limits: JobLimits,
    ) -> Result<Self, Box<SpawnFailure<O>>> {
        let admission = catch_unwind(AssertUnwindSafe(|| {
            authenticate_managed_owner(manager, &owner, &instance, &binding, &mut clock)
        }))
        .unwrap_or(Err(JobError::Unavailable));
        Self::finish_managed_admission(admission, owner, instance, binding, clock, capacity, limits)
    }

    fn finish_managed_admission(
        admission: Result<(), JobError>,
        owner: O,
        instance: ManagedInstance,
        binding: IoBinding,
        clock: impl FnMut() -> u64 + Send + 'static,
        capacity: usize,
        limits: JobLimits,
    ) -> Result<Self, Box<SpawnFailure<O>>> {
        if let Err(error) = admission {
            return Err(Box::new(SpawnFailure {
                owner,
                instance: Some(instance),
                error,
            }));
        }
        let authority = Authority {
            cancellation: instance.cancellation(),
            binding,
            clock: Arc::new(Mutex::new(Box::new(clock))),
        };
        Self::spawn_session_owned(
            Session::Managed(instance),
            owner,
            Some(authority),
            capacity,
            limits,
        )
    }

    pub(super) fn spawn_session_owned(
        session: Session,
        owner: O,
        authority: Option<Authority>,
        capacity: usize,
        limits: JobLimits,
    ) -> Result<Self, Box<SpawnFailure<O>>> {
        let setup = catch_unwind(AssertUnwindSafe(|| {
            let host = owner.runtime();
            let package = session.package();
            let connection = session.connection();
            #[cfg(not(windows))]
            if package.package().mutation_enabled() {
                return Err(JobError::InvalidOptions);
            }
            let declared_mutation_budget = package.package().mutation_budget();
            let approved_mutation_budget = authority
                .as_ref()
                .and_then(|authority| authority.binding.mutation_budget());
            let mutation_history = authority
                .as_ref()
                .is_some_and(|authority| authority.binding.is_mutation_history());
            let budget = package
                .package()
                .io_declaration()
                .and_then(|declaration| declaration.budget.as_ref())
                .ok_or(JobError::InvalidOptions)?;
            let mutation_budget = if let (Some(declared), Some(approved)) =
                (declared_mutation_budget, approved_mutation_budget)
            {
                if !package.package().mutation_enabled() || mutation_history {
                    return Err(JobError::InvalidOptions);
                }
                JobLimits::mutation(
                    limits.max_calls,
                    limits.max_job_bytes,
                    limits.max_total_bytes,
                )?;
                if limits.max_job_bytes > declared.max_job_bytes
                    || limits.max_total_bytes > declared.max_bytes
                    || limits.max_job_bytes > approved.max_job_bytes
                    || limits.max_total_bytes > approved.max_bytes
                {
                    return Err(JobError::InvalidOptions);
                }
                Some(approved)
            } else {
                if approved_mutation_budget.is_some()
                    || declared_mutation_budget.is_some() && !mutation_history
                    || mutation_history
                        && (declared_mutation_budget.is_none()
                            || !package.package().mutation_enabled())
                {
                    return Err(JobError::InvalidOptions);
                }
                if mutation_history {
                    // Existing ordinary limits remain valid for earlier
                    // history readers. A larger single read must be the exact
                    // bounded-metadata profile on a history-only binding.
                    if limits.max_job_bytes > MAX_JOB_BYTES {
                        let content = limits
                            .max_job_bytes
                            .checked_sub(MAX_MUTATION_HISTORY_METADATA_BYTES)
                            .ok_or(JobError::InvalidOptions)?;
                        JobLimits::mutation_history(
                            limits.max_calls,
                            content,
                            limits.max_total_bytes,
                        )?;
                    } else {
                        JobLimits::new(
                            limits.max_calls,
                            limits.max_job_bytes,
                            limits.max_total_bytes,
                        )?;
                    }
                    if limits.max_job_bytes
                        > budget
                            .max_job_bytes
                            .checked_add(MAX_MUTATION_HISTORY_METADATA_BYTES)
                            .ok_or(JobError::InvalidOptions)?
                        || limits.max_total_bytes > budget.max_bytes
                    {
                        return Err(JobError::InvalidOptions);
                    }
                } else {
                    JobLimits::new(
                        limits.max_calls,
                        limits.max_job_bytes,
                        limits.max_total_bytes,
                    )?;
                }
                None
            };
            if capacity > budget.max_jobs as usize
                || mutation_budget.is_none()
                    && !mutation_history
                    && (limits.max_job_bytes > budget.max_job_bytes
                        || limits.max_total_bytes > budget.max_bytes)
                || limits.max_calls > package.limits().host_calls
            {
                return Err(JobError::InvalidOptions);
            }
            let timeout = Duration::from_millis(budget.max_duration_ms).min(MAX_TIMEOUT);
            if !(1..=MAX_PENDING).contains(&capacity)
                || connection.package_digest() != Some(package.package().digest())
                || host.connection_phase(connection)
                    != Ok(morrow_core::lifecycle::InstancePhase::Ready)
            {
                return Err(JobError::InvalidOptions);
            }
            let id = NEXT_EXECUTOR
                .fetch_update(Ordering::Relaxed, Ordering::Relaxed, |v| v.checked_add(1))
                .map_err(|_| JobError::InvalidOptions)?;
            let revocation = host
                .revocation(connection)
                .map_err(|_| JobError::InvalidOptions)?;
            let control = Arc::new(Control {
                host: host.binding(),
                authority,
                revocation,
                id,
                capacity,
                limits,
                timeout,
                mutation_enabled: package.package().mutation_enabled(),
                mutation_history,
                #[cfg(windows)]
                directory_request_enabled: package
                    .package()
                    .manifest()
                    .required_features
                    .iter()
                    .any(|feature| {
                        feature == morrow_core::plugin_package::DIRECTORY_REQUEST_FEATURE
                    }),
                #[cfg(windows)]
                directories: Mutex::new(Default::default()),
                state: Mutex::new(State {
                    phase: Phase::Running,
                    next: 1,
                    jobs: BTreeMap::new(),
                    pending_service_updates: 0,
                    bytes: 0,
                    owner_commands: 0,
                    owner_command_bytes: 0,
                    owner_command_status: Vec::new(),
                }),
            });
            let (sender, receiver) = mpsc::sync_channel(capacity);
            let service_authority = host.store_local().service_authority_control();
            Ok((control, sender, receiver, service_authority))
        }))
        .unwrap_or(Err(JobError::Unavailable));
        let (control, sender, receiver, service_authority) = match setup {
            Ok(setup) => setup,
            Err(error) => return Err(spawn_failure(owner, session, error)),
        };
        let id = control.id;
        let (owner_sender, owner_receiver) = mpsc::sync_channel(MAX_OWNER_COMMANDS);
        let inner = Arc::clone(&control);
        // A failed OS spawn drops its closure. Keep the only owner in a staged
        // slot also reachable here, so failure returns it instead of dropping it.
        let staged = Arc::new(Mutex::new(Some((owner, session))));
        let worker_owner = Arc::clone(&staged);
        let join = spawn_owner_thread(format!("morrow-io-job-{id}"), move || {
            let (mut owner, session) = worker_owner
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .take()
                .expect("worker owner staged once");
            let result = catch_unwind(AssertUnwindSafe(|| {
                worker_loop::execute(&session, &mut owner, &receiver, &owner_receiver, &inner)
            }));
            let mut result = match result {
                Ok(result) => result,
                Err(_) => Err(JobError::Unavailable),
            };
            if result.is_err() {
                // Failure revocation must not wait behind potentially slow
                // owner maintenance or disconnection hooks.
                inner.stop();
            }
            // Seal queue admission before retiring accepted-but-not-started
            // native inputs on this same worker, including after an unwind.
            {
                let mut state = inner.lock();
                if matches!(state.phase, Phase::Running | Phase::Draining) {
                    state.phase = Phase::Stopping;
                }
            }
            let retired = catch_unwind(AssertUnwindSafe(|| {
                while let Ok(command) = owner_receiver.try_recv() {
                    command.discard_on_worker();
                }
            }));
            #[cfg(windows)]
            let retained_directories = owner_commands::directories::retain_retirements(&inner);
            #[cfg(not(windows))]
            let directory_retirement_complete = true;
            #[cfg(windows)]
            let directory_retirement_complete = retained_directories.is_empty();
            let native_retirement = NativeRetirement {
                complete: retired.is_ok() && directory_retirement_complete,
                #[cfg(windows)]
                directories: retained_directories,
            };
            if retired.is_err() {
                // Unprocessed accepted inputs must not fall through to File's
                // unchecked destructor if exceptional queue retirement fails.
                std::mem::forget(owner_receiver);
            }
            if !native_retirement.is_complete() {
                if result.is_ok() {
                    result = Err(JobError::Unavailable);
                }
                inner.stop();
            }
            // Disconnect on success, panic and preparation failure before
            // sealing. Retain the first execution error independently.
            let disconnected = catch_unwind(AssertUnwindSafe(|| {
                checked_runtime(&mut owner, inner.host)?
                    .disconnect(session.connection())
                    .map_err(|_| JobError::Disconnect)
            }))
            .unwrap_or(Err(JobError::Unavailable));
            if result.is_ok() {
                result = disconnected;
            }
            if result.is_err() {
                inner.stop();
            }
            let instance = match session {
                Session::Managed(instance) if disconnected.is_err() => Some(instance),
                _ => None,
            };
            let maintenance = catch_unwind(AssertUnwindSafe(|| {
                // Exception to unconditional maintenance: a substituted runtime
                // must never direct sealing/cleanup at an alternate Store.
                if owner.runtime().binding() != inner.host {
                    return Err(JobError::InvalidOptions);
                }
                let result = owner.finish_io();
                if owner.runtime().binding() != inner.host {
                    return Err(JobError::InvalidOptions);
                }
                result
            }))
            .unwrap_or(Err(JobError::Unavailable));
            let mut state = inner.lock();
            if result.is_err() || maintenance.is_err() {
                inner.revocation.revoke();
            }
            state.phase = if result.is_ok() && maintenance.is_ok() {
                Phase::Stopped
            } else {
                Phase::Failed
            };
            owner_commands::clear_sensitive(&mut state);
            for slot in state.jobs.values_mut() {
                slot.cancel.cancel();
                inner.refresh(slot);
            }
            state.jobs.retain(|_, slot| !slot.abandoned);
            drop(state);
            WorkerExit {
                owner,
                result,
                maintenance,
                native_retirement,
                disconnect: disconnected,
                instance,
            }
        });
        let join = match join {
            Ok(join) => join,
            Err(_) => {
                let (owner, session) = staged
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .take()
                    .expect("failed spawn retains staged owner");
                return Err(spawn_failure(owner, session, JobError::Spawn));
            }
        };
        Ok(Self {
            sender,
            owner_sender,
            control,
            join: Some(join),
            service_authority,
        })
    }
}

impl<O: ManagedHostOwner> IoWorker<O> {
    /// Authenticate with the manager inside the complete owner, then move that
    /// same owner and original managed instance onto the execution thread.
    pub fn spawn_managed_owner(
        owner: O,
        instance: ManagedInstance,
        binding: IoBinding,
        mut clock: impl FnMut() -> u64 + Send + 'static,
        capacity: usize,
        limits: JobLimits,
    ) -> Result<Self, Box<SpawnFailure<O>>> {
        let admission = catch_unwind(AssertUnwindSafe(|| {
            let manager = owner.manager().ok_or(JobError::InvalidOptions)?;
            authenticate_managed_owner(manager, &owner, &instance, &binding, &mut clock)
        }))
        .unwrap_or(Err(JobError::Unavailable));
        Self::finish_managed_admission(admission, owner, instance, binding, clock, capacity, limits)
    }
}

fn authenticate_managed_owner<O: HostOwner>(
    manager: &Manager,
    owner: &O,
    instance: &ManagedInstance,
    binding: &IoBinding,
    clock: &mut impl FnMut() -> u64,
) -> Result<(), JobError> {
    binding
        .validate_identity(manager, owner.runtime(), instance)
        .map_err(|_| JobError::InvalidOptions)?;
    binding
        .check(manager, owner.runtime(), instance, clock())
        .map_err(|_| JobError::InvalidOptions)
}

fn spawn_failure<O: HostOwner>(
    owner: O,
    session: Session,
    error: JobError,
) -> Box<SpawnFailure<O>> {
    let instance = match session {
        Session::Managed(instance) => Some(instance),
        Session::Raw(..) => None,
    };
    Box::new(SpawnFailure {
        owner,
        instance,
        error,
    })
}
#[cfg(test)]
thread_local! {
    // Thread-local injection cannot interfere with concurrent tests or workers.
    pub(super) static FAIL_OWNER_SPAWN: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
}
fn spawn_owner_thread<T: Send + 'static>(
    name: String,
    run: impl FnOnce() -> T + Send + 'static,
) -> std::io::Result<JoinHandle<T>> {
    #[cfg(test)]
    if FAIL_OWNER_SPAWN.replace(false) {
        return Err(std::io::Error::other("injected worker spawn failure"));
    }
    thread::Builder::new().name(name).spawn(run)
}
