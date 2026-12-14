//! Bounded job delivery and suppression after cancellation, expiry or revocation.
use super::*;

impl std::fmt::Debug for JobReport {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let mut debug = f.debug_struct("JobReport");
        debug.field("execution", &self.task.execution);
        debug.field("response_present", &self.response.is_some());
        debug.field("operation_response", &self.operation_response);
        #[cfg(windows)]
        debug.field(
            "mutation_response_present",
            &self.mutation_response.is_some(),
        );
        debug
            .field(
                "http_status",
                &self.http_response.as_ref().map(|r| r.http_status),
            )
            .field(
                "service_status",
                &self.service_response.as_ref().map(|r| r.status),
            )
            .field("service_persistence", &self.service_persistence)
            .field("calls", &self.calls)
            .field("bytes", &self.bytes)
            .field("cancelled", &self.cancelled)
            .field("unknown", &self.unknown)
            .finish()
    }
}
impl JobReport {
    /// Fresh historical-result retention check; this never restores live authority.
    pub fn service_retention_valid(&self) -> bool {
        self.service_validity
            .as_ref()
            .is_none_or(|validity| validity.check().is_ok())
    }
    /// Bytes a caller must be willing to read before the result is consumed.
    pub fn payload_bytes(&self) -> usize {
        self.service_response.as_ref().map_or(0, |r| {
            r.body.len()
                + r.headers
                    .iter()
                    .map(|h| h.name.len() + h.value.len())
                    .sum::<usize>()
        }) + self.http_response.as_ref().map_or(0, |r| {
            r.body.len()
                + r.headers
                    .iter()
                    .map(|h| h.name.len() + h.value.len())
                    .sum::<usize>()
        }) + self.response.as_ref().map_or(0, |r| r.payload.len())
            + {
                #[cfg(windows)]
                {
                    self.mutation_response
                        .as_ref()
                        .map_or(0, |r| r.operation_id.len())
                        + self.mutation_frame.as_ref().map_or(0, Vec::len)
                }
                #[cfg(not(windows))]
                {
                    0
                }
            }
            + self.operation_frame.as_ref().map_or(0, Vec::len)
            + self.task.output.as_ref().map_or(0, |o| o.bytes.len())
            + self.task.failure.as_ref().map_or(0, |f| f.message.len())
    }
}

pub(super) fn suppress(report: &mut JobReport, fault: Fault) {
    // Keep the first terminal delivery cause stable across later cleanup signals.
    if !report.cancelled {
        report.task.execution.outcome = Err(fault);
    }
    report.task.response = None;
    report.task.output = None;
    report.task.failure = None;
    report.response = None;
    #[cfg(windows)]
    {
        report.mutation_response = None;
        report.mutation_frame = None;
    }
    report.http_response = None;
    report.operation_response = None;
    report.operation_frame = None;
    report.service_response = None;
    report.service_persistence = None;
    report.cancelled = true;
    // A routed effect cannot be presumed rolled back when its delivery is suppressed.
    report.unknown |= !report.operation_read_only && report.calls > 0;
}

pub(super) fn cancelled_report(package: &PreparedPackage, fault: Fault) -> JobReport {
    JobReport {
        task: TaskReport {
            execution: Report {
                outcome: Err(fault),
                host_calls: 0,
                fuel_remaining: package.limits().fuel,
            },
            response: None,
            output: None,
            failure: None,
        },
        response: None,
        #[cfg(windows)]
        mutation_response: None,
        #[cfg(windows)]
        mutation_frame: None,
        http_response: None,
        operation_response: None,
        operation_frame: None,
        operation_read_only: false,
        service_response: None,
        service_persistence: None,
        service_validity: None,
        calls: 0,
        bytes: 0,
        cancelled: true,
        unknown: false,
    }
}
