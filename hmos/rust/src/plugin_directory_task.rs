//! FileList-only tasks using an already opened directory and the desktop directory request ABI.
use std::{
    collections::{BTreeSet, VecDeque},
    fs::File,
    sync::{Arc, Mutex, MutexGuard},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

use morrow_core::plugin_package::{DIRECTORY_REQUEST_FEATURE, Package, io::IoCapability};
use morrow_fs_directory_request_v1::{Action, Opened, Reply, Request as Frame, Response};
use morrow_fs_directory_v1::{DirectoryEntry, FsDirectoryPage, MAX_ENTRIES_PER_PAGE};
use serde::Deserialize;
use serde_json::{Value, json};
use zeroize::Zeroizing;

use crate::{Result, hex, plugin_endpoints::fixed_digest, pure_transform::Runtime};

pub(crate) const START: &str = "plugin_directory_start";
const MAX_ENTRIES: usize = 1024;
const MAX_METADATA_BYTES: u64 = 1024 * 1024;
const MAX_SUBMISSIONS: usize = 512;
const MAX_HISTORY: usize = 5;
type TaskResult<T> = std::result::Result<T, &'static str>;

pub(crate) fn handlers(package: &Package) -> &[String] {
    let manifest = package.manifest();
    if manifest.required_features.iter().any(|feature| feature == DIRECTORY_REQUEST_FEATURE)
        && manifest.budget.as_ref().is_some_and(|budget| budget.host_calls > 0)
        && package.io_capabilities().contains(&IoCapability::FileList)
        && let Some(declaration) = package.io_declaration()
    {
        &declaration.handlers
    } else { &[] }
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    submission: String,
    max_entries: usize,
    max_metadata_bytes: u64,
    timeout_ms: u64,
}

#[derive(Default)]
struct Progress {
    entries: Option<usize>,
    metadata_bytes: u64,
    listed: usize,
    pages: u64,
    stop: Option<&'static str>,
}

struct Control {
    progress: Mutex<Progress>,
    deadline: Instant,
}

impl Control {
    fn progress(&self) -> MutexGuard<'_, Progress> {
        self.progress.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
    }

    fn check(&self) -> TaskResult<()> {
        if let Some(reason) = self.progress().stop { return Err(reason); }
        if Instant::now() >= self.deadline { return Err("expired"); }
        Ok(())
    }

    fn stop(&self, reason: &'static str) {
        let mut progress = self.progress();
        if progress.stop.is_none() || reason == "revoked" { progress.stop = Some(reason); }
    }
}

struct Capture {
    entries: Vec<DirectoryEntry>,
    metadata_bytes: u64,
}

#[cfg(unix)]
fn capture(source: File, max_entries: usize, max_bytes: u64, control: &Control) -> TaskResult<Capture> {
    use morrow_fs_directory_v1::{EntryKind, NameEncoding};
    use sha2::{Digest, Sha256};
    use std::{ffi::CStr, io::ErrorKind, mem::MaybeUninit, os::fd::{AsRawFd, IntoRawFd}, ptr::NonNull};

    struct Directory(NonNull<libc::DIR>);
    impl Drop for Directory {
        fn drop(&mut self) {
            // SAFETY: fdopendir created this stream and owns its descriptor.
            unsafe { libc::closedir(self.0.as_ptr()); }
        }
    }
    control.check()?;
    if !source.metadata().map_err(|_| "source")?.is_dir() { return Err("source"); }
    // SAFETY: source is uniquely used by this task. On success the DIR owns it.
    let stream = NonNull::new(unsafe { libc::fdopendir(source.as_raw_fd()) }).ok_or("source")?;
    let fd = source.into_raw_fd();
    let stream = Directory(stream);
    let mut secret = Zeroizing::new([0_u8; 32]);
    getrandom::fill(&mut *secret).map_err(|_| "source")?;
    let mut captured = Capture { entries: Vec::new(), metadata_bytes: 0 };
    let mut names = BTreeSet::new();
    loop {
        control.check()?;
        // SAFETY: this is the worker's private stream, and errno is thread-local.
        let entry = unsafe {
            *libc::__errno_location() = 0;
            libc::readdir(stream.0.as_ptr())
        };
        if entry.is_null() {
            let error = std::io::Error::last_os_error();
            if error.raw_os_error() == Some(0) { break; }
            if error.kind() == ErrorKind::Interrupted { continue; }
            return Err("source");
        }
        // SAFETY: the latest readdir entry owns a NUL-terminated d_name
        // valid until the next readdir on this stream.
        let name = unsafe { CStr::from_ptr((*entry).d_name.as_ptr()) };
        let bytes = name.to_bytes();
        if bytes == b"." || bytes == b".." { continue; }
        if captured.entries.len() >= max_entries { return Err("quota"); }
        // Charge both native and retained name bytes as in the desktop broker.
        let metadata = captured.metadata_bytes + 128 + 2 * bytes.len() as u64;
        if metadata > max_bytes { return Err("quota"); }
        if !names.insert(bytes.to_vec()) { return Err("source"); }
        let mut stat = MaybeUninit::<libc::stat>::uninit();
        // SAFETY: the descriptor is live, name is one enumerated component,
        // and fstatat initializes stat on success without following symlinks.
        if unsafe { libc::fstatat(fd, name.as_ptr(), stat.as_mut_ptr(), libc::AT_SYMLINK_NOFOLLOW) } != 0 {
            return Err("source");
        }
        let stat = unsafe { stat.assume_init() };
        let kind = match stat.st_mode & libc::S_IFMT {
            libc::S_IFREG => EntryKind::File,
            libc::S_IFDIR => EntryKind::Directory,
            _ => EntryKind::Other,
        };
        let length = if kind == EntryKind::File { Some(u64::try_from(stat.st_size).map_err(|_| "source")?) }
            else { None };
        let mut identity = Sha256::new();
        identity.update(*secret);
        identity.update(bytes);
        let item = DirectoryEntry {
            entry_id: identity.finalize().into(), name: bytes.to_vec(), encoding: NameEncoding::Utf8,
            kind, logical_length: length,
        };
        item.as_ref().validate().map_err(|_| "source")?;
        captured.entries.push(item);
        captured.metadata_bytes = metadata;
    }
    control.check()?;
    captured.entries.sort_unstable_by(|left, right| left.name.cmp(&right.name));
    Ok(captured)
}

#[cfg(not(unix))]
fn capture(_source: File, _max_entries: usize, _max_bytes: u64, _control: &Control) -> TaskResult<Capture> {
    Err("source")
}

fn identity() -> TaskResult<[u8; 32]> {
    let mut value = [0; 32];
    getrandom::fill(&mut value).map_err(|_| "source")?;
    if value == [0; 32] { return Err("source"); }
    Ok(value)
}

struct Budget {
    max_job_bytes: u64,
    total_bytes: u64,
    calls: usize,
}

fn run_guest(guest: &Runtime, captured: Capture, budget: Budget, control: &Control) -> TaskResult<()> {
    let epoch = identity()?;
    let nomination = identity()?;
    let initial = Frame::new(nomination, identity()?, Action::Open).map_err(|_| "guest")?;
    let mut seen = BTreeSet::new();
    let mut opened = false;
    let mut terminal = false;
    let mut advanced = false;
    let mut cancelled = false;
    let mut position = 0_usize;
    let mut pages = 0_u64;
    let mut last = None;
    let limit = budget.max_job_bytes.min(budget.total_bytes.saturating_sub(captured.metadata_bytes));
    let mut remaining = limit.checked_sub(initial.wire().len() as u64).ok_or("quota")?;
    let mut fault = None;
    let returned = guest.run_directory(initial.wire(), &mut |wire| {
        let reply: TaskResult<Vec<u8>> = (|| {
            control.check()?;
            if seen.len() >= budget.calls { return Err("quota"); }
            let request = Frame::decode(wire).map_err(|_| "guest")?;
            if terminal || request.nomination_ref() != nomination || !seen.insert(request.nonce()) {
                return Err("guest");
            }
            let reply = match request.action() {
                Action::Open if !opened && wire == initial.wire() => {
                    opened = true;
                    Reply::Opened(Opened { selection_epoch: epoch, page_sequence: 1,
                        after_entry_id: None, entries: captured.entries.len() as u32,
                        metadata_bytes: captured.metadata_bytes })
                }
                Action::Next { selection_epoch, page_sequence, after_entry_id }
                    if opened && selection_epoch == epoch && page_sequence == pages + 1
                        && after_entry_id == position.checked_sub(1).map(|index| captured.entries[index].entry_id) =>
                {
                    let end = (position + MAX_ENTRIES_PER_PAGE).min(captured.entries.len());
                    let page = FsDirectoryPage {
                        selection_epoch: epoch, page_sequence, entries: captured.entries[position..end].to_vec(),
                        terminal: end == captured.entries.len(),
                    };
                    terminal = page.terminal;
                    position = end;
                    pages += 1;
                    Reply::Page(page)
                }
                Action::Finish { selection_epoch } if opened && selection_epoch == epoch => {
                    terminal = true;
                    Reply::Finished
                }
                Action::Cancel { selection_epoch } if opened && selection_epoch == epoch => {
                    terminal = true;
                    cancelled = true;
                    Reply::Cancelled
                }
                _ => return Err("guest"),
            };
            let response = Response::new(&request, reply).and_then(|response| response.encode()).map_err(|_| "guest")?;
            remaining = remaining.checked_sub((wire.len() + response.len()) as u64).ok_or("quota")?;
            control.check()?;
            advanced |= !matches!(request.action(), Action::Open);
            let mut progress = control.progress();
            progress.listed = position;
            progress.pages = pages;
            last = Some(Zeroizing::new(response.clone()));
            Ok(response)
        })();
        reply.map_err(|error| { fault = Some(error); error.into() })
    }).map(Zeroizing::new);
    control.check()?;
    if let Some(failure) = fault { return Err(failure); }
    let response_matches = match (returned, last) {
        (Ok(output), Some(sent)) => output.as_slice() == sent.as_slice(),
        _ => false,
    };
    if !opened || !response_matches {
        return Err(if advanced { "unknown" } else { "guest" });
    }
    if cancelled { return Err("cancelled"); }
    Ok(())
}

struct Job {
    submission: String,
    package_id: String,
    control: Arc<Control>,
    worker: Option<JoinHandle<TaskResult<()>>>,
    result: Option<TaskResult<()>>,
}

impl Job {
    fn refresh(&mut self) {
        if self.worker.as_ref().is_some_and(JoinHandle::is_finished)
            && let Some(worker) = self.worker.take()
        {
            self.result = Some(worker.join().unwrap_or(Err("unknown")));
        }
        if self.result == Some(Ok(())) && let Some(reason) = self.control.progress().stop {
            self.result = Some(Err(reason));
        }
    }

    fn snapshot(&self) -> Value {
        let progress = self.control.progress();
        let phase = match self.result {
            Some(Ok(())) => "completed",
            Some(Err(reason)) => reason,
            None if progress.stop.is_some() || Instant::now() >= self.control.deadline => "stopping",
            None if progress.entries.is_some() => "running",
            None => "capturing",
        };
        json!({
            "submission": self.submission, "phase": phase, "terminal": self.result.is_some(),
            "entries": progress.entries, "metadataBytes": progress.metadata_bytes,
            "listed": progress.listed, "pages": progress.pages,
        })
    }
}

impl Drop for Job {
    fn drop(&mut self) { self.control.stop("cancelled"); }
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
            job.control.stop("revoked");
            job.refresh();
        }
    }

    pub(crate) fn start(&mut self, package: Package, handler: &str, request: Request, folder: File) -> Result<Value> {
        if self.occupied() { return Err("PluginDirectoryJobActive".into()); }
        let key = fixed_digest(&request.submission).map_err(|_| "PluginDirectorySubmissionInvalid")?;
        if self.seen.contains(&key) { return Err("PluginDirectorySubmissionUsed".into()); }
        if self.seen.len() >= MAX_SUBMISSIONS { return Err("PluginDirectorySessionLimit".into()); }
        if !handlers(&package).iter().any(|name| name == handler) { return Err("PluginDirectoryHandlerChanged".into()); }
        let declared = package.io_declaration().and_then(|value| value.budget.as_ref()).ok_or("PluginIoRuntimeUnavailable")?;
        if request.max_entries > MAX_ENTRIES || request.max_metadata_bytes > MAX_METADATA_BYTES
            || request.timeout_ms == 0 || request.timeout_ms > declared.max_duration_ms.min(30_000)
        {
            return Err("PluginDirectoryOptionsInvalid".into());
        }
        let budget = Budget { max_job_bytes: declared.max_job_bytes, total_bytes: declared.max_bytes,
            calls: package.manifest().budget.as_ref().ok_or("PluginIoRuntimeUnavailable")?.host_calls as usize };
        let ceiling = request.max_metadata_bytes.min(budget.max_job_bytes);
        let package_id = package.manifest().package_id.clone();
        let guest = Runtime::new_directory(package)?;
        let control = Arc::new(Control { progress: Mutex::default(),
            deadline: Instant::now() + Duration::from_millis(request.timeout_ms) });
        let worker_control = Arc::clone(&control);
        let worker = thread::Builder::new().name("morrow-directory-task".into()).spawn(move || {
            let captured = capture(folder, request.max_entries, ceiling, &worker_control)?;
            {
                let mut progress = worker_control.progress();
                progress.entries = Some(captured.entries.len());
                progress.metadata_bytes = captured.metadata_bytes;
            }
            run_guest(&guest, captured, budget, &worker_control)
        }).map_err(|_| "PluginDirectoryWorkerUnavailable")?;
        self.seen.insert(key);
        self.job = Some(Job { submission: hex(&key), package_id, worker: Some(worker), result: None, control });
        Ok(self.snapshot(false))
    }

    fn snapshot(&self, other_session: bool) -> Value {
        json!({"job": self.job.as_ref().map(Job::snapshot), "history": self.history, "otherSession": other_session})
    }

    pub(crate) fn control(&mut self, action: &str, request: Request, other_session: bool) -> Result<Value> {
        if let Some(job) = self.job.as_mut() { job.refresh(); }
        if action == "plugin_directory_status" { return Ok(self.snapshot(other_session)); }
        let job = self.job.as_mut().filter(|job| job.submission == request.submission).ok_or("PluginDirectoryJobChanged")?;
        match action {
            "plugin_directory_cancel" if job.result.is_none() => job.control.stop("cancelled"),
            "plugin_directory_cancel" => {}
            "plugin_directory_acknowledge" => {
                if job.result.is_none() { return Err("PluginDirectoryJobPending".into()); }
                self.history.push_front(job.snapshot());
                self.history.truncate(MAX_HISTORY);
                self.job = None;
            }
            _ => return Err("UnknownPluginAction".into()),
        }
        Ok(self.snapshot(other_session))
    }
}
