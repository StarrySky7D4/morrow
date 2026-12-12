//! The trusted Android owner admits one HTTP request under a saved policy.
//! The network worker owns request bytes and cancellation, and has no Store.
use crate::{
    Result, Workbench,
    http_tasks::HttpStart,
    io_tasks::{AccessError, ExitStatus, Snapshot, StoragePhase, TaskKey},
};
use morrow_core::{
    io::{self, Header, HttpOutcome, HttpSubmission, Status},
    outbound_authority::proto::record::Kind,
};
use morrow_network_node::{Error as NetworkError, HttpRequest, stored_http::android_client};
use morrow_plugin_runtime::{
    Fault,
    io_jobs::{JobError, Poll},
};
use std::{
    collections::BTreeSet,
    sync::{Arc, Mutex},
    thread::{self, JoinHandle},
    time::{SystemTime, UNIX_EPOCH},
};
use tokio_util::sync::CancellationToken;

const MAX_ATTEMPTS: usize = 512;
type Worker = JoinHandle<morrow_network_node::Result<HttpOutcome>>;

#[derive(Default)]
pub(crate) struct AndroidHttp {
    seen: BTreeSet<[u8; 32]>,
    task: Option<Task>,
}

struct Task {
    key: TaskKey,
    submission: [u8; 32],
    cancel: CancellationToken,
    preview: Arc<Mutex<Vec<u8>>>,
    worker: Option<Worker>,
    outcome: Option<HttpOutcome>,
    consumed: bool,
    interrupted: bool,
    failure: Option<NetworkError>,
}

pub(crate) struct HttpRead {
    pub outcome: Option<HttpOutcome>,
    pub cancelled: bool,
    pub fault: Option<Fault>,
}

impl Drop for Task {
    fn drop(&mut self) {
        self.cancel.cancel();
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
    }
}

fn now_ms() -> Result<u64> {
    Ok(SystemTime::now()
        .duration_since(UNIX_EPOCH)?
        .as_millis()
        .try_into()?)
}

impl Workbench {
    pub(crate) fn start_android_http(&mut self, request: HttpStart) -> Result<()> {
        self.android_http.require_idle()?;
        if request.submission == [0; 32]
            || request.timeout_ms == 0
            || request.timeout_ms > io::MAX_SUBMIT_DEADLINE_MS
            || self.android_http.seen.len() >= MAX_ATTEMPTS
            || self.android_http.seen.contains(&request.submission)
        {
            return Err("invalid or repeated Android HTTP submission identity".into());
        }
        let now = now_ms()?;
        let state = self.local_state_mut()?;
        let store = state.host.store_local();
        let endpoint = store
            .load_outbound_authority(&request.endpoint)?
            .ok_or("endpoint not found")?;
        let Some(Kind::Endpoint(policy)) = endpoint.value().kind.as_ref() else {
            return Err("not an endpoint".into());
        };
        if endpoint.value().revision != request.endpoint_revision
            || policy.package_sha256 != request.package_digest
        {
            return Err("Android HTTP endpoint identity changed".into());
        }
        endpoint.check_time(now)?;
        state.validate_endpoint_package(policy, request.registry_revision)?;
        if !policy.methods.contains(&request.method) {
            return Err("method is unavailable for the approved endpoint".into());
        }
        let submission = HttpSubmission {
            operation_id: b"android-http".to_vec(),
            endpoint: b"approved-endpoint".to_vec(),
            deadline_ms: request.timeout_ms,
            method: request.method,
            relative_target: request.target,
            headers: request.headers,
            body: request.body,
            credential: vec![],
        };
        io::validate_http_submission(&submission)?;
        let mut headers: Vec<(String, String)> = submission
            .headers
            .into_iter()
            .map(|h| Ok((h.name, String::from_utf8(h.value)?)))
            .collect::<Result<_>>()?;
        let mut expires = endpoint.value().expires_ms;
        if !policy.credential_reference.is_empty() {
            let reference = policy.credential_reference.as_slice().try_into()?;
            let credential = store
                .load_outbound_authority(reference)?
                .ok_or("credential not found")?;
            credential.check_time(now)?;
            expires = expires.min(credential.value().expires_ms);
            let crypt = state
                .android_credential_crypt
                .as_ref()
                .ok_or("Android Keystore unavailable")?;
            let secret = morrow_audit::credentials::open_android(&credential, |sealed| {
                crypt(sealed, true).map_err(|_| morrow_audit::credentials::Error::Protection)
            })?;
            if headers
                .iter()
                .any(|(name, _)| name.eq_ignore_ascii_case(secret.header_name()))
            {
                return Err("request tried to override the approved credential header".into());
            }
            headers.push((secret.header_name().to_owned(), secret.value().to_owned()));
        }
        let timeout = request.timeout_ms.min(expires.saturating_sub(now_ms()?));
        let client = android_client(policy, timeout)?;
        let stream = submission.method == "POST"
            && headers.iter().any(|(name, value)| {
                name.eq_ignore_ascii_case("accept")
                    && value.eq_ignore_ascii_case("text/event-stream")
            });
        let outbound = HttpRequest {
            method: submission.method,
            target: format!("{}{}", policy.origin, submission.relative_target),
            headers,
            body: submission.body,
        };
        let response_limit = policy.max_frame_bytes;
        let mut random = [0; 32];
        getrandom::fill(&mut random)?;
        let key = TaskKey::from_bytes(&random)?;
        let runtime = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()?;
        let cancel = CancellationToken::new();
        let preview = Arc::new(Mutex::new(Vec::<u8>::new()));
        let worker_cancel = cancel.clone();
        let worker_preview = preview.clone();
        self.android_http.seen.insert(request.submission);
        let worker = thread::Builder::new()
            .name("morrow-android-http".into())
            .spawn(move || {
                let observe = |chunk: &[u8]| {
                    if let Ok(mut bytes) = worker_preview.lock() {
                        let take = chunk.len().min(io::MAX_PAYLOAD_BYTES - bytes.len());
                        bytes.extend_from_slice(&chunk[..take]);
                    }
                };
                let observer = stream.then_some(&observe as &(dyn Fn(&[u8]) + Send + Sync));
                let response =
                    runtime.block_on(client.send_android(outbound, worker_cancel, observer))?;
                let outcome = HttpOutcome {
                    status: Status::Completed,
                    http_status: response.status,
                    headers: response
                        .headers
                        .into_iter()
                        .map(|(name, value)| Header { name, value })
                        .collect(),
                    body: response.body,
                };
                io::validate_http_outcome(&outcome).map_err(|error| match error {
                    morrow_core::Error::Limit => NetworkError::Limit,
                    _ => NetworkError::Invalid,
                })?;
                let bytes = outcome.body.len()
                    + outcome
                        .headers
                        .iter()
                        .map(|h| h.name.len() + h.value.len())
                        .sum::<usize>();
                if bytes as u64 > response_limit {
                    return Err(NetworkError::Limit);
                }
                Ok(outcome)
            })?;
        self.android_http.task = Some(Task {
            key,
            submission: request.submission,
            cancel,
            preview,
            worker: Some(worker),
            outcome: None,
            consumed: false,
            interrupted: false,
            failure: None,
        });
        Ok(())
    }
}

impl AndroidHttp {
    pub(crate) fn require_idle(&self) -> Result<()> {
        if self.task.is_some() {
            return Err(AccessError::UnacknowledgedTask.into());
        }
        Ok(())
    }

    fn refresh(&mut self) {
        if let Some(task) = &mut self.task
            && task.worker.as_ref().is_some_and(JoinHandle::is_finished)
            && let Some(worker) = task.worker.take()
        {
            match worker.join() {
                _ if task.interrupted => task.failure = Some(NetworkError::Cancelled),
                Ok(Ok(outcome)) => task.outcome = Some(outcome),
                Ok(Err(error)) => task.failure = Some(error),
                Err(_) => task.failure = Some(NetworkError::Closed),
            }
        }
    }

    fn checked(&mut self, key: TaskKey) -> Result<&mut Task> {
        self.refresh();
        self.task
            .as_mut()
            .filter(|task| task.key == key)
            .ok_or(AccessError::StaleTask.into())
    }

    pub(crate) fn status(&mut self) -> (Snapshot, Option<[u8; 32]>) {
        self.refresh();
        self.task.as_ref().map_or(
            (
                Snapshot {
                    key: None,
                    storage: StoragePhase::Local,
                    delivery: None,
                    exit: None,
                },
                None,
            ),
            |task| {
                let (storage, delivery, exit) = if task.worker.is_some() {
                    let storage = if task.interrupted {
                        StoragePhase::Stopping
                    } else {
                        StoragePhase::Running
                    };
                    (storage, Poll::Pending, None)
                } else {
                    (
                        StoragePhase::Reclaimed,
                        if task.consumed {
                            Poll::Consumed
                        } else {
                            Poll::Ready
                        },
                        Some(ExitStatus {
                            execution: match task.failure {
                                Some(NetworkError::Limit) => Err(JobError::Limit),
                                Some(_) => Err(JobError::Unavailable),
                                None => Ok(()),
                            },
                            disconnect: Ok(()),
                            maintenance: Ok(()),
                        }),
                    )
                };
                (
                    Snapshot {
                        key: Some(task.key),
                        storage,
                        delivery: Some(delivery),
                        exit,
                    },
                    Some(task.submission),
                )
            },
        )
    }

    pub(crate) fn poll(&mut self, key: TaskKey, offset: Option<usize>) -> Result<Vec<u8>> {
        let task = self.checked(key)?;
        if let Some(offset) = offset
            && !task.interrupted
            && task.failure.is_none()
            && let Ok(bytes) = task.preview.lock()
        {
            return Ok(bytes
                .get(offset..)
                .unwrap_or_default()
                .iter()
                .take(16384)
                .copied()
                .collect());
        }
        Ok(vec![])
    }

    pub(crate) fn read(&mut self, key: TaskKey) -> Result<Option<HttpRead>> {
        let task = self.checked(key)?;
        if task.worker.is_some() || task.consumed {
            return Ok(None);
        }
        task.consumed = true;
        // Only the local stop reason is known. The remote effect remains unknown.
        Ok(Some(HttpRead {
            outcome: task.outcome.take(),
            cancelled: task.interrupted,
            fault: match task.failure {
                Some(NetworkError::Limit) => Some(Fault::Limits),
                Some(NetworkError::Timeout) => Some(Fault::Deadline),
                _ => None,
            },
        }))
    }

    pub(crate) fn cancel(&mut self, key: TaskKey) -> Result<()> {
        let task = self.checked(key)?;
        if task.worker.is_some() {
            task.interrupted = true;
            task.cancel.cancel();
        }
        Ok(())
    }

    pub(crate) fn acknowledge(&mut self, key: TaskKey) -> Result<()> {
        if self.checked(key)?.worker.is_some() {
            return Err(AccessError::Busy.into());
        }
        self.task = None;
        Ok(())
    }

    pub(crate) fn stop(&mut self) {
        self.task = None;
    }
}
