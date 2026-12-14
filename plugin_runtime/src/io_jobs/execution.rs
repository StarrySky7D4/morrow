//! Run guest IO frames with live authorization before dispatch and delivery.
use super::*;

#[allow(clippy::too_many_arguments)]
pub(super) fn run_job<O: HostOwner>(
    files: &mut owner_commands::FileResources,
    package: &PreparedPackage,
    input: &[u8],
    cancel: &Cancellation,
    control: &Arc<Control>,
    router: &mut JobRouter,
    lease: Option<&Arc<IoJobLease>>,
    owner: &mut O,
    owner_receiver: &Receiver<owner_commands::Command<O>>,
    instance: Option<&ManagedInstance>,
    broker: &Broker,
    http_guards: &mut Vec<crate::http_io::HttpCallGuard>,
    service: Option<&ServiceJob>,
    history: Option<&(Record, service_history::Validity)>,
) -> Result<JobReport, JobError> {
    let operation_history = router.operation_history();
    let delivery_fault = |guards: &[crate::http_io::HttpCallGuard]| {
        service_execution::service_job_fault(
            control,
            cancel,
            service,
            guards,
            history.map(|(_, validity)| validity),
        )
        .or_else(|| control.operation_fault(operation_history.as_ref()))
    };
    let operation_read_only = operation_history.is_some();
    let mut owner_error = None;
    let mut calls = 0u32;
    let mut bytes = input.len() as u64;
    let mut fault: Option<Fault> = None;
    let mut unknown = false;
    let mut last_request: Option<Vec<u8>> = None;
    let mut last_response: Option<Vec<u8>> = None;
    if let Some(fault) = delivery_fault(http_guards) {
        let mut report = cancelled_report(package, fault);
        report.bytes = bytes;
        report.unknown = history.is_some();
        report.service_validity = history.map(|(_, validity)| validity.clone());
        return Ok(report);
    }
    let run = match package.start_service_frame(input, cancel.clone()) {
        Err(run) => run,
        Ok(mut frame) => {
            while let Some(pending) = frame.pending() {
                let token = pending.token.clone();
                let content_call = pending.kind == crate::continuation::Kind::Core;
                let request = pending.bytes.as_slice();
                // Each route borrows the owner only for this import. The frame
                // keeps owned guest state, and final validation stays below.
                let response = (|| {
                    if fault.is_some() {
                        return Err(());
                    }
                    if let Some(late) = delivery_fault(http_guards) {
                        fault = Some(late);
                        return Err(());
                    }
                    if calls >= control.limits.max_calls {
                        fault = Some(Fault::Limits);
                        return Err(());
                    }
                    if operation_read_only && content_call {
                        fault = Some(Fault::TaskProtocol);
                        return Err(());
                    }
                    if content_call && service.and_then(|s| s.content.as_ref()).is_none() {
                        fault = Some(Fault::TaskProtocol);
                        return Err(());
                    }
                    let capabilities: &[IoCapability] = if lease.is_some() && !content_call {
                        match Request::decode(request).map(|r| r.action().clone()) {
                            Ok(Action::QueryOperation { .. }) if operation_read_only => {
                                &[IoCapability::HttpRequest]
                            }
                            Ok(_) if operation_read_only => {
                                fault = Some(Fault::TaskProtocol);
                                return Err(());
                            }
                            Ok(
                                Action::Read { .. } | Action::Finish { .. } | Action::Cancel { .. },
                            ) => &[IoCapability::FileRead],
                            Ok(Action::SubmitHttp(http)) if !http.credential.is_empty() => {
                                &[IoCapability::HttpRequest, IoCapability::CredentialUse]
                            }
                            Ok(Action::SubmitHttp(_)) => &[IoCapability::HttpRequest],
                            _ => {
                                fault = Some(Fault::TaskProtocol);
                                return Err(());
                            }
                        }
                    } else {
                        &[]
                    };
                    // The request is charged before the router may produce any external
                    // effect, so a byte cap is never discovered after the call.
                    let operation_reply_bound = if operation_read_only {
                        morrow_core::io::MAX_OPERATION_RESPONSE_BYTES as u64
                    } else {
                        0
                    };
                    let request_charge = request.len() as u64 + operation_reply_bound;
                    if bytes
                        .checked_add(request_charge)
                        .is_none_or(|total| total > control.limits.max_job_bytes)
                    {
                        fault = Some(Fault::Limits);
                        return Err(());
                    }
                    if let Err(error) =
                        control.charge(request_charge, capabilities, lease.map(Arc::as_ref))
                    {
                        fault = Some(error);
                        return Err(());
                    }
                    bytes += request_charge;
                    // Recheck just before dispatch. Once a synchronous trusted router
                    // starts, a later cancellation cannot claim its effects did not occur.
                    if let Some(late) = delivery_fault(http_guards) {
                        fault = Some(late);
                        return Err(());
                    }
                    let call = calls;
                    calls += 1;
                    let mut reserved = operation_reply_bound;
                    let routed = if content_call {
                        let response_bound = morrow_core::runtime::MAX_MESSAGE_BYTES as u64;
                        if bytes
                            .checked_add(response_bound)
                            .is_none_or(|n| n > control.limits.max_job_bytes)
                        {
                            fault = Some(Fault::Limits);
                            return Err(());
                        }
                        if let Err(error) =
                            control.charge(response_bound, &[], lease.map(Arc::as_ref))
                        {
                            fault = Some(error);
                            return Err(());
                        }
                        reserved = response_bound;
                        // Reserve the full reply bound before a content transaction can commit.
                        // A fixed upper bound avoids discovering response quota after a write.
                        let host = match checked_runtime(owner, control.host) {
                            Ok(host) => host,
                            Err(error) => {
                                owner_error = Some(error);
                                return Err(());
                            }
                        };
                        service_execution::dispatch_service_content(
                            host,
                            instance,
                            control,
                            cancel,
                            service,
                            history.map(|(_, validity)| validity),
                            request,
                        )
                    } else {
                        match router {
                            JobRouter::OperationHistory(grant) => {
                                match (instance, &control.authority, Request::decode(request)) {
                                    (Some(instance), Some(authority), Ok(parsed)) => {
                                        let host = match checked_runtime(owner, control.host) {
                                            Ok(host) => host,
                                            Err(error) => {
                                                owner_error = Some(error);
                                                return Err(());
                                            }
                                        };
                                        authority
                                            .with_execution_time(|now| {
                                                authority.binding.check_liveness(now)?;
                                                grant.read(host, instance, &parsed, now)
                                            })
                                            .map_err(|error| match error {
                                                io_execution::Error::Limit => RouterFault::Limit,
                                                _ => RouterFault::Denied,
                                            })
                                    }
                                    _ => Err(RouterFault::Denied),
                                }
                            }
                            JobRouter::ReadOnly => Err(RouterFault::Denied),
                            #[cfg(windows)]
                            JobRouter::Mutation(_) => Err(RouterFault::Denied),
                            JobRouter::Raw(router) => router.route(call, request),
                            JobRouter::Brokered(router) => {
                                match (instance, lease, Request::decode(request)) {
                                    (Some(instance), Some(lease), Ok(parsed)) => {
                                        match deferred::route(
                                            files,
                                            router.as_mut(),
                                            call,
                                            &parsed,
                                            owner,
                                            owner_receiver,
                                            instance,
                                            broker,
                                            control,
                                            lease,
                                            cancel,
                                            &mut reserved,
                                            http_guards,
                                            history.map(|(_, validity)| validity),
                                            service.and_then(|s| s.content.as_ref()),
                                        ) {
                                            Ok(reply) => reply,
                                            Err(error) => {
                                                owner_error = Some(error);
                                                return Err(());
                                            }
                                        }
                                    }
                                    _ => Err(RouterFault::Denied),
                                }
                            }
                        }
                    };
                    if !operation_read_only {
                        bytes += reserved;
                    }
                    if let Some(late) = delivery_fault(http_guards) {
                        fault = Some(late);
                        unknown = !operation_read_only;
                        return Err(());
                    }
                    let response = match routed {
                        Ok(response) => response,
                        Err(RouterFault::Denied) => {
                            fault = Some(Fault::InactiveConnection);
                            return Err(());
                        }
                        Err(RouterFault::Limit) => {
                            fault = Some(Fault::Limits);
                            return Err(());
                        }
                        Err(RouterFault::Unknown) => {
                            fault = Some(Fault::TaskProtocol);
                            unknown = !operation_read_only;
                            return Err(());
                        }
                    };
                    let response_charge = if reserved == 0 {
                        response.len() as u64
                    } else {
                        0
                    };
                    if (reserved != 0 && response.len() as u64 > reserved)
                        || response.is_empty()
                        || response.len() > MAX_FRAME_BYTES
                        || bytes
                            .checked_add(response_charge)
                            .is_none_or(|total| total > control.limits.max_job_bytes)
                    {
                        // The call already reached the router; the result cannot be
                        // delivered within quota, so the outcome needs reconciliation.
                        fault = Some(Fault::Limits);
                        unknown = !operation_read_only;
                        return Err(());
                    }
                    if let Err(error) = control.charge(response_charge, &[], lease.map(Arc::as_ref))
                    {
                        fault = Some(error);
                        unknown = !operation_read_only;
                        return Err(());
                    }
                    bytes += response_charge;
                    last_request = Some(request.to_vec());
                    last_response = Some(response.clone());
                    Ok(response)
                })();
                frame.resume(&token, response).expect("same pending call");
            }
            frame.finish()
        }
    };
    if let Some(error) = owner_error {
        return Err(error);
    }
    let host = checked_runtime(owner, control.host)?;
    if let Some(late) = delivery_fault(http_guards) {
        // A result that outlived its deadline or revocation is not a success.
        let mut report = cancelled_report(package, late);
        report.task.execution.host_calls = run.report.host_calls;
        report.task.execution.fuel_remaining = run.report.fuel_remaining;
        report.calls = calls;
        report.bytes = bytes;
        report.unknown = unknown || (!operation_read_only && calls > 0) || history.is_some();
        report.service_validity = history.map(|(_, validity)| validity.clone());
        return Ok(report);
    }
    let mut execution = run.report;
    if let Some(fault) = fault {
        execution.outcome = Err(fault);
    }
    let mut response = None;
    let mut http_response = None;
    let mut operation_response = None;
    let mut operation_frame = None;
    let mut service_response = None;
    let mut service_persistence = history.map(|_| ServicePersistenceStatus::Unknown);
    if let Some(service) = service {
        if execution.outcome == Ok(0) {
            match run.completion {
                Some(done) => {
                    let charged = bytes
                        .checked_add(done.len() as u64)
                        .filter(|next| *next <= control.limits.max_job_bytes)
                        .ok_or(Fault::Limits)
                        .and_then(|next| {
                            control.charge(done.len() as u64, &[], lease.map(Arc::as_ref))?;
                            bytes = next;
                            Ok(())
                        });
                    match charged {
                        Err(fault) => execution.outcome = Err(fault),
                        Ok(()) => match service::Response::decode(&service.request, &done) {
                            Ok(reply) => {
                                if let Some(history) = history {
                                    match service_history::finish(
                                        host.store_local_mut(),
                                        &history.0,
                                        &done,
                                    ) {
                                        Ok(()) => {
                                            service_persistence =
                                                Some(ServicePersistenceStatus::Completed);
                                            service_response = Some(reply);
                                        }
                                        Err(_) => {
                                            execution.outcome = Err(Fault::TaskProtocol);
                                            unknown = !operation_read_only;
                                        }
                                    }
                                } else {
                                    service_response = Some(reply);
                                }
                            }
                            Err(_) => execution.outcome = Err(Fault::TaskProtocol),
                        },
                    }
                }
                None => execution.outcome = Err(Fault::TaskProtocol),
            }
        }
        // Past an admitted side effect, an invalid/oversized final reply never
        // proves rollback and must not authorize an automatic replay.
        if execution.outcome != Ok(0) {
            unknown |= (!operation_read_only && calls > 0) || history.is_some();
            service_response = None;
        }
    } else if execution.outcome.is_ok() {
        match (run.completion, last_response, last_request) {
            (Some(done), Some(actual), Some(request)) if calls > 0 && done == actual => {
                let decoded = Request::decode(&request).and_then(|request| {
                    if operation_read_only
                        && matches!(request.action(), Action::QueryOperation { .. })
                    {
                        operation_response = Some(Response::decode_operation(&request, &actual)?);
                        operation_frame = Some(actual.clone());
                    } else if matches!(request.action(), Action::SubmitHttp(_)) {
                        http_response = Some(Response::decode_http(&request, &actual)?);
                    } else {
                        response = Some(Response::decode(&request, &actual)?);
                    }
                    Ok(())
                });
                if decoded.is_err() {
                    execution.outcome = Err(Fault::TaskProtocol);
                }
            }
            _ => execution.outcome = Err(Fault::TaskProtocol),
        }
    }
    Ok(JobReport {
        task: TaskReport {
            execution,
            response: None,
            output: None,
            failure: None,
        },
        response,
        #[cfg(windows)]
        mutation_response: None,
        #[cfg(windows)]
        mutation_frame: None,
        http_response,
        operation_response,
        operation_frame,
        operation_read_only,
        service_response,
        service_persistence,
        service_validity: history.map(|(_, validity)| validity.clone()),
        calls,
        bytes,
        cancelled: false,
        unknown,
    })
}
