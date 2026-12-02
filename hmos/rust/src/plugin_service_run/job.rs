use std::{sync::Arc, time::{Duration, Instant}};

use morrow_core::{
    dispatch::{Connection, HostRuntime},
    io::Header,
    io_intent::Record,
    lifecycle::GrantKind,
    runtime::Command,
    service::{self, Invocation, Response},
    service_authority::proto::Publication,
    service_config::proto::ContentScope,
    service_record,
};
use morrow_network_listener::{Error, HttpRequest, RawHttpResponse, Result};
use tokio_util::sync::CancellationToken;

use super::{Active, HistoryError, Options, authority, history, outbound, with_owner};
use crate::{err, hex, pure_transform::{Runtime, ServiceImport}};

pub(crate) struct Incoming {
    pub(super) request: HttpRequest,
    pub(super) principal: String,
    pub(super) querying: bool,
    pub(super) cancel: CancellationToken,
    pub(super) deadline: Instant,
}

impl Incoming {
    pub(crate) fn check(&self) -> Result<()> {
        check_request(&self.cancel, self.deadline)
    }
}

fn check_request(cancel: &CancellationToken, deadline: Instant) -> Result<()> {
    if cancel.is_cancelled() { return Err(Error::Cancelled); }
    if Instant::now() >= deadline { return Err(Error::Timeout); }
    Ok(())
}

// Preserve Windows request identity, including stable order within repeated
// business headers, and reconstruct the invocation target for result queries.
fn invocation(
    input: HttpRequest, principal: &authority::Principal, publication: &Publication,
    service: &str, handler: &str, querying: bool, outbound: &outbound::Plan,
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
    headers.extend(outbound.headers());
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

pub(super) struct Context {
    pub(super) identity: [u8; 32],
    pub(super) live: Arc<authority::Live>,
    pub(super) cancel: CancellationToken,
    pub(super) deadline: Instant,
    validity: history::Validity,
}

impl Context {
    pub(super) fn authorize(&self) -> morrow_core::Result<()> {
        guard(&self.live, &self.cancel, self.deadline)?;
        self.validity.check().map_err(|_| morrow_core::Error::Invalid("service history expired"))
    }

    pub(super) fn check(&self) -> Result<()> {
        check_request(&self.cancel, self.deadline)?;
        self.authorize().map_err(|_| Error::Denied)
    }
}

struct Guest {
    context: Context,
    request: service::Request,
    boundary: Record,
    connection: Connection,
    scopes: Vec<ContentScope>,
    runtime: Arc<Runtime>,
    outbound: Arc<outbound::Plan>,
    options: Options,
}

enum Prepared {
    Reply(RawHttpResponse),
    Guest(Guest),
}

fn prepare(host: &mut HostRuntime, start: Instant, run: &mut Active, identity: [u8; 32], incoming: Incoming) -> Result<Prepared> {
    let Incoming { request, principal, querying, cancel, deadline } = incoming;
    let live = &run.live;
    let authorize = || guard(live, &cancel, deadline);
    authorize().map_err(|_| Error::Denied)?;
    let principal = run.principals.iter().find(|item| item.id == principal).ok_or(Error::Denied)?;
    let value = run.config.value();
    let (key, invocation) = invocation(request, principal, &run.publication, &value.service, &value.handler, querying, &run.outbound)?;
    let serial = service_record::call_id(run.journal.policy(), &key, &invocation).map_err(|_| Error::Invalid)?;
    let request = service::Request::encode(serial, &invocation).map_err(|_| Error::Invalid)?;
    if !run.meter.begin(request.bytes().len(), &run.options) {
        return Ok(Prepared::Reply(state(querying, "limit", 429, "Service quota exhausted")));
    }
    let digest = run.runtime.package().digest();
    if querying {
        let result = history::query(host.store_local(), &run.journal, &key, &request, digest, authorize);
        let reply = match result {
            Ok(history::Query::Observed { reply, validity }) => validity_result(&validity, true, reply),
            Ok(history::Query::Missing) => Ok(state(true, "missing", 404, "Service request not found")),
            Ok(history::Query::Prepared { .. }) => Ok(state(true, "prepared", 202, "Service request prepared; not dispatched")),
            Ok(history::Query::Unknown { .. }) => Ok(state(true, "unknown", 409, "Service outcome requires reconciliation")),
            Ok(history::Query::Cancelled { .. }) => Ok(state(true, "cancelled", 409, "Service request cancelled before dispatch")),
            Ok(history::Query::Expired) => Ok(state(true, "expired", 410, "Service request expired")),
            Err(error) => history_failure(error, true),
        };
        return reply.map(Prepared::Reply);
    }
    let (boundary, validity) = match history::begin(host.store_local_mut(), &run.journal, &key, &request, digest, authorize) {
        Ok(history::Begin::Execute { record, validity }) => (record, validity),
        Ok(history::Begin::Replay { reply, validity }) => return validity_result(&validity, false, reply).map(Prepared::Reply),
        Ok(history::Begin::Unknown) => return Ok(Prepared::Reply(state(false, "unknown", 409, "Service outcome requires reconciliation"))),
        Ok(history::Begin::Expired) => return Ok(Prepared::Reply(state(false, "expired", 410, "Service request expired"))),
        Err(error) => return history_failure(error, false).map(Prepared::Reply),
    };

    let context = Context { identity, live: run.live.clone(), cancel, deadline, validity };
    context.check()?;
    let mut connection = host.connect_package_approved(run.runtime.package(), &run.approved).map_err(|_| Error::Denied)?;
    let now = clock(start);
    let remaining = deadline.saturating_duration_since(Instant::now()).min(Duration::from_millis(run.options.timeout_ms));
    let expires = now.saturating_add(remaining.as_millis() as u64);
    if grant_scopes(host, &mut connection, &principal.scopes, now, expires).is_err() {
        let _ = host.disconnect(&connection);
        return Err(Error::Denied);
    }
    Ok(Prepared::Guest(Guest {
        context, request, boundary, connection, scopes: principal.scopes.clone(),
        runtime: run.runtime.clone(), outbound: run.outbound.clone(), options: run.options,
    }))
}

impl Guest {
    fn charge(&self, bytes: usize) -> crate::Result<usize> {
        with_owner(self.context.identity, || self.context.check(), |_, run, _| {
            if !run.meter.charge(bytes, &self.options) { return Err(Error::Limit); }
            Ok((self.options.max_bytes - run.meter.bytes) as usize)
        }).map_err(err)
    }

    fn command(&self, wire: &[u8]) -> crate::Result<Vec<u8>> {
        let command = Command::decode(wire).map_err(err)?;
        if !scoped(&command, &self.scopes) { return Err("PluginServiceCommandScope".into()); }
        with_owner(self.context.identity, || self.context.check(), |host, _, start| {
            host.dispatch_guarded(&self.connection, wire, || clock(start), |command, _| {
                self.context.authorize()?;
                if !scoped(command, &self.scopes) { return Err(morrow_core::Error::Invalid("service content scope")); }
                Ok(())
            }).map_err(|_| Error::Denied)
        }).map_err(err)
    }

    fn run(self, network: &tokio::runtime::Handle) -> Result<RawHttpResponse> {
        let mut calls = 0;
        let mut job_bytes = self.request.bytes().len();
        let completion = self.runtime.run_service(&self.request, &mut |kind, wire| {
            calls += 1;
            job_bytes = job_bytes.saturating_add(wire.len());
            if calls > self.options.max_calls || job_bytes > self.options.max_job_bytes { return Err("PluginServiceJobBudget".into()); }
            let remaining = self.charge(wire.len())?.min(self.options.max_job_bytes - job_bytes);
            let response = match kind {
                ServiceImport::Command => self.command(wire)?,
                ServiceImport::Http => self.outbound.call(&self.context, network, wire, remaining)?,
            };
            job_bytes = job_bytes.saturating_add(response.len());
            if response.len() > remaining { return Err("PluginServiceJobBudget".into()); }
            self.charge(response.len())?;
            Ok(response)
        });
        with_owner(self.context.identity, || Ok(()), |host, _, _| {
            let disconnected = host.disconnect(&self.connection);
            let completion = completion.map_err(|_| Error::Transport)?;
            disconnected.map_err(|_| Error::Transport)?;
            if job_bytes.saturating_add(completion.len()) > self.options.max_job_bytes { return Err(Error::Limit); }
            let reply = Response::decode(&self.request, &completion).map_err(|_| Error::Transport)?;
            // Retain the completion under the original owner even when delivery was revoked.
            history::finish(host.store_local_mut(), &self.boundary, &completion).map_err(|_| Error::Transport)?;
            guard(&self.context.live, &self.context.cancel, self.context.deadline).map_err(|_| Error::Denied)?;
            validity_result(&self.context.validity, false, reply)
        })
    }
}

pub(super) fn execute(identity: [u8; 32], incoming: Incoming, network: &tokio::runtime::Handle) -> Result<RawHttpResponse> {
    let cancel = incoming.cancel.clone();
    let deadline = incoming.deadline;
    let check = || check_request(&cancel, deadline);
    let prepared = with_owner(identity, check, |host, run, start| prepare(host, start, run, identity, incoming))?;
    let reply = match prepared {
        Prepared::Reply(reply) => reply,
        Prepared::Guest(guest) => guest.run(network)?,
    };
    with_owner(identity, check, |_, run, _| {
        run.live.check().map_err(|_| Error::Denied)?;
        let bytes = reply.headers.iter().fold(reply.body.len(), |sum, (name, value)| sum.saturating_add(name.len()).saturating_add(value.len()));
        if !run.meter.charge(bytes, &run.options) { return Ok(state(false, "limit", 429, "Service quota exhausted")); }
        Ok(reply)
    })
}
