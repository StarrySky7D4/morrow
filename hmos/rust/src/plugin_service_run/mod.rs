//! Explicit finite service runs against the existing serialized Store owner.
mod authority;
mod history;
mod job;
mod outbound;
mod tls_validity;
mod vault;
#[cfg(test)]
mod tests;

use std::{
    collections::BTreeSet,
    io::Read,
    net::SocketAddr,
    sync::{Arc, Mutex, MutexGuard, TryLockError},
    thread::JoinHandle,
    time::{Duration, Instant},
};

use morrow_core::{
    dispatch::HostRuntime,
    lifecycle::GrantKind,
    plugin_package::{Package, io::{self, IoCapability}, registry::Registry},
    service_authority::proto::Publication,
    service_config::Config,
};
use morrow_network_listener::{
    Error as NetworkError, Limits,
    server::{AuthorizedHandler, AuthorizedRoute, Node, Principal as HttpPrincipal, TlsIdentity},
};
use serde::Deserialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

use crate::{Result, draft_bridge::number, err, hex, plugin_endpoints::{fixed_digest, now_ms}, pure_transform::Runtime};
use tls_validity::TlsValidity;

use job::Incoming;

type HistoryResult<T> = std::result::Result<T, HistoryError>;
#[derive(Debug)]
enum HistoryError {
    Clock, Closed, Conflict, Denied, EvidenceUnavailable, Expired, Integrity, Invalid, Limit, NotFound, Cancelled,
}

fn storage(error: morrow_core::Error) -> HistoryError {
    use morrow_core::Error::*;
    match error {
        RevisionConflict | OperationConflict => HistoryError::Conflict,
        Limit | StorageFull | ArchiveCapacity | EventCapacity => HistoryError::Limit,
        NotFound => HistoryError::NotFound,
        EvidenceUnavailable => HistoryError::EvidenceUnavailable,
        Integrity => HistoryError::Integrity,
        Invalid(_) => HistoryError::Invalid,
        _ => HistoryError::Closed,
    }
}

const MAX_SUBMISSIONS: usize = 512;
const REQUIRED: [IoCapability; 2] = [IoCapability::HttpListen, IoCapability::HttpPublish];

pub(crate) fn supports(package: &Package) -> bool {
    !crate::plugin_service::handlers(package).is_empty() && package.manifest().guest_abi_version == 2
        && package.manifest().dependencies.is_empty() && package.manifest().transform_handlers.is_empty()
        && package.io_declaration().and_then(|io| io.service_run.as_ref()).and_then(|profile| profile.budget.as_ref()).is_some()
}

pub(crate) fn endpoint_limit(package: &Package) -> usize { outbound::selection_limit(package) }

#[derive(Default, Deserialize)]
#[serde(default, rename_all = "camelCase", deny_unknown_fields)]
pub(crate) struct Request {
    submission: String,
    config_id: String,
    config_digest: String,
    config_revision: String,
    publication: String,
    publication_revision: String,
    package_id: String,
    package_digest: String,
    registry_revision: String,
    tls_identity: String,
    protected_tls: Option<vault::Choice>,
    tls_admin: Option<vault::Admin>,
    outbound: Vec<outbound::Selected>,
    options: Option<Options>,
}

#[derive(Clone, Copy, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Options {
    lifetime_ms: u64,
    max_jobs: u64,
    max_bytes: u64,
    max_calls: u32,
    max_job_bytes: usize,
    max_total_bytes: u64,
    max_request_bytes: usize,
    max_response_bytes: usize,
    max_header_bytes: usize,
    max_concurrent: usize,
    timeout_ms: u64,
}

impl Options {
    fn validate(self, package: &Package) -> Result<Limits> {
        let declaration = package.io_declaration().ok_or("PluginServiceRunProfileMissing")?;
        let profile = declaration.service_run.as_ref().ok_or("PluginServiceRunProfileMissing")?;
        let run_budget = profile.budget.as_ref().ok_or("PluginServiceRunProfileMissing")?;
        let job_budget = declaration.budget.as_ref().ok_or("PluginServiceRunProfileMissing")?;
        let manifest = package.manifest().budget.as_ref().ok_or("PluginServiceRunProfileMissing")?;
        let limits = Limits {
            max_request_bytes: self.max_request_bytes, max_response_bytes: self.max_response_bytes,
            max_header_bytes: self.max_header_bytes, max_concurrent: self.max_concurrent,
            timeout: Duration::from_millis(self.timeout_ms),
        };
        limits.validate().map_err(err)?;
        if self.lifetime_ms == 0 || self.lifetime_ms > profile.max_duration_ms.min(io::MAX_SERVICE_RUN_DURATION_MS)
            || self.timeout_ms == 0 || self.timeout_ms > job_budget.max_duration_ms.min(self.lifetime_ms)
            || self.max_jobs == 0 || self.max_jobs > run_budget.max_jobs
            || self.max_bytes == 0 || self.max_bytes > run_budget.max_bytes
            || self.max_calls == 0 || self.max_calls > manifest.host_calls
            || self.max_job_bytes == 0 || self.max_job_bytes as u64 > job_budget.max_job_bytes.min(self.max_total_bytes)
            || self.max_total_bytes == 0 || self.max_total_bytes > job_budget.max_bytes
            || self.max_concurrent > job_budget.max_jobs as usize
            || self.max_request_bytes > morrow_core::service::MAX_BODY_BYTES
            || self.max_response_bytes > morrow_core::service::MAX_BODY_BYTES
        {
            return Err("PluginServiceRunLimitsInvalid".into());
        }
        Ok(limits)
    }
}

#[derive(Default)]
struct Meter { jobs: u64, bytes: u64 }

impl Meter {
    fn charge(&mut self, bytes: usize, options: &Options) -> bool {
        let next = self.bytes.saturating_add(bytes as u64);
        if next > options.max_bytes { return false; }
        self.bytes = next;
        true
    }

    fn begin(&mut self, bytes: usize, options: &Options) -> bool {
        if self.jobs >= options.max_jobs || bytes > options.max_job_bytes || !self.charge(bytes, options) {
            return false;
        }
        self.jobs += 1;
        true
    }
}

struct Certificate {
    pem: Vec<u8>,
    fingerprint: String,
    validity: TlsValidity,
}

struct Identity {
    tls: TlsIdentity,
    fingerprint: String,
    validity: TlsValidity,
    key_pem: Zeroizing<Vec<u8>>,
}

#[derive(Default)]
pub(crate) struct Session {
    active: Option<Active>,
    seen: BTreeSet<[u8; 32]>,
    certificate: Option<Certificate>,
    identity: Option<Identity>,
}

struct Active {
    native_identity: [u8; 32],
    submission: [u8; 32],
    config: Config,
    publication: Publication,
    principals: Vec<authority::Principal>,
    runtime: Arc<Runtime>,
    outbound: Arc<outbound::Plan>,
    protected_tls: Option<Value>,
    approved: BTreeSet<GrantKind>,
    journal: history::ServiceJournal,
    options: Options,
    live: Arc<authority::Live>,
    progress: Arc<Mutex<Progress>>,
    worker: JoinHandle<()>,
    meter: Meter,
}

#[derive(Default)]
struct Progress {
    address: Option<SocketAddr>,
    fault: Option<&'static str>,
}

impl Drop for Active {
    fn drop(&mut self) { self.live.stop.cancel(); }
}

impl Active {
    fn view(&self) -> Value {
        let progress = self.progress.lock().unwrap_or_else(|error| error.into_inner());
        let phase = if self.worker.is_finished() { "exited" }
            else if self.live.stop.is_cancelled() { "stopping" }
            else if progress.address.is_some() { "running" } else { "starting" };
        json!({
            "phase": phase, "submission": hex(&self.submission),
            "address": progress.address.map(|address| address.to_string()),
            "fault": progress.fault, "service": self.config.value().service,
            "jobs": self.meter.jobs, "bytes": self.meter.bytes,
            "outbound": self.outbound.view(),
            "protectedTls": self.protected_tls,
        })
    }
}

impl Session {
    pub(crate) fn occupied(&self) -> bool { self.active.is_some() }

    pub(crate) fn stop_for(&self, package_id: &str) {
        if let Some(run) = &self.active
            && run.runtime.package().manifest().package_id == package_id
        {
            run.live.stop.cancel();
        }
    }

    pub(crate) fn update_approvals(&self, package_id: &str, approved: &BTreeSet<IoCapability>) {
        if let Some(run) = &self.active
            && run.runtime.package().manifest().package_id == package_id
            && (!REQUIRED.iter().all(|cap| approved.contains(cap)) || !run.outbound.allows(approved))
        {
            run.live.stop.cancel();
        }
    }

    pub(crate) fn handle(
        &mut self, host: &mut HostRuntime, registry: &Registry, action: &str, request: Request, other: bool,
        effect: &mut &'static str,
    ) -> Result<Value> {
        match action {
            "plugin_service_run_tls_list" => {
                return vault::page(host.store_local_mut(), request.tls_admin.ok_or("PluginServiceTlsRequestRequired")?);
            }
            "plugin_service_run_tls_save" => {
                return self.save_tls(host, request, effect);
            }
            "plugin_service_run_tls_disable" => {
                return vault::disable(host.store_local_mut(), request.tls_admin.ok_or("PluginServiceTlsRequestRequired")?, effect);
            }
            _ => {}
        }
        if action == "plugin_service_run_start" {
            if other { return Err("PluginIoOtherSession".into()); }
            return self.start(host, registry, request);
        }
        if action == "plugin_service_run_clear_tls" {
            self.certificate = None;
            self.identity = None;
            return Ok(self.view(other));
        }
        if action == "plugin_service_run_suspend" {
            if let Some(run) = &self.active { run.live.stop.cancel(); }
            return Ok(self.view(other));
        }
        if action == "plugin_service_run_status" && request.submission.is_empty() {
            return Ok(self.view(other));
        }
        let submission = fixed_digest(&request.submission)?;
        let active = self.active.as_ref().filter(|run| run.submission == submission).ok_or("PluginServiceRunChanged")?;
        match action {
            "plugin_service_run_status" => {}
            "plugin_service_run_stop" => { active.live.stop.cancel(); }
            "plugin_service_run_ack" if active.worker.is_finished() => {
                // The completed supervisor has already closed its socket and blocking jobs.
                self.active.take();
            }
            "plugin_service_run_ack" => return Err("PluginServiceRunStopping".into()),
            _ => return Err("UnknownPluginAction".into()),
        }
        Ok(self.view(other))
    }

    fn view(&self, other: bool) -> Value {
        json!({
            "run": self.active.as_ref().map(Active::view),
            "otherSession": other,
            "certificate": self.certificate.as_ref().map(|c| c.fingerprint.as_str()),
            "tlsIdentity": self.identity.as_ref().map(|i| i.fingerprint.as_str()),
        })
    }

    fn save_tls(&mut self, host: &mut HostRuntime, request: Request, effect: &mut &'static str) -> Result<Value> {
        if self.occupied() { return Err("PluginServiceRunActive".into()); }
        let cert = self.certificate.as_ref().filter(|cert| cert.fingerprint == request.tls_identity)
            .ok_or("PluginServiceTlsSelectionChanged")?;
        let identity = self.identity.as_ref().filter(|identity| identity.fingerprint == cert.fingerprint)
            .ok_or("PluginServiceTlsSelectionChanged")?;
        let saved = vault::save(host.store_local_mut(), request.tls_admin.ok_or("PluginServiceTlsRequestRequired")?,
            &cert.pem, &identity.key_pem, identity.validity, effect)?;
        self.identity = None;
        self.certificate = None;
        Ok(saved)
    }

    pub(crate) fn select_tls(&mut self, action: &str, request: Request, reader: &mut impl Read) -> Result<Value> {
        if self.occupied() { return Err("PluginServiceRunActive".into()); }
        let limit = morrow_core::tls_identity::MAX_PEM_BYTES;
        let mut pem = Zeroizing::new(Vec::with_capacity(limit + 1));
        reader.take((limit + 1) as u64).read_to_end(&mut pem).map_err(err)?;
        if pem.is_empty() || pem.len() > limit { return Err("PluginServiceTlsFileInvalid".into()); }
        match action {
            "plugin_service_run_certificate" => {
                let validity = TlsValidity::from_pem(&pem)?;
                let fingerprint = hex(&Sha256::digest(&*pem));
                self.certificate = Some(Certificate { fingerprint, validity, pem: std::mem::take(&mut *pem) });
                self.identity = None;
            }
            "plugin_service_run_private_key" => {
                let cert = self.certificate.as_ref().filter(|cert| cert.fingerprint == request.tls_identity)
                    .ok_or("PluginServiceTlsSelectionChanged")?;
                self.identity = None;
                let tls = TlsIdentity::from_pem(&cert.pem, &pem).map_err(|_| "PluginServiceTlsPairInvalid")?;
                self.identity = Some(Identity { tls, fingerprint: cert.fingerprint.clone(), validity: cert.validity, key_pem: pem });
            }
            _ => return Err("UnknownPluginAction".into()),
        }
        Ok(self.view(false))
    }

    fn start(&mut self, host: &mut HostRuntime, registry: &Registry, request: Request) -> Result<Value> {
        if self.occupied() { return Err("PluginServiceRunActive".into()); }
        let submission = fixed_digest(&request.submission)?;
        if self.seen.len() >= MAX_SUBMISSIONS || self.seen.contains(&submission) {
            return Err("PluginServiceRunSubmissionUsed".into());
        }
        if registry.revision() != number(&request.registry_revision)? { return Err("PluginServiceCatalogChanged".into()); }
        let (package, selection) = registry.resolve_enabled(&request.package_id).map_err(err)?;
        let digest = fixed_digest(&request.package_digest)?;
        if package.digest() != digest || !supports(&package) || !REQUIRED.iter().all(|cap| selection.approved_io.contains(cap)) {
            return Err("PluginServiceRunPackageInvalid".into());
        }
        let options = request.options.ok_or("PluginServiceRunLimitsRequired")?;
        let limits = options.validate(&package)?;
        let tls_choice = match (&request.protected_tls, request.tls_identity.as_str()) {
            (Some(choice), "") => Some(authority::TlsChoice::Saved(choice)),
            (Some(_), _) => return Err("PluginServiceTlsSelectionChanged".into()),
            (None, "") => None,
            (None, digest) => {
                let identity = self.identity.as_ref().filter(|identity| identity.fingerprint == digest)
                    .ok_or("PluginServiceTlsSelectionChanged")?;
                Some(authority::TlsChoice::Temporary(identity.validity))
            }
        };
        let resolved = authority::resolve(host.store_local_mut(), authority::Selection {
            configuration: &request.config_id, config_revision: number(&request.config_revision)?,
            config_digest: fixed_digest(&request.config_digest)?, publication: fixed_digest(&request.publication)?,
            publication_revision: number(&request.publication_revision)?, package_digest: digest,
        }, Duration::from_millis(options.lifetime_ms), tls_choice, &package, &selection, &request.outbound)?;
        let config = resolved.config;
        if !crate::plugin_service::handlers(&package).contains(&config.value().handler) {
            return Err("PluginServiceHandlerNotDeclared".into());
        }
        for principal in &resolved.principals {
            for scope in &principal.scopes {
                if scope.card_id.starts_with("morrow-host-") || !selection.approved.contains(&authority::grant_kind(scope.kind)?) {
                    return Err("PluginServiceContentApprovalRequired".into());
                }
            }
        }
        let address: SocketAddr = resolved.publication.listen_address.parse().map_err(err)?;
        let runtime = Arc::new(Runtime::new_service(package)?);
        let journal = history::ServiceJournal::new(config.policy().map_err(err)?, || now_ms().unwrap_or(0))
            .map_err(|_| "PluginServiceRunPolicyInvalid")?;
        let runtime_host = tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().map_err(err)?;
        let mut native_identity = [0; 32];
        getrandom::fill(&mut native_identity).map_err(err)?;
        let live = Arc::new(resolved.live);
        let progress = Arc::new(Mutex::new(Progress::default()));
        let service = config.value().service.clone();
        let publication = resolved.publication;

        let principals = resolved.principals.iter().map(|principal| {
            let live = live.clone();
            HttpPrincipal::from_verifier(
                &principal.id, principal.verifier, &[service.as_str()],
                Duration::from_millis(options.lifetime_ms), move || live.check().is_ok(),
            ).map_err(err)
        }).collect::<Result<Vec<_>>>()?;
        let routes = routes(&service, &publication, native_identity, limits.timeout)?;
        live.check().map_err(err)?;
        let (tls, protected_tls) = match resolved.protected_tls {
            Some(saved) => (Some(saved.identity), Some(saved.metadata)),
            None if !request.tls_identity.is_empty() => {
                self.certificate = None;
                (self.identity.take().map(|identity| identity.tls), None)
            }
            None => (None, None),
        };
        let runner_live = live.clone();
        let runner_progress = progress.clone();
        let worker = std::thread::Builder::new().name("morrow-service-listener".into()).spawn(move || {
            runtime_host.block_on(listen(address, principals, routes, limits, tls, runner_live, runner_progress));
        }).map_err(err)?;
        self.seen.insert(submission);
        self.active = Some(Active {
            native_identity, submission, config, publication, principals: resolved.principals, runtime,
            outbound: Arc::new(resolved.outbound),
            protected_tls,
            approved: selection.approved.clone(), journal, options, live, progress, worker, meter: Meter::default(),
        });
        Ok(self.view(false))
    }

}

fn wait_lock<T>(
    lock: &Mutex<T>, check: impl Fn() -> morrow_network_listener::Result<()>,
) -> morrow_network_listener::Result<MutexGuard<'_, T>> {
    loop {
        check()?;
        match lock.try_lock() {
            Ok(slot) => return Ok(slot),
            Err(TryLockError::WouldBlock) => std::thread::sleep(Duration::from_millis(2)),
            Err(TryLockError::Poisoned(_)) => return Err(NetworkError::Closed),
        }
    }
}

fn with_owner<T>(
    identity: [u8; 32], check: impl Fn() -> morrow_network_listener::Result<()>,
    use_owner: impl FnOnce(&mut HostRuntime, &mut Active, Instant) -> morrow_network_listener::Result<T>,
) -> morrow_network_listener::Result<T> {
    let mut slot = wait_lock(&crate::SESSION, check)?;
    let engine = slot.as_mut().ok_or(NetworkError::Closed)?;
    let workspace = engine.plugins.as_mut().ok_or(NetworkError::Closed)?.get().map_err(|_| NetworkError::Closed)?;
    let run = workspace.service_session().active.as_mut()
        .filter(|run| run.native_identity == identity).ok_or(NetworkError::Closed)?;
    use_owner(&mut engine.host, run, engine.start)
}

fn routes(service: &str, publication: &Publication, identity: [u8; 32], timeout: Duration) -> Result<Vec<AuthorizedRoute>> {
    let mut routes = Vec::new();
    // One guest at a time. The lane does not hold the Store while the broker waits for HTTP.
    let lane = Arc::new(Mutex::new(()));
    for (path, querying) in [(&publication.path, false), (&publication.query_path, true)] {
        if path.is_empty() { continue; }
        let lane = lane.clone();
        let handler: AuthorizedHandler = Arc::new(move |authorized, cancel| {
            let (request, principal) = authorized.into_parts();
            let work = Incoming {
                request, querying, principal: principal.id().into(), cancel,
                deadline: Instant::now() + timeout,
            };
            let lane = lane.clone();
            Box::pin(async move {
                let network = tokio::runtime::Handle::current();
                tokio::task::spawn_blocking(move || {
                    let _guest = wait_lock(&lane, || work.check())?;
                    job::execute(identity, work, &network)
                })
                    .await.map_err(|_| NetworkError::Transport)?
            })
        });
        routes.push(AuthorizedRoute::new(service, &publication.method, path, handler).map_err(err)?);
    }
    Ok(routes)
}

async fn listen(
    address: SocketAddr, principals: Vec<HttpPrincipal>, routes: Vec<AuthorizedRoute>, limits: Limits,
    tls: Option<TlsIdentity>, live: Arc<authority::Live>, progress: Arc<Mutex<Progress>>,
) {
    let result = if live.check().is_err() { Err(NetworkError::Cancelled) } else if let Some(tls) = tls {
        Node::bind_authorized_tls(address, principals, routes, limits, tls).await
    } else {
        Node::bind_authorized(address, principals, routes, limits).await
    };
    let node = match result {
        Ok(node) => node,
        Err(NetworkError::Cancelled) => return,
        Err(_) => {
            progress.lock().unwrap_or_else(|error| error.into_inner()).fault = Some("bind-failed");
            return;
        }
    };
    progress.lock().unwrap_or_else(|error| error.into_inner()).address = Some(node.local_addr());
    while live.check().is_ok() && !node.is_finished() {
        tokio::select! {
            _ = live.stop.cancelled() => break,
            _ = tokio::time::sleep(Duration::from_millis(25)) => {}
        }
    }
    live.stop.cancel();
    if node.shutdown().await.is_err() {
        progress.lock().unwrap_or_else(|error| error.into_inner()).fault = Some("listener-closed");
    }
}

pub(crate) fn is_tls_file(action: &str) -> bool {
    matches!(action, "plugin_service_run_certificate" | "plugin_service_run_private_key")
}
