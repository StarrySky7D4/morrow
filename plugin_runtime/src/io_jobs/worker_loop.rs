//! Serialize owner commands and guest work and publish results to charged slots.
use super::*;

pub(super) fn execute<O: HostOwner>(
    session: &Session,
    owner: &mut O,
    receiver: &Receiver<Message>,
    owner_receiver: &Receiver<owner_commands::Command<O>>,
    control: &Arc<Control>,
) -> Result<(), JobError> {
    let package = session.package();
    let broker = Broker::new();
    let mut files = owner_commands::FileResources::default();
    loop {
        files.reap_cancelled();
        #[cfg(windows)]
        if owner_commands::directories::native_close_unknown(control) {
            return Err(JobError::Unavailable);
        }
        {
            let mut state = control.lock();
            if control.fault(&Cancellation::default()).is_some()
                && matches!(state.phase, Phase::Running | Phase::Draining)
            {
                state.phase = Phase::Stopping;
            }
            if state.phase != Phase::Running {
                owner_commands::clear_sensitive(&mut state);
            }
            for slot in state.jobs.values_mut() {
                control.refresh(slot);
            }
            let idle = state.jobs.values().all(|slot| slot.report.is_some());
            let finished = match state.phase {
                Phase::Running => false,
                // Gentle draining preserves a valid Ready result until consumed,
                // dropped or expired; then disconnection cannot discard success.
                Phase::Draining => {
                    state.pending_service_updates == 0
                        && idle
                        && state.jobs.values().all(|slot| {
                            slot.report.as_ref().is_some_and(|report| report.cancelled)
                                || control.fault(&slot.cancel).is_some()
                        })
                }
                Phase::Stopping | Phase::Stopped | Phase::Failed => idle,
            };
            if finished {
                if state.phase == Phase::Draining {
                    // Seal the same lock used by withdrawal admission before leaving the loop.
                    state.phase = Phase::Stopping;
                }
                break;
            }
        }
        // One reserved host command per iteration still leaves the guest lane
        // a turn. Synchronous handlers/routers cannot be preempted by this lane.
        if let Ok(command) = owner_receiver.try_recv() {
            command.execute(owner, control, session.instance(), &mut files)?;
        }
        let message = match receiver.recv_timeout(Duration::from_millis(10)) {
            Ok(message) => message,
            Err(RecvTimeoutError::Timeout) => continue,
            Err(RecvTimeoutError::Disconnected) => break,
        };
        let job = match message {
            Message::Job(job) => job,
            Message::Wake => continue,
            Message::ServiceUpdate(update, reply) => {
                if let Err(error) = owner.prepare_io() {
                    // No Store mutation was attempted; a missing acknowledgement
                    // remains unavailable and must not prompt automatic replay.
                    drop(reply);
                    return Err(error);
                }
                let host = checked_runtime(owner, control.host)?;
                let result = match *update {
                    ServiceUpdate::Configuration {
                        value,
                        expected_revision,
                    } => host
                        .store_local_mut()
                        .save_service_config_local(&value, expected_revision),
                    ServiceUpdate::Authority {
                        value,
                        expected_revision,
                    } => host
                        .store_local_mut()
                        .save_service_authority_local(&value, expected_revision),
                    ServiceUpdate::Outbound {
                        value,
                        expected_revision,
                    } => host
                        .store_local_mut()
                        .save_outbound_authority_local(&value, expected_revision),
                };
                control.lock().pending_service_updates -= 1;
                let _ = reply.try_send(result);
                continue;
            }
        };
        let Job {
            serial,
            cancel,
            input,
            mut router,
            lease,
            service,
        } = job;
        let operation_history = router.operation_history();
        let mut http_guards = Vec::new();
        let mut report = match control
            .job_fault(
                &cancel,
                service.as_ref().map(|s| &s.grant),
                &[],
                service.as_ref().and_then(|s| s.content.as_ref()),
            )
            .or_else(|| control.operation_fault(operation_history.as_ref()))
        {
            Some(fault) => {
                let mut report = cancelled_report(package, fault);
                report.bytes = input.len() as u64;
                report
            }
            None => {
                if !matches!(router, JobRouter::ReadOnly | JobRouter::OperationHistory(_))
                    && !service.as_ref().is_some_and(|service| {
                        service.persistence.as_ref().is_some_and(|p| p.read_only)
                    })
                {
                    owner.prepare_io()?;
                }
                let host = checked_runtime(owner, control.host)?;
                match service_execution::prepare_service_history(
                    package,
                    host,
                    control,
                    &cancel,
                    lease.as_ref(),
                    service.as_deref(),
                    input.len(),
                ) {
                    Err(report) => *report,
                    Ok(history) => match &mut router {
                        #[cfg(windows)]
                        JobRouter::Mutation(mutation) => mutation_frame::run_mutation_job(
                            &mut files,
                            package,
                            &input,
                            &cancel,
                            control,
                            mutation,
                            lease.as_ref(),
                            owner,
                            session.instance(),
                        )?,
                        router => execution::run_job(
                            &mut files,
                            package,
                            &input,
                            &cancel,
                            control,
                            router,
                            lease.as_ref(),
                            owner,
                            owner_receiver,
                            session.instance(),
                            &broker,
                            &mut http_guards,
                            service.as_deref(),
                            history.as_ref(),
                        )?,
                    },
                }
            }
        };
        report.operation_read_only = operation_history.is_some();
        if let Some(fault) = control
            .job_fault(
                &cancel,
                service.as_ref().map(|s| &s.grant),
                &http_guards,
                service.as_ref().and_then(|s| s.content.as_ref()),
            )
            .or_else(|| control.operation_fault(operation_history.as_ref()))
        {
            suppress(&mut report, fault);
        }
        // Computation is over. Only the controlled slot owns the job lease when
        // Ready becomes visible, so successful read/drop immediately frees it.
        drop(lease);
        let mut state = control.lock();
        if let Some(slot) = state.jobs.get_mut(&serial) {
            if slot.abandoned {
                state.jobs.remove(&serial);
            } else {
                slot.http_guards = http_guards;
                slot.report = Some(report);
                control.refresh(slot);
            }
        }
    }
    Ok(())
}
