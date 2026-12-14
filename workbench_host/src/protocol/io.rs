//! Map private native job state and HTTP messages to and from the wire.
use super::{Result, text, wire};

pub(super) fn io_error(
    value: std::result::Result<(), morrow_plugin_runtime::io_jobs::JobError>,
) -> u16 {
    use morrow_plugin_runtime::io_jobs::JobError::*;
    match value {
        Ok(()) => 0,
        Err(InvalidOptions) => 1,
        Err(Busy) => 2,
        Err(Closed) => 3,
        Err(Unavailable) => 4,
        Err(Consumed) => 5,
        Err(ReadBound) => 6,
        Err(Limit) => 7,
        Err(Spawn) => 8,
        Err(Disconnect) => 9,
    }
}
pub(super) fn io_state_reply(
    value: &crate::io_tasks::Snapshot,
    submission: Option<[u8; 32]>,
    mut out: wire::io_state::Builder<'_>,
) {
    use crate::io_tasks::StoragePhase;
    use morrow_plugin_runtime::io_jobs::Poll;
    if let Some(key) = value.key {
        out.set_key(key.as_bytes());
    }
    if let Some(submission) = submission {
        out.set_submission(&submission);
    }
    out.set_storage(match value.storage {
        StoragePhase::Local => 0,
        StoragePhase::Running => 1,
        StoragePhase::Stopping => 2,
        StoragePhase::Reclaimed => 3,
        StoragePhase::RecoveryRequired => 4,
        StoragePhase::Unavailable => 5,
    });
    out.set_delivery(match value.delivery {
        None => 0,
        Some(Poll::Pending) => 1,
        Some(Poll::Ready) => 2,
        Some(Poll::Consumed) => 3,
        Some(Poll::Unavailable) => 4,
    });
    if let Some(exit) = value.exit {
        out.set_has_exit(true);
        out.set_execution(io_error(exit.execution));
        out.set_disconnect(io_error(exit.disconnect));
        out.set_maintenance(io_error(exit.maintenance));
    }
}
pub(super) fn io_result_reply(
    value: &morrow_plugin_runtime::io_jobs::JobReport,
    mut out: wire::io_result::Builder<'_>,
) -> Result<()> {
    use morrow_plugin_runtime::Fault;
    out.set_present(true);
    out.set_cancelled(value.cancelled);
    out.set_unknown(value.unknown);
    out.set_calls(value.calls);
    out.set_charged_bytes(value.bytes);
    match &value.task.execution.outcome {
        Ok(code) => out.set_exit_code(*code),
        Err(fault) => out.set_execution_fault(match fault {
            Fault::TaskProtocol => 1,
            Fault::Deadline => 2,
            Fault::PackageBinding => 3,
            Fault::InactiveConnection => 4,
            Fault::InvalidModule => 5,
            Fault::UnsupportedAbi => 6,
            Fault::Limits => 7,
            Fault::Cancelled => 8,
            Fault::Trap => 9,
        }),
    }
    if let Some(http) = &value.http_response {
        http_outcome_reply(http, out)?;
    }
    Ok(())
}

pub(super) fn http_outcome_reply(
    http: &morrow_core::io::HttpOutcome,
    mut out: wire::io_result::Builder<'_>,
) -> Result<()> {
    out.set_has_http(true);
    out.set_status(http.status as u16);
    out.set_http_status(http.http_status);
    out.set_body(&http.body);
    let mut headers = out.init_headers(http.headers.len().try_into()?);
    for (i, h) in http.headers.iter().enumerate() {
        let mut item = headers.reborrow().get(i as u32);
        item.set_name(h.name.as_str());
        item.set_value(&h.value);
    }
    Ok(())
}

pub(super) fn http_start_request(
    r: wire::request::Reader<'_>,
) -> Result<crate::http_tasks::HttpStart> {
    let h = r.get_http_start()?;
    let headers = h.get_headers()?;
    if headers.len() > 64 {
        return Err("HTTP header count".into());
    }
    Ok(crate::http_tasks::HttpStart {
        submission: h.get_submission()?.try_into()?,
        endpoint: h.get_endpoint()?.try_into()?,
        endpoint_revision: h.get_endpoint_revision(),
        package_digest: h.get_package_digest()?.try_into()?,
        registry_revision: h.get_registry_revision(),
        method: text(h.get_method())?,
        target: text(h.get_target())?,
        headers: headers
            .iter()
            .map(|v| {
                Ok(morrow_core::io::Header {
                    name: text(v.get_name())?,
                    value: v.get_value()?.to_vec(),
                })
            })
            .collect::<Result<_>>()?,
        body: h.get_body()?.to_vec(),
        timeout_ms: u64::from(h.get_timeout_ms()),
    })
}
