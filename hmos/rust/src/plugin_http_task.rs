//! One user-submitted HTTP forward job using the desktop guest and shared I/O frames.
use std::{
    collections::{BTreeSet, VecDeque},
    sync::{Arc, Mutex, atomic::{AtomicBool, Ordering}, mpsc::{self, Receiver, TryRecvError}},
    time::{Duration, Instant},
};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use morrow_core::{
    io::{self, Header, HttpOutcome, HttpSubmission, Status},
    outbound_authority::{Record, proto::{Endpoint, record::Kind}},
    plugin_package::{Package, io::IoCapability},
    store::{ServiceAuthorityLease, ServiceAuthorityResource, Store},
};
use serde::Deserialize;
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;
use url::Url;

use crate::{Result, draft_bridge::number, err, http_client, plugin_credentials, plugin_endpoints, pure_transform::Runtime};

const PROFILE: &str = "morrow.http.forward.v1";
const MAX_SUBMISSIONS: usize = 512;
const MAX_HISTORY: usize = 5;
const PREVIEW_PAGE_BYTES: usize = 16 * 1024;

pub(crate) fn supports(package: &Package) -> bool {
    let manifest = package.manifest();
    manifest.guest_abi_version == 2
        && manifest.dependencies.is_empty()
        && manifest.transform_handlers.is_empty()
        && manifest.budget.as_ref().is_some_and(|budget| budget.host_calls >= 1)
        && package.capabilities().is_empty()
        && package.io_capabilities().contains(&IoCapability::HttpRequest)
        && package.io_capabilities().iter().all(|cap| matches!(cap, IoCapability::HttpRequest | IoCapability::CredentialUse))
        && package.io_declaration().is_some_and(|io| {
            io.service_run.is_none() && io.handlers.iter().any(|handler| handler == PROFILE)
        })
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    submission: String,
    reference: String,
    expected_revision: String,
    method: String,
    target: String,
    headers: Vec<TextHeader>,
    body: String,
    body_base64: bool,
    timeout_ms: u64,
    preview_offset: Option<usize>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct TextHeader {
    name: String,
    value: String,
}

impl Request {
    fn frame(self) -> Result<HttpSubmission> {
        let body = if self.body_base64 {
            if self.body.len() > io::MAX_PAYLOAD_BYTES.div_ceil(3) * 4 {
                return Err("PluginHttpRequestTooLarge".into());
            }
            STANDARD.decode(self.body).map_err(|_| "PluginHttpBodyInvalid")?
        } else {
            self.body.into_bytes()
        };
        Ok(HttpSubmission {
            operation_id: self.submission.into_bytes(),
            endpoint: self.reference.into_bytes(),
            method: self.method,
            relative_target: self.target,
            headers: self.headers.into_iter().map(|header| Header {
                name: header.name, value: header.value.into_bytes(),
            }).collect(),
            body,
            credential: Vec::new(),
            deadline_ms: self.timeout_ms,
        })
    }
}

#[derive(Clone)]
struct Authority {
    lease: ServiceAuthorityLease,
    valid_from_ms: u64,
    expires_ms: u64,
    revoked: Arc<AtomicBool>,
    cancel: CancellationToken,
    deadline: Instant,
}

impl Authority {
    fn live(&self) -> std::result::Result<(), Status> {
        if self.revoked.load(Ordering::Acquire) || self.lease.check().is_err() {
            return Err(Status::Revoked);
        }
        if plugin_endpoints::now_ms().map_or(true, |now| now < self.valid_from_ms || now >= self.expires_ms) {
            return Err(Status::Expired);
        }
        Ok(())
    }

    fn before_send(&self) -> std::result::Result<(), Status> {
        self.live()?;
        if self.cancel.is_cancelled() { return Err(Status::Cancelled); }
        if Instant::now() >= self.deadline { return Err(Status::Expired); }
        Ok(())
    }

    async fn wait_revoked(&self) -> Status {
        loop {
            if let Err(status) = self.live() { return status; }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
    }
}

fn empty(status: Status) -> HttpOutcome {
    HttpOutcome { status, http_status: 0, headers: Vec::new(), body: Vec::new() }
}

// The desktop HTTP task observes a bounded response prefix. It remains separate
// from the authoritative frame delivered to the guest at completion.
#[derive(Clone, Default)]
struct SsePreview(Arc<Mutex<Vec<u8>>>);

impl SsePreview {
    fn for_submission(submission: &HttpSubmission) -> Option<Self> {
        (submission.method == "POST" && submission.headers.iter().any(|header| {
            header.name.eq_ignore_ascii_case("accept") && header.value.eq_ignore_ascii_case(b"text/event-stream")
        })).then(Self::default)
    }

    fn append(&self, chunk: &[u8]) {
        if let Ok(mut bytes) = self.0.lock() {
            let count = chunk.len().min(io::MAX_PAYLOAD_BYTES - bytes.len());
            bytes.extend_from_slice(&chunk[..count]);
        }
    }

    fn read(&self, offset: usize) -> Option<Value> {
        let bytes = self.0.lock().ok()?;
        let remaining = bytes.get(offset..)?;
        let count = remaining.len().min(PREVIEW_PAGE_BYTES);
        (count > 0).then(|| json!({
            "offset": offset, "nextOffset": offset + count, "bytes": STANDARD.encode(&remaining[..count]),
        }))
    }
}

struct Execution {
    guest: Runtime,
    endpoint: Endpoint,
    submission: HttpSubmission,
    target: Url,
    request: io::Request,
    job_bytes: usize,
    authority: Authority,
    preview: Option<SsePreview>,
    credential: Option<(Record, [u8; 32])>,
}

impl Execution {
    fn run(self) -> HttpOutcome {
        let Ok(executor) = tokio::runtime::Builder::new_current_thread().enable_all().build() else {
            return empty(Status::Failed);
        };
        let mut response_frame = None;
        let mut dispatched = false;
        let mut submission = Some(self.submission);
        let returned = self.guest.run_io(&self.request, &mut |bytes| {
            if bytes != self.request.bytes() { return Err("PluginHttpGuestRequestChanged".into()); }
            let request = submission.take().ok_or("PluginHttpGuestCallRepeated")?;
            let observe = |chunk: &[u8]| {
                if self.authority.before_send().is_ok() && let Some(preview) = &self.preview {
                    preview.append(chunk);
                }
            };
            let observer = self.preview.as_ref().map(|_| &observe as &dyn Fn(&[u8]));
            let result = executor.block_on(async {
                self.authority.before_send()?;
                tokio::select! {
                    biased;
                    _ = self.authority.cancel.cancelled() => {
                        Err(self.authority.live().err().unwrap_or(Status::Cancelled))
                    }
                    status = self.authority.wait_revoked() => Err(status),
                    result = tokio::time::timeout_at(
                        self.authority.deadline.into(),
                        http_client::send(&self.endpoint, request, self.target.clone(), || {
                            self.authority.before_send()?;
                            dispatched = true;
                            Ok(())
                        }, observer, || {
                            self.authority.before_send()?;
                            self.credential.as_ref().map(|(record, library)| {
                                let package = self.endpoint.package_sha256.as_slice().try_into()
                                    .map_err(|_| Status::Denied)?;
                                plugin_credentials::open_for_endpoint(library, record, package, &self.endpoint.origin)
                                    .map_err(|_| Status::Denied)
                            }).transpose()
                        }),
                    ) => result.map_err(|_| Status::Expired)?,
                }
            });
            let outcome = match result {
                Ok(outcome) => outcome,
                Err(status) => empty(if dispatched { Status::OutcomeUnknown } else { status }),
            };
            let remaining = self.job_bytes - self.request.bytes().len();
            let max_frame = remaining.min(self.endpoint.max_frame_bytes as usize);
            let data = match io::Response::encode_http(&self.request, &outcome) {
                Ok(data) if data.len() <= max_frame => data,
                _ => io::Response::encode_http(&self.request, &empty(Status::OutcomeUnknown)).map_err(err)?,
            };
            if data.len() > max_frame { return Err("PluginHttpFrameLimit".into()); }
            response_frame = Some(data.clone());
            Ok(data)
        });
        executor.shutdown_background();
        if let Err(status) = self.authority.live() {
            return empty(if dispatched { Status::OutcomeUnknown } else { status });
        }
        if let Ok(frame) = returned
            && response_frame.as_ref() == Some(&frame)
            && let Ok(outcome) = io::Response::decode_http(&self.request, &frame)
        {
            return outcome;
        }
        empty(if dispatched { Status::OutcomeUnknown } else { Status::Failed })
    }
}

struct Job {
    submission: String,
    package_id: String,
    origin: String,
    method: String,
    authority: Authority,
    pending: Receiver<HttpOutcome>,
    outcome: Option<HttpOutcome>,
    delivered: bool,
    preview: Option<SsePreview>,
    uses_credential: bool,
}

impl Job {
    fn refresh(&mut self) {
        if self.outcome.is_none() {
            self.outcome = match self.pending.try_recv() {
                Ok(outcome) => Some(outcome),
                Err(TryRecvError::Empty) => None,
                Err(TryRecvError::Disconnected) => Some(empty(Status::OutcomeUnknown)),
            };
        }
        if self.outcome.as_ref().is_some_and(|outcome| outcome.status == Status::Completed)
            && let Err(status) = self.authority.live()
        {
            self.outcome = Some(empty(status));
        }
        if self.outcome.is_some() || self.authority.before_send().is_err() {
            self.preview = None;
        }
    }

    fn snapshot(&self) -> Value {
        let state = if self.outcome.is_some() { "ready" }
            else if self.authority.cancel.is_cancelled() { "stopping" }
            else { "running" };
        json!({
            "submission": self.submission, "state": state, "origin": self.origin, "method": self.method,
            "status": self.outcome.as_ref().map(|outcome| status_label(outcome.status)),
            "httpStatus": self.outcome.as_ref().map_or(0, |outcome| outcome.http_status),
            "delivered": self.delivered,
        })
    }
}

impl Drop for Job {
    fn drop(&mut self) { self.authority.cancel.cancel(); }
}

fn status_label(status: Status) -> &'static str {
    match status {
        Status::Completed => "completed",
        Status::Cancelled => "cancelled",
        Status::Denied => "denied",
        Status::Expired => "expired",
        Status::Revoked => "revoked",
        Status::Quota => "quota",
        Status::OutcomeUnknown => "outcome-unknown",
        _ => "failed",
    }
}

fn text_value(bytes: &[u8]) -> (&'static str, String) {
    match std::str::from_utf8(bytes) {
        Ok(text) => ("text", text.to_owned()),
        Err(_) => ("base64", STANDARD.encode(bytes)),
    }
}

fn output(outcome: &HttpOutcome) -> Value {
    let (encoding, body) = text_value(&outcome.body);
    let headers: Vec<_> = outcome.headers.iter().map(|header| {
        let (encoding, value) = text_value(&header.value);
        json!({"name": header.name, "value": value, "encoding": encoding})
    }).collect();
    json!({"body": body, "encoding": encoding, "bodyBytes": outcome.body.len(), "headers": headers})
}

#[derive(Default)]
pub(crate) struct Session {
    job: Option<Job>,
    seen: BTreeSet<[u8; 32]>,
    history: VecDeque<Value>,
}

impl Session {
    pub(crate) fn occupied(&self) -> bool { self.job.is_some() }

    pub(crate) fn revoke_credential(&mut self, id: &str) {
        if self.job.as_ref().is_some_and(|job| job.uses_credential && job.package_id == id) {
            self.revoke(id);
        }
    }

    pub(crate) fn revoke(&mut self, id: &str) {
        if let Some(job) = self.job.as_mut().filter(|job| job.package_id == id) {
            job.authority.revoked.store(true, Ordering::Release);
            job.authority.cancel.cancel();
            job.refresh();
        }
    }

    pub(crate) fn start(
        &mut self, store: &mut Store, package: Package, request: Request,
        selection: &morrow_core::plugin_package::registry::Selection,
    ) -> Result<Value> {
        if self.job.is_some() { return Err("PluginHttpJobActive".into()); }
        let key = plugin_endpoints::fixed_digest(&request.submission).map_err(|_| "PluginHttpSubmissionInvalid")?;
        if self.seen.contains(&key) { return Err("PluginHttpSubmissionUsed".into()); }
        if self.seen.len() >= MAX_SUBMISSIONS { return Err("PluginHttpSessionLimit".into()); }
        let reference = plugin_endpoints::fixed_digest(&request.reference)?;
        let guard = store.pin_service_authority().map_err(err)?;
        let record = plugin_endpoints::load(store, &reference, number(&request.expected_revision)?)?;
        let now = plugin_endpoints::now_ms()?;
        record.check_time(now).map_err(|_| "PluginHttpEndpointInactive")?;
        let Some(Kind::Endpoint(endpoint)) = record.value().kind.as_ref() else {
            return Err("PluginEndpointChanged".into());
        };
        let manifest = package.manifest();
        if endpoint.package_id != manifest.package_id || endpoint.package_sha256 != package.digest() {
            return Err("PluginEndpointChanged".into());
        }
        let mut dependencies = vec![ServiceAuthorityResource::Outbound(reference)];
        let mut valid_from_ms = record.value().created_ms;
        let mut expires_ms = record.value().expires_ms;
        let credential = if endpoint.credential_reference.is_empty() {
            None
        } else {
            if !selection.approved_io.contains(&IoCapability::CredentialUse)
                || !package.io_capabilities().contains(&IoCapability::CredentialUse)
            {
                return Err("PluginEndpointCredentialApprovalRequired".into());
            }
            let reference = endpoint.credential_reference.as_slice().try_into().map_err(|_| "PluginCredentialChanged")?;
            let (saved, credential_expiry) =
                plugin_credentials::active_for_endpoint(store, selection, &endpoint.origin, &reference, now)?;
            valid_from_ms = valid_from_ms.max(saved.value().created_ms);
            expires_ms = expires_ms.min(credential_expiry);
            dependencies.push(ServiceAuthorityResource::Outbound(reference));
            Some((saved, store.tls_store_identity().map_err(err)?))
        };
        let budget = package.io_declaration().and_then(|io| io.budget.as_ref()).ok_or("PluginIoRuntimeUnavailable")?;
        let job_bytes = budget.max_job_bytes as usize;
        if request.timeout_ms == 0 || request.timeout_ms > endpoint.timeout_ms.min(budget.max_duration_ms) {
            return Err("PluginHttpTimeoutInvalid".into());
        }
        let mut submission = request.frame()?;
        submission.credential = crate::hex(&endpoint.credential_reference).into_bytes();
        let target = http_client::validate(endpoint, &submission).map_err(|status| match status {
            Status::Quota => "PluginHttpRequestTooLarge",
            _ => "PluginHttpRequestInvalid",
        })?;
        let frame = io::Request::encode_http_submit(1, &submission).map_err(|_| "PluginHttpRequestInvalid")?;
        let floor = io::Response::encode_http(&frame, &empty(Status::OutcomeUnknown)).map_err(err)?;
        if frame.bytes().len().max(floor.len()) as u64 > endpoint.max_frame_bytes
            || frame.bytes().len() + floor.len() > job_bytes
        {
            return Err("PluginHttpFrameLimit".into());
        }
        let lease = store.narrow_service_authority(&guard, &dependencies).map_err(err)?;
        let authority = Authority {
            lease, valid_from_ms, expires_ms, cancel: CancellationToken::new(),
            revoked: Arc::new(AtomicBool::new(false)),
            deadline: Instant::now() + Duration::from_millis(submission.deadline_ms),
        };
        let (send, pending) = mpsc::channel();
        let preview = SsePreview::for_submission(&submission);
        let job = Job {
            submission: crate::hex(&key), package_id: endpoint.package_id.clone(),
            origin: endpoint.origin.clone(), method: submission.method.clone(),
            authority: authority.clone(), pending, outcome: None, delivered: false, preview: preview.clone(),
            uses_credential: credential.is_some(),
        };
        let execution = Execution {
            guest: Runtime::new_http(package)?, endpoint: endpoint.clone(), submission,
            target, request: frame, job_bytes, authority, preview, credential,
        };
        std::thread::Builder::new().name("morrow-http-task".into()).spawn(move || {
            let _ = send.send(execution.run());
        }).map_err(|_| "PluginHttpWorkerUnavailable")?;
        self.seen.insert(key);
        self.job = Some(job);
        Ok(self.snapshot())
    }

    fn snapshot(&self) -> Value {
        json!({"job": self.job.as_ref().map(Job::snapshot), "history": self.history})
    }

    pub(crate) fn control(&mut self, action: &str, request: Request) -> Result<Value> {
        if let Some(job) = self.job.as_mut() { job.refresh(); }
        if action == "plugin_http_status" {
            let mut reply = self.snapshot();
            if let Some(job) = self.job.as_ref().filter(|job| job.submission == request.submission)
                && job.outcome.is_none() && job.authority.before_send().is_ok()
                && let Some(preview) = &job.preview
            {
                reply["previewOpen"] = json!(true);
                if let Some(chunk) = request.preview_offset.and_then(|offset| preview.read(offset)) {
                    reply["preview"] = chunk;
                }
            }
            return Ok(reply);
        }
        let job = self.job.as_mut().filter(|job| job.submission == request.submission).ok_or("PluginHttpJobChanged")?;
        match action {
            "plugin_http_cancel" => {
                if job.outcome.is_none() { job.authority.cancel.cancel(); job.preview = None; }
            }
            "plugin_http_read" => {
                let outcome = job.outcome.as_mut().ok_or("PluginHttpJobPending")?;
                if job.delivered || outcome.status != Status::Completed {
                    return Err("PluginHttpResultUnavailable".into());
                }
                let result = output(outcome);
                outcome.headers = Vec::new();
                outcome.body = Vec::new();
                job.delivered = true;
                let mut reply = self.snapshot();
                reply["result"] = result;
                return Ok(reply);
            }
            "plugin_http_acknowledge" => {
                if job.outcome.is_none() { return Err("PluginHttpJobPending".into()); }
                self.history.push_front(job.snapshot());
                self.history.truncate(MAX_HISTORY);
                self.job = None;
            }
            _ => return Err("UnknownPluginAction".into()),
        }
        Ok(self.snapshot())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sse_preview_requires_explicit_post_and_has_repeatable_bounded_reads() {
        let mut input = HttpSubmission {
            operation_id: b"test".to_vec(), endpoint: b"fixture".to_vec(), method: "GET".into(),
            relative_target: "/".into(), body: Vec::new(), credential: Vec::new(), deadline_ms: 1000,
            headers: vec![Header { name: "Accept".into(), value: b"Text/Event-Stream".to_vec() }],
        };
        assert!(SsePreview::for_submission(&input).is_none());
        input.method = "POST".into();
        let preview = SsePreview::for_submission(&input).unwrap();
        assert!(preview.read(0).is_none());
        preview.append(b"data: \xe6");
        assert_eq!(preview.read(0).unwrap()["nextOffset"], 7);
        let lead = preview.read(0).unwrap();
        preview.append(b"\xb5\x81\n\n");
        assert_eq!(STANDARD.decode(preview.read(7).unwrap()["bytes"].as_str().unwrap()).unwrap(), b"\xb5\x81\n\n");
        assert_eq!(STANDARD.decode(lead["bytes"].as_str().unwrap()).unwrap(), b"data: \xe6");
        preview.append(&vec![b'a'; io::MAX_PAYLOAD_BYTES]);
        assert_eq!(preview.read(0).unwrap()["nextOffset"], PREVIEW_PAGE_BYTES);
        assert_eq!(preview.read(io::MAX_PAYLOAD_BYTES - 1).unwrap()["nextOffset"], io::MAX_PAYLOAD_BYTES);
        assert!(preview.read(io::MAX_PAYLOAD_BYTES).is_none());
        assert!(preview.read(usize::MAX).is_none());
        input.headers[0].value = b"application/json".to_vec();
        assert!(SsePreview::for_submission(&input).is_none());
    }
}
