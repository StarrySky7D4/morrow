//! Selected-file verification through the desktop guest's I/O v1 Read and Finish frames.
use std::{
    collections::{BTreeSet, VecDeque},
    fs::File,
    io::{Read, Seek},
    sync::{Arc, Mutex, MutexGuard},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

use morrow_core::{
    io::{self, Status},
    plugin_package::{Package, io::IoCapability},
};
use serde::Deserialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

use crate::{Result, hex, plugin_endpoints::fixed_digest, pure_transform::Runtime};

pub(crate) const START: &str = "plugin_file_start";
const MAX_FILE_BYTES: u64 = 256 * 1024 * 1024;
const MAX_SUBMISSIONS: usize = 512;
const MAX_HISTORY: usize = 5;
const FRAME_RESERVATION: u64 = 2 * io::MAX_FRAME_BYTES as u64;
const PREVIEW_BYTES: usize = 64;

pub(crate) fn handlers(package: &Package) -> &[String] {
    let manifest = package.manifest();
    if manifest.guest_abi_version == 2 && manifest.dependencies.is_empty()
        && manifest.budget.as_ref().is_some_and(|budget| budget.host_calls > 0)
        && package.io_capabilities().contains(&IoCapability::FileRead)
        && let Some(declaration) = package.io_declaration()
    {
        &declaration.handlers
    } else {
        &[]
    }
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    submission: String,
    max_bytes: u64,
    timeout_ms: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Failure {
    Cancelled,
    Revoked,
    Expired,
    Limit,
    Source,
    Guest,
    Integrity,
    Unknown,
}

impl Failure {
    fn label(self) -> &'static str {
        match self {
            Self::Cancelled => "cancelled",
            Self::Revoked => "revoked",
            Self::Expired => "expired",
            Self::Limit => "quota",
            Self::Source => "source",
            Self::Guest => "guest",
            Self::Integrity => "integrity",
            Self::Unknown => "unknown",
        }
    }
}

#[derive(Default)]
struct Progress {
    length: Option<u64>,
    received: u64,
    finishing: bool,
    stopped: Option<Failure>,
}

struct Control {
    progress: Mutex<Progress>,
    deadline: Instant,
}

type TaskResult<T> = std::result::Result<T, Failure>;

impl Control {
    fn progress(&self) -> MutexGuard<'_, Progress> {
        self.progress.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
    }

    fn check(&self) -> TaskResult<()> {
        if let Some(reason) = self.progress().stopped { return Err(reason); }
        if Instant::now() >= self.deadline { return Err(Failure::Expired); }
        Ok(())
    }

    fn stop(&self, reason: Failure) {
        let mut progress = self.progress();
        if progress.stopped.is_none() || reason == Failure::Revoked { progress.stopped = Some(reason); }
    }
}

struct Receipt {
    digest: [u8; 32],
    preview: Zeroizing<Vec<u8>>,
}

struct Budget {
    per_job: u64,
    owner_remaining: u64,
    broker_remaining: u64,
}

fn charge(remaining: &mut u64, amount: u64) -> TaskResult<()> {
    *remaining = remaining.checked_sub(amount).ok_or(Failure::Limit)?;
    Ok(())
}

fn capture(
    mut file: File, ceiling: u64, control: &Control,
) -> TaskResult<(Zeroizing<Vec<u8>>, [u8; 32])> {
    control.check()?;
    let stat = file.metadata().map_err(|_| Failure::Source)?;
    if !stat.is_file() { return Err(Failure::Source); }
    let length = stat.len();
    if length > ceiling { return Err(Failure::Limit); }
    let mut bytes = Zeroizing::new(Vec::new());
    bytes.try_reserve_exact(length as usize).map_err(|_| Failure::Limit)?;
    bytes.resize(length as usize, 0);
    file.rewind().map_err(|_| Failure::Source)?;
    let mut digest = Sha256::new();
    for chunk in bytes.chunks_mut(io::MAX_PAYLOAD_BYTES) {
        control.check()?;
        file.read_exact(chunk).map_err(|_| Failure::Source)?;
        digest.update(chunk);
    }
    loop {
        control.check()?;
        match file.read(&mut [0]) {
            Ok(0) => break,
            Err(error) if error.kind() == std::io::ErrorKind::Interrupted => continue,
            _ => return Err(Failure::Source),
        }
    }
    if file.metadata().map_err(|_| Failure::Source)?.len() != length { return Err(Failure::Source); }
    control.check()?;
    Ok((bytes, digest.finalize().into()))
}

fn exchange(
    guest: &Runtime, frame: &io::Request, payload: &[u8], offset: u64, eof: bool,
    budget: &mut Budget, control: &Control,
) -> TaskResult<io::Response> {
    control.check()?;
    // Like the desktop owner lane, reserve the worst-case frame traffic, then
    // account for the actual broker request and response in its separate budget.
    if FRAME_RESERVATION > budget.per_job { return Err(Failure::Limit); }
    charge(&mut budget.owner_remaining, FRAME_RESERVATION)?;
    let encoded = Zeroizing::new(
        io::Response::encode(frame, Status::Completed, payload, offset, eof).map_err(|_| Failure::Integrity)?
    );
    let wire_bytes = (frame.bytes().len() + encoded.len()) as u64;
    if wire_bytes > budget.per_job { return Err(Failure::Limit); }
    charge(&mut budget.broker_remaining, wire_bytes)?;
    let mut called = false;
    let returned = guest.run_io(frame, &mut |bytes| {
        if called || bytes != frame.bytes() || control.check().is_err() {
            return Err("PluginFileGuestRequestRejected".into());
        }
        called = true;
        Ok(encoded.to_vec())
    }).map(Zeroizing::new);
    control.check()?;
    let returned = returned.map_err(|_| Failure::Guest)?;
    if !called || *returned != *encoded { return Err(Failure::Guest); }
    let decoded = io::Response::decode(frame, &returned).map_err(|_| Failure::Integrity)?;
    if decoded.status != Status::Completed || decoded.offset != offset || decoded.eof != eof
        || decoded.payload.len() != payload.len()
    {
        return Err(Failure::Integrity);
    }
    Ok(decoded)
}

fn verify(
    guest: Runtime, file: File, ceiling: u64, mut budget: Budget, control: &Control, reference: [u8; 32],
) -> TaskResult<Receipt> {
    let (bytes, expected) = capture(file, ceiling, control)?;
    let length = bytes.len() as u64;
    charge(&mut budget.broker_remaining, length + 1)?;
    control.progress().length = Some(length);
    let mut digest = Sha256::new();
    let mut preview = Zeroizing::new(Vec::new());
    let mut offset = 0;
    let mut call = 1;
    for chunk in bytes.chunks(io::MAX_PAYLOAD_BYTES) {
        let frame = io::Request::encode_read(call, &reference, offset, io::MAX_PAYLOAD_BYTES as u32)
            .map_err(|_| Failure::Integrity)?;
        let end = offset + chunk.len() as u64;
        let response = exchange(&guest, &frame, chunk, offset, end == length, &mut budget, control)?;
        let payload = Zeroizing::new(response.payload);
        digest.update(&payload);
        let count = payload.len().min(PREVIEW_BYTES - preview.len());
        preview.extend_from_slice(&payload[..count]);
        offset = end;
        control.progress().received = offset;
        call += 1;
    }
    let digest: [u8; 32] = digest.finalize().into();
    if offset != length || digest != expected { return Err(Failure::Integrity); }
    control.progress().finishing = true;
    let finish = io::Request::encode_finish(call, &reference).map_err(|_| Failure::Integrity)?;
    exchange(&guest, &finish, &[], 0, true, &mut budget, control)?;
    control.check()?;
    Ok(Receipt { digest, preview })
}

struct Job {
    submission: String,
    package_id: String,
    worker: Option<JoinHandle<TaskResult<Receipt>>>,
    outcome: Option<TaskResult<Receipt>>,
    control: Arc<Control>,
}

impl Job {
    fn refresh(&mut self) {
        if self.worker.as_ref().is_some_and(JoinHandle::is_finished)
            && let Some(worker) = self.worker.take()
        {
            self.outcome = Some(worker.join().unwrap_or(Err(Failure::Unknown)));
        }
        if self.outcome.as_ref().is_some_and(|outcome| outcome.is_ok())
            && let Some(reason) = self.control.progress().stopped
        {
            self.outcome = Some(Err(reason));
        }
    }

    fn snapshot(&self, preview: bool) -> Value {
        let progress = self.control.progress();
        let phase = match &self.outcome {
            Some(Ok(_)) => "verified",
            Some(Err(reason)) => reason.label(),
            None if progress.stopped.is_some() || Instant::now() >= self.control.deadline => "stopping",
            None if progress.finishing => "finishing",
            None if progress.length.is_some() => "reading",
            None => "capturing",
        };
        let receipt = self.outcome.as_ref().and_then(|outcome| outcome.as_ref().ok());
        json!({
            "submission": self.submission, "phase": phase, "terminal": self.outcome.is_some(),
            "length": progress.length, "received": progress.received,
            "sha256": receipt.map(|receipt| hex(&receipt.digest)),
            "preview": receipt.filter(|_| preview).map(|receipt| hex(&receipt.preview)),
        })
    }
}

impl Drop for Job {
    fn drop(&mut self) { self.control.stop(Failure::Cancelled); }
}

#[derive(Default)]
pub(crate) struct Session {
    job: Option<Job>,
    seen: BTreeSet<[u8; 32]>,
    history: VecDeque<Value>,
}

impl Session {
    pub(crate) fn occupied(&self) -> bool { self.job.is_some() }

    pub(crate) fn revoke(&mut self, id: &str) {
        if let Some(job) = self.job.as_mut().filter(|job| job.package_id == id) {
            job.control.stop(Failure::Revoked);
            job.refresh();
        }
    }

    pub(crate) fn start(&mut self, package: Package, handler: &str, request: Request, file: File) -> Result<Value> {
        if self.occupied() { return Err("PluginFileJobActive".into()); }
        let key = fixed_digest(&request.submission).map_err(|_| "PluginFileSubmissionInvalid")?;
        if self.seen.contains(&key) { return Err("PluginFileSubmissionUsed".into()); }
        if self.seen.len() >= MAX_SUBMISSIONS { return Err("PluginFileSessionLimit".into()); }
        if !handlers(&package).iter().any(|name| name == handler) { return Err("PluginFileHandlerChanged".into()); }
        let declared = package.io_declaration().and_then(|io| io.budget.as_ref()).ok_or("PluginIoRuntimeUnavailable")?;
        if request.timeout_ms == 0 || request.timeout_ms > 30_000.min(declared.max_duration_ms)
            || request.max_bytes > MAX_FILE_BYTES || request.max_bytes >= declared.max_job_bytes
        {
            return Err("PluginFileOptionsInvalid".into());
        }
        let budget = Budget {
            per_job: declared.max_job_bytes,
            owner_remaining: declared.max_bytes - request.max_bytes - 1,
            broker_remaining: declared.max_bytes,
        };
        let package_id = package.manifest().package_id.clone();
        let guest = Runtime::new_io(package)?;
        let mut reference = [0_u8; 32];
        getrandom::fill(&mut reference).map_err(|_| "PluginFileReferenceUnavailable")?;
        let control = Arc::new(Control {
            progress: Mutex::default(),
            deadline: Instant::now() + Duration::from_millis(request.timeout_ms),
        });
        let worker_control = Arc::clone(&control);
        let worker = thread::Builder::new().name("morrow-file-task".into()).spawn(move || {
            verify(guest, file, request.max_bytes, budget, &worker_control, reference)
        }).map_err(|_| "PluginFileWorkerUnavailable")?;
        self.seen.insert(key);
        self.job = Some(Job { submission: hex(&key), package_id, worker: Some(worker), outcome: None, control });
        Ok(self.snapshot(false))
    }

    fn snapshot(&self, other_session: bool) -> Value {
        json!({"job": self.job.as_ref().map(|job| job.snapshot(true)), "history": self.history, "otherSession": other_session})
    }

    pub(crate) fn control(&mut self, action: &str, request: Request, other_session: bool) -> Result<Value> {
        if let Some(job) = self.job.as_mut() { job.refresh(); }
        if action == "plugin_file_status" { return Ok(self.snapshot(other_session)); }
        let job = self.job.as_mut().filter(|job| job.submission == request.submission).ok_or("PluginFileJobChanged")?;
        match action {
            "plugin_file_cancel" if job.outcome.is_none() => job.control.stop(Failure::Cancelled),
            "plugin_file_cancel" => {}
            "plugin_file_acknowledge" => {
                if job.outcome.is_none() { return Err("PluginFileJobPending".into()); }
                self.history.push_front(job.snapshot(false));
                self.history.truncate(MAX_HISTORY);
                self.job = None;
            }
            _ => return Err("UnknownPluginAction".into()),
        }
        Ok(self.snapshot(other_session))
    }
}
