//! Account for a job and reserve its slot before making it visible to the worker.
use super::*;

/// Opaque handle to a controlled slot; Ready is computation, not delivery.
/// Dropping requests cancellation and never rolls back an admitted effect.
pub struct JobHandle {
    id: TaskId,
    control: Arc<Control>,
    consumed: bool,
}
impl JobHandle {
    pub fn id(&self) -> TaskId {
        self.id
    }
    pub fn cancel(&self) {
        self.control.cancel(self.id.serial);
    }
    pub fn poll(&mut self) -> Poll {
        if self.consumed {
            return Poll::Consumed;
        }
        let mut state = self.control.lock();
        let terminal = matches!(state.phase, Phase::Stopped | Phase::Failed);
        let Some(slot) = state.jobs.get_mut(&self.id.serial) else {
            self.consumed = true;
            return Poll::Unavailable;
        };
        self.control.refresh(slot);
        if slot.report.is_some() {
            return Poll::Ready;
        }
        if terminal {
            state.jobs.remove(&self.id.serial);
            self.consumed = true;
            return Poll::Unavailable;
        }
        Poll::Pending
    }
    /// Final authority check and removal share the stop/cancel lock. Revocation
    /// is observed at this delivery boundary; it cannot retract an earlier read.
    /// ReadBound retains both the report and its capacity reservation.
    pub fn read(&mut self, max_bytes: usize) -> Result<Option<JobReport>, JobError> {
        if self.consumed {
            return Err(JobError::Consumed);
        }
        let mut state = self.control.lock();
        let terminal = matches!(state.phase, Phase::Stopped | Phase::Failed);
        let Some(slot) = state.jobs.get_mut(&self.id.serial) else {
            self.consumed = true;
            return Err(JobError::Unavailable);
        };
        self.control.refresh(slot);
        match slot.report.as_ref() {
            Some(report) if report.payload_bytes() > max_bytes => Err(JobError::ReadBound),
            Some(_) => {
                self.consumed = true;
                Ok(state
                    .jobs
                    .remove(&self.id.serial)
                    .and_then(|slot| slot.report))
            }
            None if terminal => {
                state.jobs.remove(&self.id.serial);
                self.consumed = true;
                Err(JobError::Unavailable)
            }
            None => Ok(None),
        }
    }
}
impl Drop for JobHandle {
    fn drop(&mut self) {
        if !self.consumed {
            self.control.abandon(self.id.serial);
        }
    }
}

impl<O: HostOwner> IoWorker<O> {
    /// Queued, running and unconsumed Ready slots share one capacity ceiling.
    /// There is no blocking send, auto-retry or replay. The complete input is
    /// charged to per-job and cumulative limits before admission.
    pub fn submit(
        &self,
        input: Vec<u8>,
        router: Box<dyn Router>,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        self.submit_routed(input, JobRouter::Raw(router), timeout, None)
    }
    /// Requires the managed owner; actual side effects must pass the context's
    /// durable dispatch boundary and use the original job's subcall reservation.
    pub fn submit_brokered(
        &self,
        input: Vec<u8>,
        router: Box<dyn BrokerRouter>,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        if self.control.authority.is_none() {
            return Err(JobError::InvalidOptions);
        }
        self.submit_routed(input, JobRouter::Brokered(router), timeout, None)
    }
    /// Execute the existing IO query frame with separately approved history scope.
    /// No HTTP backend, durable dispatch claim or effect preparation is available.
    pub fn submit_operation_history(
        &self,
        input: Vec<u8>,
        grant: OperationHistoryGrant,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        let authority = self
            .control
            .authority
            .as_ref()
            .ok_or(JobError::InvalidOptions)?;
        // Reject a foreign grant before sampling the original clock or admission.
        grant
            .validate_binding(&authority.binding)
            .map_err(|_| JobError::InvalidOptions)?;
        self.submit_routed(input, JobRouter::OperationHistory(grant), timeout, None)
    }

    pub(super) fn submit_routed(
        &self,
        input: Vec<u8>,
        router: JobRouter,
        timeout: Duration,
        service: Option<Box<ServiceJob>>,
    ) -> Result<JobHandle, JobError> {
        let input = Zeroizing::new(input);
        let operation_history = router.operation_history();
        // A history worker owns the original Store but is not a guest executor,
        // even if the installed package negotiated the mutation import.
        if self.control.mutation_history {
            return Err(JobError::InvalidOptions);
        }
        #[cfg(windows)]
        if matches!(router, JobRouter::Mutation(_))
            && (self.control.authority.is_none() || !self.control.mutation_enabled)
        {
            return Err(JobError::InvalidOptions);
        }
        if timeout.is_zero()
            || timeout > self.control.timeout
            || input.is_empty()
            || input.len() > MAX_TASK_BYTES
        {
            return Err(JobError::InvalidOptions);
        }
        if let Some(service) = &service
            && service.content.is_none()
            && service.request.invocation().headers.iter().any(|h| {
                h.name
                    .eq_ignore_ascii_case(crate::service_content::SCOPE_HEADER)
            })
        {
            return Err(JobError::InvalidOptions);
        }
        let deadline = Instant::now()
            .checked_add(timeout)
            .ok_or(JobError::InvalidOptions)?;
        let input_bytes = input.len() as u64;
        let mut state = self.control.lock();
        if state.phase != Phase::Running || self.control.revocation.is_revoked() {
            return Err(JobError::Closed);
        }
        if state.jobs.len() >= self.control.capacity {
            return Err(JobError::Busy);
        }
        if input_bytes > self.control.limits.max_job_bytes
            || self
                .control
                .limits
                .max_total_bytes
                .checked_sub(state.bytes)
                .is_none_or(|remaining| input_bytes > remaining)
        {
            return Err(JobError::Limit);
        }
        let serial = state.next;
        let next = state.next.checked_add(1).ok_or(JobError::Closed)?;
        let lease = self
            .control
            .authority
            .as_ref()
            .map(|a| {
                if let Some(service) = &service {
                    service
                        .grant
                        .validate_job(&a.binding, &service.request)
                        .map_err(|_| JobError::InvalidOptions)?;
                }
                a.with_time(|now| {
                    if let Some(grant) = &operation_history {
                        grant.check_at(now).map_err(|error| match error {
                            io_execution::Error::Expired => BindingError::Expired,
                            io_execution::Error::Limit => BindingError::Limit,
                            io_execution::Error::Clock => BindingError::Clock,
                            _ => BindingError::Denied,
                        })?;
                    }
                    if let Some(service) = &service {
                        service.grant.check(now)?;
                        if let Some(access) = &service.content {
                            access.check_at(now)?;
                        }
                    }
                    a.binding.admit_job_authenticated(
                        input_bytes,
                        self.control.limits.max_job_bytes,
                        now,
                    )
                })
                .map(Arc::new)
                .map_err(|e| match e {
                    BindingError::Limit => JobError::Limit,
                    _ => JobError::Closed,
                })
            })
            .transpose()?;
        state.next = next;
        state.bytes += input_bytes;
        let cancel = Cancellation::until(deadline);
        let cancel = match &self.control.authority {
            Some(authority) => Cancellation::linked(cancel, authority.cancellation.clone()),
            None => cancel,
        };
        let cancel = match &service {
            Some(service) => Cancellation::linked(cancel, service.grant.cancellation()),
            None => cancel,
        };
        state.jobs.insert(
            serial,
            Slot {
                cancel: cancel.clone(),
                report: None,
                abandoned: false,
                _lease: lease.clone(),
                http_guards: Vec::new(),
                service_grant: service.as_ref().map(|service| service.grant.clone()),
                service_content: service.as_ref().and_then(|s| s.content.clone()),
                operation_history,
            },
        );
        if self
            .sender
            .try_send(Message::Job(Job {
                serial,
                cancel: cancel.clone(),
                input,
                router,
                lease,
                service,
            }))
            .is_err()
        {
            state.jobs.remove(&serial);
            return Err(JobError::Unavailable);
        }
        Ok(JobHandle {
            id: TaskId {
                worker: self.control.id,
                serial,
            },
            control: Arc::clone(&self.control),
            consumed: false,
        })
    }
}
