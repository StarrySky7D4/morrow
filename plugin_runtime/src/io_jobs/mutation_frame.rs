//! Single-import Windows mutation jobs and exact reply correlation.
use super::*;

/// Own decoded chunk bytes across early returns and callback failures.
#[cfg(windows)]
struct SensitiveMutationRequest(mutation_wire::Request);
#[cfg(windows)]
impl std::ops::Deref for SensitiveMutationRequest {
    type Target = mutation_wire::Request;
    fn deref(&self) -> &Self::Target {
        &self.0
    }
}
#[cfg(windows)]
impl Drop for SensitiveMutationRequest {
    fn drop(&mut self) {
        if let mutation_wire::Action::Chunk { bytes, .. } = &mut self.0.action {
            bytes.zeroize();
        }
    }
}

impl<O: ManagedHostOwner> IoWorker<O> {
    /// A host-reviewed guest invocation. The supplied lease is only a selector;
    /// each paused import is checked against the original owner's delivered
    /// approval and, for Execute, its delivered one-shot permit.
    pub fn submit_mutation_guest_frame(
        &self,
        input: Vec<u8>,
        mode: MutationGuestJobMode,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        let mut input = Zeroizing::new(input);
        if !self.control.mutation_enabled || mode.lease().worker() != self.control.id {
            return Err(JobError::InvalidOptions);
        }
        let request = SensitiveMutationRequest(
            mutation_wire::Request::decode(&input).map_err(|_| JobError::InvalidOptions)?,
        );
        if request.reference != mode.lease().reference() || !mode.permits(&request.action) {
            return Err(JobError::InvalidOptions);
        }
        self.submit_routed(
            std::mem::take(&mut *input),
            JobRouter::Mutation(Box::new(MutationJob {
                mode,
                dispatch: owner_commands::dispatch_mutation_guest::<O>,
            })),
            timeout,
            None,
        )
    }
}

#[allow(clippy::too_many_arguments)]
pub(super) fn run_mutation_job<O: HostOwner>(
    files: &mut owner_commands::FileResources,
    package: &PreparedPackage,
    input: &[u8],
    cancel: &Cancellation,
    control: &Arc<Control>,
    mutation: &MutationJob,
    lease: Option<&Arc<IoJobLease>>,
    owner: &mut O,
    instance: Option<&ManagedInstance>,
) -> Result<JobReport, JobError> {
    if !package.package().mutation_enabled() || instance.is_none() || lease.is_none() {
        return Err(JobError::InvalidOptions);
    }
    let mut calls = 0u32;
    let mut bytes = input.len() as u64;
    let mut fault = None;
    let mut unknown = false;
    let mut last_response: Option<(SensitiveMutationRequest, Vec<u8>, mutation_wire::Response)> =
        None;
    let run = match package.start_mutation_frame(input, cancel.clone()) {
        Err(run) => run,
        Ok(mut frame) => {
            while let Some(pending) = frame.pending() {
                let token = pending.token.clone();
                let reply = (|| {
                    if pending.kind != crate::continuation::Kind::Mutation
                        || calls != 0
                        || pending.bytes != input
                        || pending.bytes.len() > mutation_wire::MAX_FRAME_BYTES
                    {
                        fault = Some(Fault::TaskProtocol);
                        return Err(());
                    }
                    if let Some(late) = control.fault(cancel) {
                        fault = Some(late);
                        return Err(());
                    }
                    let request = match mutation_wire::Request::decode(&pending.bytes) {
                        Ok(request) => SensitiveMutationRequest(request),
                        Err(_) => {
                            fault = Some(Fault::TaskProtocol);
                            return Err(());
                        }
                    };
                    // Charge request and worst-case reply to this job and its
                    // authenticated capability lease before original-owner work.
                    let reserved =
                        pending.bytes.len() as u64 + mutation_wire::MAX_FRAME_BYTES as u64;
                    if bytes
                        .checked_add(reserved)
                        .is_none_or(|n| n > control.limits.max_job_bytes)
                    {
                        fault = Some(Fault::Limits);
                        return Err(());
                    }
                    if let Err(error) = control.charge(
                        reserved,
                        &[mutation.mode.lease().capability()],
                        lease.map(Arc::as_ref),
                    ) {
                        fault = Some(error);
                        return Err(());
                    }
                    bytes += reserved;
                    let deadline = match Instant::now()
                        .checked_add(Duration::from_millis(request.deadline_ms as u64))
                    {
                        Some(deadline) => deadline,
                        None => {
                            fault = Some(Fault::Deadline);
                            return Err(());
                        }
                    };
                    let call_cancel =
                        Cancellation::linked(cancel.clone(), Cancellation::until(deadline));
                    if let Some(late) = control.fault(cancel) {
                        fault = Some(late);
                        return Err(());
                    }
                    calls += 1;
                    let response = match (mutation.dispatch)(
                        owner as &mut dyn std::any::Any,
                        instance,
                        control,
                        files,
                        &call_cancel,
                        deadline,
                        mutation.mode,
                        &request,
                    ) {
                        Ok(response) => response,
                        Err(_) => {
                            fault = Some(Fault::TaskProtocol);
                            unknown |= matches!(request.action, mutation_wire::Action::Execute);
                            return Err(());
                        }
                    };
                    unknown |= response.status == mutation_wire::Status::OutcomeUnknown;
                    if let Some(late) = control.fault(&call_cancel) {
                        fault = Some(late);
                        unknown = true;
                        return Err(());
                    }
                    if Instant::now() > deadline {
                        fault = Some(Fault::Deadline);
                        unknown = true;
                        return Err(());
                    }
                    let encoded = match response.encode(&request) {
                        Ok(encoded) if encoded.len() <= mutation_wire::MAX_FRAME_BYTES => encoded,
                        _ => {
                            fault = Some(Fault::TaskProtocol);
                            unknown = true;
                            return Err(());
                        }
                    };
                    last_response = Some((request, encoded.clone(), response));
                    Ok(encoded)
                })();
                frame
                    .resume(&token, reply)
                    .expect("same mutation pending call");
            }
            frame.finish()
        }
    };
    checked_runtime(owner, control.host)?;
    let mut execution = run.report;
    if let Some(fault) = fault.or_else(|| control.fault(cancel)) {
        execution.outcome = Err(fault);
        unknown |= calls > 0;
    }
    let mut mutation_response = None;
    let mut mutation_frame = None;
    if execution.outcome == Ok(0) {
        match (run.completion.as_ref(), last_response.as_ref()) {
            (Some(done), Some((request, encoded, response))) if done == encoded => {
                if mutation_wire::Response::decode(request, done).is_ok() {
                    mutation_response = Some(response.clone());
                    mutation_frame = Some(done.clone());
                } else {
                    execution.outcome = Err(Fault::TaskProtocol);
                }
            }
            _ => execution.outcome = Err(Fault::TaskProtocol),
        }
    }
    if execution.outcome != Ok(0) {
        unknown |= calls > 0;
    }
    Ok(JobReport {
        task: TaskReport {
            execution,
            response: None,
            output: None,
            failure: None,
        },
        response: None,
        mutation_response,
        mutation_frame,
        http_response: None,
        operation_response: None,
        operation_frame: None,
        operation_read_only: false,
        service_response: None,
        service_persistence: None,
        service_validity: None,
        calls,
        bytes,
        cancelled: false,
        unknown,
    })
}
