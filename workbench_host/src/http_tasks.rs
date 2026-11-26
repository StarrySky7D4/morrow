//! Explicit experimental HTTP-forward guest profile on the original owner.
use crate::{
    Result, Workbench,
    io_tasks::{AccessError, PreparedJob, StartOptions, TaskKey},
};
use morrow_core::{
    io::{Header, HttpSubmission, Request},
    outbound_authority::proto::record::Kind,
    plugin_package::io::IoCapability,
};
use morrow_network_node::{managed_http::HttpRouter, stored_http::StoredHttpEndpoint};
use morrow_plugin_runtime::io_jobs::{
    BrokerRouter, JobLimits, RouteContext, RouteStart, RouterFault,
};
use std::{
    collections::BTreeSet,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

/// Opt-in input profile, not inferred from general network capability.
pub const HTTP_FORWARD_PROFILE: &str = "morrow.http.forward.v1";
const MAX_SESSION_SUBMISSIONS: usize = 512;
#[derive(Default)]
pub(crate) struct HttpTasks {
    seen: BTreeSet<[u8; 32]>,
    preview: Option<(TaskKey, morrow_network_node::managed_http::SsePreview)>,
}
pub struct HttpStart {
    pub submission: [u8; 32],
    pub endpoint: [u8; 32],
    pub endpoint_revision: u64,
    pub package_digest: [u8; 32],
    pub registry_revision: u64,
    pub method: String,
    pub target: String,
    pub headers: Vec<Header>,
    pub body: Vec<u8>,
    pub timeout_ms: u64,
}
// The executor owns the runtime along with its router. UI return/close cannot
// destroy the network runtime while the original Storage remains in that worker.
struct OwnedRouter {
    request: Vec<u8>,
    inner: HttpRouter,
    _runtime: tokio::runtime::Runtime,
}
impl BrokerRouter for OwnedRouter {
    fn begin(
        &mut self,
        context: &mut RouteContext<'_>,
        call: u32,
        request: &Request,
    ) -> RouteStart {
        if call != 0 || request.bytes() != self.request {
            return RouteStart::Ready(Err(RouterFault::Denied));
        }
        // Keep the owned Tokio runtime alive on the worker while the adapter's
        // transport task waits; its Handle alone does not own that runtime.
        self.inner.begin(context, call, request)
    }

    fn route(
        &mut self,
        context: &mut RouteContext<'_>,
        call: u32,
        request: &Request,
    ) -> std::result::Result<Vec<u8>, RouterFault> {
        if call != 0 || request.bytes() != self.request {
            return Err(RouterFault::Denied);
        }
        self.inner.route(context, call, request)
    }
}
fn utc() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .ok()
        .and_then(|d| d.as_millis().try_into().ok())
        .unwrap_or(0)
}
impl Workbench {
    /// Correlate a lost start reply without starting or replaying anything.
    pub fn http_submission(&self) -> Option<[u8; 32]> {
        if self.state.has_service_task() {
            None
        } else {
            self.state.submission
        }
    }

    pub(crate) fn clear_sse_preview(&mut self, key: TaskKey) {
        if self
            .http_tasks
            .preview
            .as_ref()
            .is_some_and(|(active, _)| *active == key)
        {
            self.http_tasks.preview = None;
        }
    }

    pub(crate) fn sse_preview(&self, key: TaskKey, offset: usize) -> Vec<u8> {
        self.http_tasks
            .preview
            .as_ref()
            .filter(|(k, _)| *k == key)
            .map(|(_, preview)| preview.read(offset))
            .unwrap_or_default()
    }

    pub fn start_http(&mut self, request: HttpStart) -> Result<TaskKey> {
        let status = self.io_status();
        if status.key.is_some() {
            return Err(AccessError::UnacknowledgedTask.into());
        }
        self.local_state()?;
        if request.submission == [0; 32]
            || request.endpoint == [0; 32]
            || request.timeout_ms == 0
            || request.timeout_ms > 30_000
            || self.http_tasks.seen.contains(&request.submission)
            || self.http_tasks.seen.len() >= MAX_SESSION_SUBMISSIONS
        {
            return Err("invalid, repeated or exhausted HTTP submission identity".into());
        }
        let record = self
            .local_state()?
            .host
            .store_local()
            .load_outbound_authority(&request.endpoint)?
            .ok_or("endpoint not found")?;
        if record.value().revision != request.endpoint_revision {
            return Err("endpoint changed; refresh before starting".into());
        }
        record.check_time(utc())?;
        let Some(Kind::Endpoint(policy)) = record.value().kind.as_ref() else {
            return Err("not an endpoint".into());
        };
        if policy.package_sha256 != request.package_digest {
            return Err("endpoint package digest changed".into());
        }
        let package = self
            .local_state()?
            .manager
            .as_ref()
            .ok_or("catalog unavailable")?
            .installed_package(request.package_digest)?;
        let declaration = package.io_declaration().ok_or("plugin has no IO profile")?;
        if !declaration
            .handlers
            .iter()
            .any(|h| h == HTTP_FORWARD_PROFILE)
        {
            return Err("plugin does not implement the HTTP forward input profile".into());
        }
        let budget = declaration.budget.as_ref().ok_or("missing IO budget")?;
        if request.timeout_ms > budget.max_duration_ms {
            return Err("task exceeds declared duration".into());
        }
        let limits = JobLimits::new(
            1,
            budget.max_job_bytes.min(1024 * 1024),
            budget.max_bytes.min(4 * 1024 * 1024),
        )
        .map_err(|_| "invalid HTTP job budget")?;
        let mut capabilities = BTreeSet::from([IoCapability::HttpRequest]);
        if !policy.credential_reference.is_empty() {
            capabilities.insert(IoCapability::CredentialUse);
        }
        let package_id = policy.package_id.clone();
        let lifetime = Duration::from_millis(request.timeout_ms);
        let stored = StoredHttpEndpoint::resolve(
            self.local_state_mut()?.host.store_local_mut(),
            &request.endpoint,
            utc,
        )?;
        let credential = stored.credential_reference().unwrap_or_default();
        #[cfg(windows)]
        self.oauth_accounts
            .prepare_withdrawals(self.state.local_mut()?.host.store_local_mut())?;
        let operation = request
            .submission
            .iter()
            .map(|v| format!("{v:02x}"))
            .collect::<String>();
        let preview = (request.method == "POST"
            && request.headers.iter().any(|h| {
                h.name.eq_ignore_ascii_case("accept")
                    && h.value.eq_ignore_ascii_case(b"text/event-stream")
            }))
        .then(morrow_network_node::managed_http::SsePreview::default);
        let worker_preview = preview.clone();
        let mut input = HttpSubmission {
            operation_id: operation.into_bytes(),
            deadline_ms: request.timeout_ms,
            endpoint: b"pending".to_vec(),
            method: request.method,
            relative_target: request.target,
            headers: request.headers,
            body: request.body,
            credential,
        };
        // Validate untrusted request data before reserving an attempt or touching
        // credentials. Live endpoint validation remains inside actual admission.
        morrow_core::io::validate_http_submission(&input)?;
        self.http_tasks.seen.insert(request.submission);
        self.state.submission = Some(request.submission);
        let key = self.start_io(
            StartOptions {
                package_id,
                digest: request.package_digest,
                revision: request.registry_revision,
                capabilities,
                lifetime,
                limits,
            },
            move |p| {
                let mut secret = [0; 32];
                getrandom::fill(&mut secret)?;
                #[cfg(target_os = "windows")]
                let endpoint = stored
                    .approve_windows(p.manager, p.host, p.instance, p.binding, secret, p.now)?;
                #[cfg(not(target_os = "windows"))]
                let endpoint = stored.approve(
                    p.manager,
                    p.host,
                    p.instance,
                    p.binding,
                    secret,
                    p.now,
                    |_| Err(morrow_network_node::Error::Denied),
                )?;
                input.endpoint = endpoint.endpoint_reference().into_bytes();
                let frame = Request::encode_http_submit(1, &input)?;
                let runtime = tokio::runtime::Builder::new_multi_thread()
                    .worker_threads(1)
                    .enable_all()
                    .build()?;
                let router = OwnedRouter {
                    request: frame.bytes().to_vec(),
                    inner: endpoint
                        .router(runtime.handle().clone())
                        .with_preview(worker_preview),
                    _runtime: runtime,
                };
                Ok(PreparedJob {
                    input: frame.bytes().to_vec(),
                    router: Box::new(router),
                    timeout: lifetime,
                })
            },
        )?;
        self.http_tasks.preview = preview.map(|v| (key, v));
        Ok(key)
    }
}
