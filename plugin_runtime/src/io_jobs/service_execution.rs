//! Claim durable service jobs, read prior outcomes and authorize content dispatch.
use super::*;

// Returns a claimed historical boundary, or a complete non-executing report.
#[allow(clippy::too_many_arguments)]
pub(super) fn prepare_service_history(
    package: &PreparedPackage,
    host: &mut HostRuntime,
    control: &Arc<Control>,
    cancel: &Cancellation,
    lease: Option<&Arc<IoJobLease>>,
    service: Option<&ServiceJob>,
    input_len: usize,
) -> Result<Option<(Record, service_history::Validity)>, Box<JobReport>> {
    let Some(service) = service else {
        return Ok(None);
    };
    let Some(persistence) = &service.persistence else {
        return Ok(None);
    };
    if persistence.read_only {
        return Err(Box::new(query_service_report(
            package,
            host,
            control,
            cancel,
            lease,
            service,
            persistence,
            input_len,
        )));
    }
    let begin = service_history::begin(
        host.store_local_mut(),
        &persistence.journal,
        &persistence.key,
        &service.request,
        package.package().digest(),
        || {
            if control
                .job_fault(cancel, Some(&service.grant), &[], service.content.as_ref())
                .is_some()
            {
                Err(morrow_core::Error::Invalid("service authority"))
            } else {
                Ok(())
            }
        },
    );
    let mut report = cancelled_report(package, Fault::TaskProtocol);
    report.cancelled = false;
    report.bytes = input_len as u64;
    match begin {
        Ok(service_history::Begin::Execute { record, validity }) => {
            if validity.arm(cancel).is_ok() {
                return Ok(Some((record, validity)));
            }
            report.unknown = true;
            report.service_validity = Some(validity);
            report.service_persistence = Some(ServicePersistenceStatus::Unknown);
        }
        Ok(service_history::Begin::Replay {
            reply,
            completion,
            validity,
        }) => {
            report.service_validity = Some(validity);
            let charge = completion.len() as u64;
            if report
                .bytes
                .checked_add(charge)
                .is_none_or(|n| n > control.limits.max_job_bytes)
                || control.charge(charge, &[], lease.map(Arc::as_ref)).is_err()
            {
                report.task.execution.outcome = Err(Fault::Limits);
                report.service_persistence = Some(ServicePersistenceStatus::Unavailable);
            } else {
                report.bytes += charge;
                report.task.execution.outcome = Ok(0);
                report.service_response = Some(reply);
                report.service_persistence = Some(ServicePersistenceStatus::Replayed);
            }
        }
        Ok(service_history::Begin::Unknown) => {
            report.unknown = true;
            report.service_persistence = Some(ServicePersistenceStatus::Unknown);
        }
        Ok(service_history::Begin::Expired) => {
            report.service_persistence = Some(ServicePersistenceStatus::Expired)
        }
        Err(io_execution::Error::Conflict) => {
            report.service_persistence = Some(ServicePersistenceStatus::Conflict)
        }
        Err(error) => {
            report.unknown = matches!(
                error,
                io_execution::Error::CommitUnknown | io_execution::Error::OutcomeUnknown
            );
            report.service_persistence = Some(ServicePersistenceStatus::Unavailable);
        }
    }
    Err(Box::new(report))
}
// This branch always returns a terminal report to the worker loop; it never
// returns a dispatch claim. Read-only status delivery shares the original guards.
#[allow(clippy::too_many_arguments)]
fn query_service_report(
    package: &PreparedPackage,
    host: &HostRuntime,
    control: &Arc<Control>,
    cancel: &Cancellation,
    lease: Option<&Arc<IoJobLease>>,
    service: &ServiceJob,
    persistence: &ServicePersistence,
    input_len: usize,
) -> JobReport {
    let query = service_history::query(
        host.store_local(),
        &persistence.journal,
        &persistence.key,
        &service.request,
        package.package().digest(),
        || {
            if control
                .job_fault(cancel, Some(&service.grant), &[], service.content.as_ref())
                .is_some()
            {
                Err(morrow_core::Error::Invalid("service query authority"))
            } else {
                Ok(())
            }
        },
    );
    let mut report = cancelled_report(package, Fault::TaskProtocol);
    report.cancelled = false;
    report.bytes = input_len as u64;
    report.task.execution.outcome = Ok(0);
    report.service_persistence = Some(match query {
        Ok(service_history::Query::Missing) => ServicePersistenceStatus::Missing,
        Ok(service_history::Query::Prepared { validity }) => {
            report.service_validity = Some(validity);
            ServicePersistenceStatus::Prepared
        }
        Ok(service_history::Query::Unknown { validity }) => {
            report.unknown = true;
            report.service_validity = Some(validity);
            ServicePersistenceStatus::Unknown
        }
        Ok(service_history::Query::Cancelled { validity }) => {
            report.service_validity = Some(validity);
            ServicePersistenceStatus::Cancelled
        }
        Ok(service_history::Query::Expired) => ServicePersistenceStatus::Expired,
        Ok(service_history::Query::Observed {
            reply,
            completion,
            validity,
        }) => {
            report.service_validity = Some(validity);
            let charge = completion.len() as u64;
            if report
                .bytes
                .checked_add(charge)
                .is_none_or(|n| n > control.limits.max_job_bytes)
                || control.charge(charge, &[], lease.map(Arc::as_ref)).is_err()
            {
                report.task.execution.outcome = Err(Fault::Limits);
                ServicePersistenceStatus::Unavailable
            } else {
                report.bytes += charge;
                report.service_response = Some(reply);
                ServicePersistenceStatus::Observed
            }
        }
        Err(io_execution::Error::Conflict) => ServicePersistenceStatus::Conflict,
        Err(_) => {
            report.task.execution.outcome = Err(Fault::TaskProtocol);
            ServicePersistenceStatus::Unavailable
        }
    });
    report
}
pub(super) fn service_job_fault(
    control: &Control,
    cancel: &Cancellation,
    service: Option<&ServiceJob>,
    http: &[crate::http_io::HttpCallGuard],
    validity: Option<&service_history::Validity>,
) -> Option<Fault> {
    control
        .job_fault(
            cancel,
            service.map(|s| &s.grant),
            http,
            service.and_then(|s| s.content.as_ref()),
        )
        .or_else(|| {
            validity
                .and_then(|v| v.check().err())
                .map(|error| match error {
                    io_execution::Error::Expired => Fault::Deadline,
                    _ => Fault::TaskProtocol,
                })
        })
}
#[allow(clippy::too_many_arguments)]
pub(super) fn dispatch_service_content(
    host: &mut HostRuntime,
    instance: Option<&ManagedInstance>,
    control: &Control,
    cancel: &Cancellation,
    service: Option<&ServiceJob>,
    validity: Option<&service_history::Validity>,
    request: &[u8],
) -> Result<Vec<u8>, RouterFault> {
    let instance = instance.ok_or(RouterFault::Denied)?;
    let service = service.ok_or(RouterFault::Denied)?;
    let access = service.content.as_ref().ok_or(RouterFault::Denied)?;
    let authority = control.authority.as_ref().ok_or(RouterFault::Denied)?;
    let mut clock = authority.clock.lock().map_err(|_| RouterFault::Denied)?;
    // Hold the original clock domain through dispatch. The guard must not sample
    // that clock again; all original Store boundaries supply their sampled time.
    host.dispatch_guarded(
        instance.connection(),
        request,
        &mut **clock,
        |command, now| {
            if cancel.fault().is_some() || control.revocation.is_revoked() {
                return Err(morrow_core::Error::Invalid("cancelled service content"));
            }
            authority
                .binding
                .check_liveness(now)
                .map_err(|_| morrow_core::Error::Invalid("inactive instance"))?;
            service
                .grant
                .check(now)
                .map_err(|_| morrow_core::Error::Invalid("inactive service"))?;
            if let Some(validity) = validity {
                validity
                    .check()
                    .map_err(|_| morrow_core::Error::Invalid("expired service request"))?;
            }
            access
                .check_command(command, now)
                .map_err(|_| morrow_core::Error::Invalid("denied service content"))
        },
    )
    .map_err(|_| RouterFault::Unknown)
}
