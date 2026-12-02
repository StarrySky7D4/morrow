//! Trusted settings operations for reviewed services and protected OAuth accounts.
use std::{collections::BTreeSet, thread::{self, JoinHandle}};

use morrow_core::{
    outbound_authority::{MAX_RECORDS, Record},
    plugin_package::{io::IoCapability, registry::{ApprovedOAuthService, Registry, Selection}},
    store::Store,
};
use serde::Deserialize;
use serde_json::{Value, json};
use tokio::runtime::Builder;
use tokio_util::sync::CancellationToken;

use crate::{
    Result, draft_bridge::number, err, hex,
    plugin_endpoints::{DAY_MS, fixed_digest, now_ms},
    plugin_oauth_flow::{Error, Provider, accounts::{Account, Enrollment, Refresh, State, Status, Update}},
    plugin_oauth_secret,
};

const MAX_SUBMISSIONS: usize = 256;
const PAGE_SIZE: u32 = 16;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    service: String,
    account: String,
    submission: String,
    expected_revision: String,
    name: String,
    issuer: String,
    authorize: String,
    token: String,
    resource: String,
    client_id: String,
    scopes: String,
    lifetime_days: u32,
}

#[derive(Clone, PartialEq, Eq)]
pub(crate) struct Scope {
    pub package: String,
    pub digest: [u8; 32],
    pub revision: u64,
}

fn live(selection: &Selection) -> bool {
    selection.enabled && [IoCapability::HttpRequest, IoCapability::CredentialUse]
        .iter().all(|capability| selection.approved_io.contains(capability))
}

impl Scope {
    fn selection<'a>(&self, registry: &'a Registry, active: bool) -> Result<&'a Selection> {
        registry.selection(&self.package)
            .filter(|selection| selection.digest == self.digest && registry.revision() == self.revision)
            .filter(|selection| !active || live(selection))
            .ok_or_else(|| "PluginOAuthApprovalChanged".into())
    }
}

fn provider(store: &Store, selection: &Selection, service: &ApprovedOAuthService) -> Result<Provider> {
    let provider = Provider::reviewed(
        &service.issuer, &service.authorize, &service.token, &service.resource,
        &service.client_id, &service.scopes,
    ).map_err(err)?;
    let library = store.tls_store_identity().map_err(err)?;
    if provider.identity(&library, &selection.digest).map_err(err)?.as_slice() != service.key {
        return Err("PluginOAuthApprovalChanged".into());
    }
    Ok(provider)
}

fn saved_service(store: &Store, selection: &Selection, id: &[u8; 32]) -> Result<Provider> {
    let service = selection.oauth_services.iter().find(|service| service.key.as_slice() == id)
        .ok_or("PluginOAuthApprovalChanged")?;
    provider(store, selection, service)
}

fn account_json(status: Status, refreshing: bool) -> Value {
    let state = match status.state {
        State::Ready => "ready",
        State::Refreshing if refreshing => "refreshing",
        State::Refreshing | State::SignInRequired => "sign-in-required",
        State::SignedOut => "signed-out",
    };
    json!({
        "reference": hex(&status.reference), "revision": status.revision.to_string(),
        "state": state, "accessExpiresMs": status.access_expires_ms.map(|ms| ms.to_string()),
    })
}

// The existing Store provides a bounded, consistent page token for authority rows.
fn collect_accounts(store: &mut Store, provider: &Provider, package: [u8; 32]) -> Result<Vec<Status>> {
    let mut output = Vec::new();
    let now = now_ms()?;
    visit_accounts(store, |store, record| {
        let account = Account::bind(provider.clone(), package, record.reference()).map_err(err)?;
        if account.belongs(store, record).map_err(err)? {
            output.push(account.reviewed_record(store, record, now).map_err(err)?);
        }
        Ok(())
    })?;
    Ok(output)
}

fn visit_accounts(
    store: &mut Store, mut visit: impl FnMut(&Store, &Record) -> Result<()>,
) -> Result<()> {
    let mut cursor = None;
    let mut snapshot = None;
    for _ in 0..=MAX_RECORDS.div_ceil(PAGE_SIZE as usize) {
        let page = store.list_outbound_authorities_local(cursor, snapshot, PAGE_SIZE).map_err(err)?;
        for record in page.records {
            if plugin_oauth_secret::protected(&record).is_some() {
                visit(store, &record)?;
            }
        }
        cursor = page.next;
        snapshot = Some(page.snapshot);
        if cursor.is_none() { return Ok(()); }
    }
    Err("PluginOAuthAccountLimit".into())
}

pub(crate) fn endpoint_choices(store: &mut Store, registry: &Registry) -> Result<Value> {
    let library = store.tls_store_identity().map_err(err)?;
    let mut services = Vec::new();
    for selection in registry.selections().filter(|selection| live(selection)) {
        for service in &selection.oauth_services {
            let provider = provider(store, selection, service)?;
            let origin = provider.resource_origin();
            let resource_scope = plugin_oauth_secret::resource_scope(&library, &selection.digest, &origin);
            services.push((selection, service, provider, origin, resource_scope));
        }
    }
    let mut choices = Vec::new();
    let now = now_ms()?;
    if !services.is_empty() {
        visit_accounts(store, |store, record| {
            let value = record.value();
            if record.check_time(now).is_err() { return Ok(()); }
            let (scope, expiry) = plugin_oauth_secret::access_policy(record).map_err(err)?;
            if now >= expiry { return Ok(()); }
            for (selection, service, provider, origin, resource_scope) in &services {
                if &scope != resource_scope { continue; }
                let account = Account::bind(provider.clone(), selection.digest, record.reference()).map_err(err)?;
                if account.belongs(store, record).map_err(err)? {
                    choices.push(json!({
                        "reference": hex(&record.reference()), "revision": value.revision.to_string(),
                        "createdMs": value.created_ms.to_string(), "expiresMs": value.expires_ms.to_string(),
                        "disabled": false, "expired": false, "oauthName": service.name,
                        "packageDigest": hex(&selection.digest), "origin": origin, "accessExpiresMs": expiry.to_string(),
                    }));
                    break;
                }
            }
            Ok(())
        })?;
    }
    Ok(json!({"choices": choices}))
}

/// Admit a protected account only for its live selection, original service and resource origin.
pub(crate) fn check_credential(
    store: &Store, selection: &Selection, record: &Record, origin: &str, now: u64,
) -> Result<u64> {
    if !live(selection) { return Err("PluginOAuthApprovalChanged".into()); }
    let library = store.tls_store_identity().map_err(err)?;
    let (scope, expires) = plugin_oauth_secret::access_policy(record).map_err(err)?;
    if now >= expires || scope != plugin_oauth_secret::resource_scope(&library, &selection.digest, origin) {
        return Err("PluginOAuthCredentialInactive".into());
    }
    for service in &selection.oauth_services {
        let provider = provider(store, selection, service)?;
        let account = Account::bind(provider, selection.digest, record.reference()).map_err(err)?;
        if account.belongs(store, record).map_err(err)? { return Ok(expires); }
    }
    Err("PluginOAuthApprovalChanged".into())
}

struct Job {
    scope: Scope,
    service: [u8; 32],
    submission: [u8; 32],
    reference: [u8; 32],
    cancel: CancellationToken,
    worker: Option<JoinHandle<std::result::Result<Update, Error>>>,
    rotation: Option<(Account, u64)>,
    phase: &'static str,
    account: Option<Status>,
}

impl Job {
    fn view(&self) -> Value {
        let phase = if self.worker.is_some() && self.cancel.is_cancelled() { "stopping" } else { self.phase };
        json!({
            "submission": hex(&self.submission), "service": hex(&self.service), "phase": phase,
            "account": self.account.map(|status| account_json(status, false)),
        })
    }

    fn scope_matches(&self, selection: &Scope) -> bool {
        self.scope.package == selection.package && self.scope.digest == selection.digest
    }

    fn poll(&mut self, store: &mut Store, registry: &Registry, effect: &mut &'static str) {
        if self.scope.selection(registry, true).is_err() {
            self.cancel.cancel();
        }
        if !self.worker.as_ref().is_some_and(JoinHandle::is_finished) { return; }
        let worker = self.worker.take().expect("finished worker");
        let wire = worker.join().unwrap_or(Err(Error::Unknown));
        let result = if self.cancel.is_cancelled() { Err(Error::Expired) }
            else { wire.and_then(|update| update.commit(store, now_ms().map_err(|_| Error::Unknown)?)) };
        self.phase = if self.cancel.is_cancelled() { "cancelled" } else {
            match result {
                Ok(status) => {
                    self.account = Some(status);
                    *effect = "committed";
                    "done"
                }
                Err(Error::Reauthorize | Error::Expired) => "sign-in-required",
                Err(_) => "unknown",
            }
        };
        if self.phase != "done" && let Some((account, claim)) = &self.rotation {
            let _ = account.interrupt_rotation(store, *claim);
        }
        self.rotation = None;
    }
}

impl Drop for Job {
    fn drop(&mut self) { self.cancel.cancel(); }
}

#[derive(Default)]
pub(crate) struct Session {
    seen: BTreeSet<[u8; 32]>,
    job: Option<Job>,
}

impl Session {
    pub(crate) fn revoke(&mut self, package: &str) {
        if let Some(job) = &self.job
            && job.scope.package == package
        {
            job.cancel.cancel();
        }
    }

    pub(crate) fn invalidate(&mut self, revision: u64) {
        if let Some(job) = &self.job
            && job.scope.revision != revision
        {
            job.cancel.cancel();
        }
    }

    fn reserve(&mut self, request: &Request) -> Result<[u8; 32]> {
        if self.job.is_some() { return Err("PluginOAuthBusy".into()); }
        let submission = fixed_digest(&request.submission)?;
        if self.seen.len() >= MAX_SUBMISSIONS || !self.seen.insert(submission) {
            return Err("PluginOAuthSubmissionUnavailable".into());
        }
        Ok(submission)
    }

    fn start(
        &mut self, store: &mut Store, scope: Scope, service: [u8; 32], provider: Provider,
        request: &Request, refresh: bool,
    ) -> Result<Value> {
        if !cfg!(any(test, target_env = "ohos")) { return Err("PluginOAuthUnavailable".into()); }
        let runtime = Builder::new_current_thread().enable_all().build().map_err(err)?;
        let now = now_ms()?;
        let submission = self.reserve(request)?;
        let cancel = CancellationToken::new();
        let worker_cancel = cancel.clone();
        let mut rotation = None;
        let mut browser_url = None;
        let mut account = None;
        let reference;
        let worker = if refresh {
            let chosen = Account::bind(provider, scope.digest, fixed_digest(&request.account)?).map_err(err)?;
            if chosen.status(store, now).map_err(err)?.revision != number(&request.expected_revision)? {
                return Err("PluginOAuthApprovalChanged".into());
            }
            reference = chosen.reference();
            match chosen.begin_refresh(store, now).map_err(err)? {
                Refresh::Current(status) => { account = Some(status); None }
                Refresh::Pending(status) => { account = Some(status); None }
                Refresh::Start(work) => {
                    rotation = Some(work.claim_owner());
                    match thread::Builder::new().name("morrow-oauth-refresh".into())
                        .spawn(move || Ok(runtime.block_on(work.exchange(now, worker_cancel))))
                    {
                        Ok(worker) => Some(worker),
                        Err(error) => {
                            let (account, revision) = rotation.as_ref().expect("refresh claim");
                            let _ = account.interrupt_rotation(store, *revision);
                            return Err(err(error));
                        }
                    }
                }
            }
        } else {
            if !(1..=30).contains(&request.lifetime_days) {
                return Err("PluginOAuthLifetimeInvalid".into());
            }
            let enrollment = runtime.block_on(Enrollment::new(
                store, provider, scope.digest, now, u64::from(request.lifetime_days) * DAY_MS,
            )).map_err(err)?;
            reference = enrollment.account.reference();
            browser_url = Some(enrollment.browser_url().to_string());
            Some(thread::Builder::new().name("morrow-oauth-signin".into())
                .spawn(move || runtime.block_on(enrollment.receive(worker_cancel))).map_err(err)?)
        };
        let phase = if worker.is_some() { "waiting" }
            else if account.is_some_and(|status| status.state == State::Refreshing) { "sign-in-required" }
            else { "done" };
        let job = Job { scope, service, submission, reference, cancel, worker, rotation, phase, account };
        let mut reply = job.view();
        if let Some(url) = browser_url { reply["browserUrl"] = json!(url); }
        self.job = Some(job);
        Ok(reply)
    }

    pub(crate) fn execute(
        &mut self, store: &mut Store, registry: &mut Registry, action: &str,
        scope: Scope, request: Request, effect: &mut &'static str,
    ) -> Result<Value> {
        if matches!(action, "plugin_oauth_poll" | "plugin_oauth_cancel" | "plugin_oauth_ack") {
            let submission = fixed_digest(&request.submission)?;
            let job = self.job.as_mut()
                .filter(|job| job.submission == submission && job.scope_matches(&scope))
                .ok_or("PluginOAuthJobChanged")?;
            if action == "plugin_oauth_cancel" && job.worker.is_some() { job.cancel.cancel(); }
            job.poll(store, registry, effect);
            if action == "plugin_oauth_ack" {
                if job.worker.is_some() { return Err("PluginOAuthBusy".into()); }
                self.job.take();
                return Ok(json!({"phase": "idle"}));
            }
            return Ok(job.view());
        }
        if let Some(job) = self.job.as_mut() { job.poll(store, registry, effect); }

        let active = matches!(action, "plugin_oauth_approve" | "plugin_oauth_start" | "plugin_oauth_refresh");
        let selection = scope.selection(registry, active)?;
        if action == "plugin_oauth_services" {
            let mut services = Vec::new();
            for service in &selection.oauth_services {
                provider(store, selection, service)?;
                services.push(json!({
                    "key": hex(&service.key), "name": service.name, "issuer": service.issuer,
                    "authorize": service.authorize, "token": service.token, "resource": service.resource,
                    "clientId": service.client_id, "scopes": service.scopes,
                }));
            }
            let job = self.job.as_ref().filter(|job| job.scope_matches(&scope)).map(Job::view);
            return Ok(json!({"services": services, "job": job, "available": cfg!(any(test, target_env = "ohos"))}));
        }
        if action == "plugin_oauth_approve" {
            let name = request.name.trim();
            if name.is_empty() || name.len() > 100 || name.chars().any(char::is_control) {
                return Err("PluginOAuthServiceInvalid".into());
            }
            let provider = Provider::reviewed(&request.issuer, &request.authorize, &request.token,
                &request.resource, &request.client_id, &request.scopes).map_err(err)?;
            let key = provider.identity(&store.tls_store_identity().map_err(err)?, &scope.digest).map_err(err)?;
            let (issuer, authorize, token, resource, client_id, scopes) = provider.review_fields();
            let service = ApprovedOAuthService {
                key: key.to_vec(), name: name.into(), issuer: issuer.into(), authorize: authorize.into(),
                token: token.into(), resource: resource.into(), client_id: client_id.into(), scopes,
            };
            let mut services = selection.oauth_services.clone();
            match services.binary_search_by(|item| item.key.as_slice().cmp(&key)) {
                Ok(index) if services[index] == service => {}
                Ok(_) => return Err("PluginOAuthServiceAlreadyApproved".into()),
                Err(index) => services.insert(index, service),
            }
            registry.set_oauth_services(&scope.package, scope.digest, scope.revision, services).map_err(err)?;
            self.invalidate(registry.revision());
            *effect = "committed";
            return Ok(json!({"key": hex(&key), "revision": registry.revision().to_string()}));
        }

        let key = fixed_digest(&request.service)?;
        let provider = saved_service(store, selection, &key)?;
        match action {
            "plugin_oauth_accounts" => {
                let statuses = collect_accounts(store, &provider, scope.digest)?;
                let accounts: Vec<_> = statuses.into_iter().map(|status| {
                    let refreshing = self.job.as_ref().is_some_and(|job|
                        job.reference == status.reference && job.worker.is_some());
                    account_json(status, refreshing)
                }).collect();
                Ok(json!({"accounts": accounts}))
            }
            "plugin_oauth_remove" => {
                if self.job.as_ref().is_some_and(|job| job.service == key && job.worker.is_some())
                    || collect_accounts(store, &provider, scope.digest)?
                        .iter().any(|account| account.state != State::SignedOut)
                {
                    return Err("PluginOAuthServiceHasAccounts".into());
                }
                let mut services = selection.oauth_services.clone();
                services.retain(|service| service.key.as_slice() != key);
                registry.set_oauth_services(&scope.package, scope.digest, scope.revision, services).map_err(err)?;
                self.invalidate(registry.revision());
                *effect = "committed";
                Ok(json!({"revision": registry.revision().to_string()}))
            }
            "plugin_oauth_start" | "plugin_oauth_refresh" => {
                let reply = self.start(store, scope, key, provider, &request, action == "plugin_oauth_refresh")?;
                *effect = "committed";
                Ok(reply)
            }
            "plugin_oauth_signout" => {
                let reference = fixed_digest(&request.account)?;
                let account = Account::bind(provider, scope.digest, reference).map_err(err)?;
                let revision = number(&request.expected_revision)?;
                let now = now_ms()?;
                if account.status(store, now).map_err(err)?.revision != revision {
                    return Err("PluginOAuthApprovalChanged".into());
                }
                if let Some(job) = &self.job
                    && job.reference == reference
                {
                    job.cancel.cancel();
                }
                let status = account.sign_out(store, revision, now).map_err(err)?;
                *effect = "committed";
                Ok(json!({"account": account_json(status, false)}))
            }
            _ => Err("UnknownPluginAction".into()),
        }
    }
}
