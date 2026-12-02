use std::time::{Duration, Instant};

use morrow_core::{
    dispatch::{Connection, HostRuntime},
    io::Header,
    lifecycle::GrantKind,
    runtime::Command,
    service::{self, Invocation, Response},
    service_authority::proto::Publication,
    service_config::proto::ContentScope,
    service_record,
};
use morrow_network_listener::{Error, HttpRequest, RawHttpResponse, Result};
use tokio_util::sync::CancellationToken;

use super::{Active, HistoryError, authority, history};
use crate::{err, hex};

pub(crate) struct Incoming {
    pub(super) request: HttpRequest,
    pub(super) principal: String,
    pub(super) querying: bool,
    pub(super) cancel: CancellationToken,
    pub(super) deadline: Instant,
}

impl Incoming {
    pub(crate) fn check(&self) -> Result<()> {
        if self.cancel.is_cancelled() { return Err(Error::Cancelled); }
        if Instant::now() >= self.deadline { return Err(Error::Timeout); }
        Ok(())
    }
}

// Preserve Windows request identity, including stable order within repeated
// business headers, and reconstruct the invocation target for result queries.
fn invocation(
    input: HttpRequest, principal: &authority::Principal, publication: &Publication,
    service: &str, handler: &str, querying: bool,
) -> Result<(String, Invocation)> {
    let mut keys = input.headers.iter().filter(|(name, _)| name.eq_ignore_ascii_case("idempotency-key"));
    let key = keys.next().ok_or(Error::Invalid)?.1.clone();
    if keys.next().is_some() { return Err(Error::Invalid); }
    let nominated: Vec<_> = input.headers.iter().filter(|(name, _)| name.eq_ignore_ascii_case("connection"))
        .flat_map(|(_, value)| value.split(',').map(|part| part.trim().to_ascii_lowercase())).collect();
    if nominated.iter().any(|name| name == "idempotency-key") { return Err(Error::Invalid); }
    let mut headers: Vec<_> = input.headers.into_iter().filter_map(|(name, value)| {
        let name = name.to_ascii_lowercase();
        if nominated.contains(&name) || name.starts_with("proxy-") || matches!(name.as_str(),
            "morrow-content-scope" | "morrow-outbound-scope" | "morrow-service-resources-v1"
            | "authorization" | "cookie" | "host" | "idempotency-key" | "content-length" | "transfer-encoding"
            | "connection" | "keep-alive" | "upgrade" | "te" | "trailer" | "expect")
        { return None; }
        Some(Header { name, value: value.into_bytes() })
    }).collect();
    headers.push(Header {
        name: "morrow-content-scope".into(),
        value: hex(&authority::scope_digest(&principal.scopes)).into_bytes(),
    });
    headers.sort_by(|a, b| a.name.cmp(&b.name));
    let target = if querying {
        match input.target.split_once('?') {
            Some((_, query)) => format!("{}?{query}", publication.path),
            None => publication.path.clone(),
        }
    } else { input.target };
    Ok((key, Invocation {
        service: service.into(), handler: handler.into(), principal: principal.id.clone(),
        method: input.method, target, headers, body: input.body,
    }))
}

fn state(querying: bool, label: &str, status: u16, body: &str) -> RawHttpResponse {
    let mut headers = vec![("content-type".into(), b"text/plain; charset=utf-8".to_vec())];
    if querying { headers.push(("morrow-service-state".into(), label.as_bytes().to_vec())); }
    RawHttpResponse { status, headers, body: body.as_bytes().to_vec() }
}

fn raw(reply: service::Reply) -> RawHttpResponse {
    RawHttpResponse { status: reply.status, headers: reply.headers.into_iter().map(|h| (h.name, h.value)).collect(), body: reply.body }
}

fn history_failure(error: HistoryError, querying: bool) -> Result<RawHttpResponse> {
    match error {
        HistoryError::Conflict => Ok(state(querying, "conflict", 409, "Idempotency key conflict")),
        HistoryError::Cancelled => Ok(state(querying, "cancelled", 409, "Service request cancelled before dispatch")),
        HistoryError::Denied => Err(Error::Denied),
        HistoryError::Invalid => Err(Error::Invalid),
        HistoryError::Limit => Ok(state(querying, "limit", 429, "Service quota exhausted")),
        _ => Err(Error::Transport),
    }
}

fn clock(start: Instant) -> u64 { (start.elapsed().as_millis() as u64).saturating_add(1) }

fn grant_scopes(
    host: &mut HostRuntime, connection: &mut Connection, scopes: &[ContentScope], now: u64, expires: u64,
) -> crate::Result<()> {
    for scope in scopes {
        let kind = authority::grant_kind(scope.kind)?;
        if kind == GrantKind::ReadAttachment {
            host.grant_attachment(connection, &scope.card_id, &scope.attachment_id, expires, now).map_err(err)?;
        } else {
            host.grant(connection, kind, &scope.card_id, expires, now).map_err(err)?;
        }
    }
    Ok(())
}

fn command_scope(command: &Command) -> (i32, &str) {
    match command {
        Command::Rename(_) => (1, ""),
        Command::ReadSummary { .. } => (2, ""),
        Command::QueryOperation { .. } => (3, ""),
        Command::ReadAttachment(value) => (4, &value.attachment_id),
        Command::CreateContent(_) => (5, ""),
        Command::EditContent(_) => (6, ""),
        Command::ReadContent(_) => (7, ""),
    }
}

fn scoped(command: &Command, scopes: &[ContentScope]) -> bool {
    let (kind, attachment) = command_scope(command);
    !command.card_id().starts_with("morrow-host-") && !command.request_id().starts_with("morrow-host-")
        && scopes.iter().any(|scope| scope.kind == kind && scope.card_id == command.card_id() && scope.attachment_id == attachment)
}

fn guard(
    live: &authority::Live, cancel: &CancellationToken, deadline: Instant,
) -> morrow_core::Result<()> {
    if cancel.is_cancelled() || Instant::now() >= deadline {
        return Err(morrow_core::Error::Invalid("service request closed"));
    }
    live.check()
}

fn validity_result(
    validity: &history::Validity, querying: bool, reply: service::Reply,
) -> Result<RawHttpResponse> {
    match validity.check() {
        Ok(()) => Ok(raw(reply)),
        Err(HistoryError::Expired) => Ok(state(querying, "expired", 410, "Service request expired")),
        Err(error) => history_failure(error, querying),
    }
}

pub(super) fn execute(host: &mut HostRuntime, start: Instant, run: &mut Active, incoming: Incoming) -> Result<RawHttpResponse> {
    let Incoming { request, principal, querying, cancel, deadline } = incoming;
    let live = &run.live;
    let authorize = || guard(live, &cancel, deadline);
    authorize().map_err(|_| Error::Denied)?;
    let principal = run.principals.iter().find(|item| item.id == principal).ok_or(Error::Denied)?;
    let value = run.config.value();
    let (key, invocation) = invocation(request, principal, &run.publication, &value.service, &value.handler, querying)?;
    let serial = service_record::call_id(run.journal.policy(), &key, &invocation).map_err(|_| Error::Invalid)?;
    let request = service::Request::encode(serial, &invocation).map_err(|_| Error::Invalid)?;
    if !run.meter.begin(request.bytes().len(), &run.options) {
        return Ok(state(querying, "limit", 429, "Service quota exhausted"));
    }
    let digest = run.runtime.package().digest();
    if querying {
        let result = history::query(host.store_local(), &run.journal, &key, &request, digest, authorize);
        return match result {
            Ok(history::Query::Observed { reply, validity }) => validity_result(&validity, true, reply),
            Ok(history::Query::Missing) => Ok(state(true, "missing", 404, "Service request not found")),
            Ok(history::Query::Prepared { .. }) => Ok(state(true, "prepared", 202, "Service request prepared; not dispatched")),
            Ok(history::Query::Unknown { .. }) => Ok(state(true, "unknown", 409, "Service outcome requires reconciliation")),
            Ok(history::Query::Cancelled { .. }) => Ok(state(true, "cancelled", 409, "Service request cancelled before dispatch")),
            Ok(history::Query::Expired) => Ok(state(true, "expired", 410, "Service request expired")),
            Err(error) => history_failure(error, true),
        };
    }
    let (boundary, validity) = match history::begin(host.store_local_mut(), &run.journal, &key, &request, digest, authorize) {
        Ok(history::Begin::Execute { record, validity }) => (record, validity),
        Ok(history::Begin::Replay { reply, validity }) => return validity_result(&validity, false, reply),
        Ok(history::Begin::Unknown) => return Ok(state(false, "unknown", 409, "Service outcome requires reconciliation")),
        Ok(history::Begin::Expired) => return Ok(state(false, "expired", 410, "Service request expired")),
        Err(error) => return history_failure(error, false),
    };

    let connection = host.connect_package_approved(run.runtime.package(), &run.approved).map_err(|_| Error::Denied)?;
    let mut connection = connection;
    let now = clock(start);
    let remaining = deadline.saturating_duration_since(Instant::now()).min(Duration::from_millis(run.options.timeout_ms));
    let expires = now.saturating_add(remaining.as_millis() as u64);
    let execution = (|| -> crate::Result<Vec<u8>> {
        authorize().map_err(err)?;
        validity.check().map_err(|_| "PluginServiceHistoryExpired")?;
        grant_scopes(host, &mut connection, &principal.scopes, now, expires)?;
        let mut calls = 0;
        let mut job_bytes = request.bytes().len();
        let completion = run.runtime.run_service(&request, &mut |wire| {
            calls += 1;
            if calls > run.options.max_calls || !run.meter.charge(wire.len(), &run.options) {
                return Err("PluginServiceJobBudget".into());
            }
            job_bytes = job_bytes.saturating_add(wire.len());
            if job_bytes > run.options.max_job_bytes { return Err("PluginServiceJobBudget".into()); }
            let command = Command::decode(wire).map_err(err)?;
            if !scoped(&command, &principal.scopes) { return Err("PluginServiceCommandScope".into()); }
            let response = host.dispatch_guarded(&connection, wire, || clock(start), |command, _| {
                authorize()?;
                validity.check().map_err(|_| morrow_core::Error::Invalid("service history expired"))?;
                if !scoped(command, &principal.scopes) {
                    return Err(morrow_core::Error::Invalid("service content scope"));
                }
                Ok(())
            }).map_err(err)?;
            job_bytes = job_bytes.saturating_add(response.len());
            if job_bytes > run.options.max_job_bytes || !run.meter.charge(response.len(), &run.options) {
                return Err("PluginServiceJobBudget".into());
            }
            Ok(response)
        })?;
        if job_bytes.saturating_add(completion.len()) > run.options.max_job_bytes {
            return Err("PluginServiceJobBudget".into());
        }
        Ok(completion)
    })();
    let disconnected = host.disconnect(&connection);
    let completion = execution.map_err(|_| Error::Transport)?;
    disconnected.map_err(|_| Error::Transport)?;
    let reply = Response::decode(&request, &completion).map_err(|_| Error::Transport)?;
    // Preserve actual completion even if authorization was revoked before delivery.
    history::finish(host.store_local_mut(), &boundary, &completion).map_err(|_| Error::Transport)?;
    authorize().map_err(|_| Error::Denied)?;
    validity_result(&validity, false, reply)
}
