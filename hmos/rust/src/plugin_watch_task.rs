use std::{
    collections::{BTreeSet, VecDeque},
    fs::File,
    sync::{Arc, Mutex, MutexGuard},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

use morrow_core::plugin_package::Package;
use morrow_fs_watch_v1::{
    Batch, Change, End, MAX_CHANGES,
    state::{ClientState, Limits},
    wire_digest,
};
use serde::Deserialize;
use serde_json::{Value, json};
use zeroize::Zeroizing;

use crate::{Result, err, hex, plugin_endpoints::fixed_digest, plugin_watch_native::NativeWatch, pure_transform::Runtime};

pub(crate) const START: &str = "plugin_watch_start";
const MAX_SUBMISSIONS: usize = 1024;
const MAX_HISTORY: usize = 5;
const POLL_MS: i32 = 25;
type TaskResult<T> = std::result::Result<T, &'static str>;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    submission: String,
    folder: String,
    max_frames: u32,
    max_wire_bytes: u64,
    window_ms: u64,
}

#[derive(Default)]
struct Progress {
    armed: bool,
    stop: Option<&'static str>,
    charged_bytes: u64,
    frames: usize,
    changes: usize,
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

struct Delivery {
    sequence: u64,
    changes: usize,
    wire: Zeroizing<Vec<u8>>,
}

impl Delivery {
    fn summary(&self) -> Value {
        json!({"sequence": self.sequence, "changes": self.changes, "bytes": self.wire.len(),
            "digest": hex(&wire_digest(&self.wire))})
    }
}

struct Recorder {
    epoch: [u8; 32],
    limits: Limits,
    client: ClientState,
    io_bytes_left: u64,
    fuel: u64,
    host_calls: u32,
    deliveries: Vec<Delivery>,
}

impl Recorder {
    fn charge(&mut self, bytes: u64) -> TaskResult<()> {
        self.io_bytes_left = self.io_bytes_left.checked_sub(bytes).ok_or("limited")?;
        Ok(())
    }

    fn deliver(&mut self, runtime: &Runtime, control: &Control, changes: Vec<Change>, end: End) -> TaskResult<()> {
        control.check()?;
        let sequence = self.client.usage().frames as u64 + 1;
        let changes_count = changes.len();
        let wire = Zeroizing::new(Batch { watch_epoch: self.epoch, sequence, changes, end }
            .encode().map_err(|_| "gap")?);
        if self.client.usage().wire_bytes + wire.len() as u64 > self.limits.wire_bytes
            || self.host_calls < 2 || self.fuel == 0
        {
            return Err("limited");
        }
        self.charge(wire.len() as u64 * 4)?;
        self.client.receive(&wire).map_err(|_| "unknown")?;
        control.progress().charged_bytes = self.client.usage().wire_bytes;
        let digest = wire_digest(&wire);
        control.check()?;
        self.host_calls -= 2;
        let (returned, remaining) = runtime.run_watch_frame(&wire, self.fuel).map_err(|_| "unknown")?;
        let returned = Zeroizing::new(returned);
        control.check()?;
        if returned.as_slice() != wire.as_slice() || remaining > self.fuel {
            return Err("unknown");
        }
        self.fuel = remaining;
        self.client.acknowledge(sequence, digest).map_err(|_| "unknown")?;
        self.deliveries.push(Delivery { sequence, changes: changes_count, wire });
        let mut progress = control.progress();
        progress.frames = self.deliveries.len();
        progress.changes += changes_count;
        Ok(())
    }

    fn observe(
        &mut self, runtime: &Runtime, control: &Control,
        mut poll: impl FnMut(i32, &mut Self) -> TaskResult<Option<VecDeque<Change>>>,
    ) -> TaskResult<()> {
        control.progress().armed = true;
        let mut pending = VecDeque::new();
        while self.client.usage().frames < self.limits.frames {
            control.check()?;
            if self.client.usage().wire_bytes >= self.limits.wire_bytes
                || self.host_calls < 2 || self.fuel == 0
            {
                return Err("limited");
            }
            if pending.is_empty() {
                self.charge(128)?;
                let wait = control.deadline.saturating_duration_since(Instant::now()).as_millis()
                    .clamp(1, POLL_MS as u128) as i32;
                let observed = poll(wait, self);
                control.check()?;
                pending = match observed {
                    Ok(Some(changes)) => changes,
                    Ok(None) => continue,
                    Err(reason @ ("gap" | "observationFailed")) => {
                        let end = if reason == "gap" { End::Gap } else { End::ObservationFailed };
                        match self.deliver(runtime, control, vec![], end) {
                            Ok(()) | Err("limited") => return Err(reason),
                            Err(problem) => return Err(problem),
                        }
                    }
                    Err(reason) => return Err(reason),
                };
            }
            if !pending.is_empty() {
                let count = pending.len().min(MAX_CHANGES);
                self.deliver(runtime, control, pending.drain(..count).collect(), End::Continue)?;
            }
        }
        Ok(())
    }
}

struct Finished {
    phase: &'static str,
    deliveries: Vec<Delivery>,
}

struct Job {
    submission: String,
    package_id: String,
    handler: String,
    folder: String,
    control: Arc<Control>,
    worker: Option<JoinHandle<Finished>>,
    result: Option<Finished>,
    reviewed: bool,
}

impl Job {
    fn refresh(&mut self) {
        if self.worker.as_ref().is_some_and(JoinHandle::is_finished)
            && let Some(worker) = self.worker.take()
        {
            self.result = Some(worker.join().unwrap_or(Finished { phase: "unknown", deliveries: vec![] }));
        }
    }

    fn snapshot(&self, include_batches: bool) -> Value {
        let progress = self.control.progress();
        let phase = match &self.result {
            Some(result) => result.phase,
            None if progress.stop.is_some() || Instant::now() >= self.control.deadline => "stopping",
            None if progress.armed => "observing",
            None => "opening",
        };
        let mut value = json!({
            "submission": self.submission, "packageId": self.package_id, "handler": self.handler, "folder": self.folder,
            "phase": phase, "terminal": self.result.is_some(), "reviewed": self.reviewed,
            "frames": progress.frames, "changes": progress.changes, "chargedBytes": progress.charged_bytes,
        });
        if include_batches && self.reviewed && let Some(result) = &self.result {
            value["batches"] = json!(result.deliveries.iter().map(Delivery::summary).collect::<Vec<_>>());
        }
        value
    }
}

impl Drop for Job {
    fn drop(&mut self) {
        if let Some(worker) = self.worker.take() {
            self.control.stop("cancelled");
            let _ = worker.join();
        }
    }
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
            job.refresh();
            if job.result.is_none() { job.control.stop("revoked"); }
        }
    }

    pub(crate) fn start(&mut self, package: Package, handler: &str, request: Request, folder: File) -> Result<Value> {
        if self.occupied() { return Err("PluginWatchJobActive".into()); }
        let submission = fixed_digest(&request.submission).map_err(|_| "PluginWatchSubmissionInvalid")?;
        if self.seen.contains(&submission) { return Err("PluginWatchSubmissionUsed".into()); }
        if self.seen.len() >= MAX_SUBMISSIONS { return Err("PluginWatchSessionLimit".into()); }
        let declared = package.fs_watch_declaration().ok_or("PluginWatchGuestInvalid")?;
        if !declared.handlers.iter().any(|name| name == handler) { return Err("PluginWatchHandlerChanged".into()); }
        if request.max_frames == 0 || request.max_frames > declared.max_frames
            || request.max_wire_bytes == 0 || request.max_wire_bytes > declared.max_wire_bytes
            || request.window_ms == 0 || request.window_ms > declared.max_window_ms
            || request.folder.len() > 1024 || request.folder.chars().any(char::is_control)
        {
            return Err("PluginWatchOptionsInvalid".into());
        }
        let io = package.io_declaration().and_then(|value| value.budget.as_ref()).ok_or("PluginWatchGuestInvalid")?;
        let execution = package.manifest().budget.as_ref().ok_or("PluginWatchGuestInvalid")?;
        if io.max_resources < 2 { return Err("PluginWatchResourcesRequired".into()); }
        let mut epoch = [0; 32];
        getrandom::fill(&mut epoch).map_err(err)?;
        let limits = Limits {
            frames: request.max_frames, changes: request.max_frames * MAX_CHANGES as u32,
            wire_bytes: request.max_wire_bytes,
        };
        let mut recorder = Recorder {
            client: ClientState::new(epoch, limits).map_err(err)?,
            epoch, limits, io_bytes_left: io.max_job_bytes.min(io.max_bytes),
            fuel: execution.fuel, host_calls: execution.host_calls, deliveries: vec![],
        };
        let package_id = package.manifest().package_id.clone();
        let runtime = Runtime::new_watch(package)?;
        let control = Arc::new(Control {
            progress: Mutex::default(),
            deadline: Instant::now() + Duration::from_millis(request.window_ms),
        });
        let worker_control = Arc::clone(&control);
        let worker = thread::Builder::new().name("morrow-directory-watch".into()).spawn(move || {
            let observed = worker_control.check().and_then(|()| NativeWatch::open(folder))
                .and_then(|mut native| {
                    native.prime(|bytes| {
                        worker_control.check()?;
                        recorder.charge(bytes)
                    })?;
                    recorder.observe(&runtime, &worker_control, |wait, recorder| {
                        native.observe(wait, |bytes| {
                            worker_control.check()?;
                            recorder.charge(bytes)
                        })
                    })
                });
            Finished { phase: observed.err().unwrap_or("completed"), deliveries: recorder.deliveries }
        }).map_err(|_| "PluginWatchWorkerUnavailable")?;
        self.seen.insert(submission);
        self.job = Some(Job {
            submission: hex(&submission), package_id, handler: handler.into(), folder: request.folder,
            control, worker: Some(worker), result: None, reviewed: false,
        });
        Ok(self.snapshot(false))
    }

    fn snapshot(&self, other_session: bool) -> Value {
        json!({"job": self.job.as_ref().map(|job| job.snapshot(true)), "history": self.history, "otherSession": other_session})
    }

    pub(crate) fn control(&mut self, action: &str, request: Request, other_session: bool) -> Result<Value> {
        if let Some(job) = self.job.as_mut() { job.refresh(); }
        if action == "plugin_watch_status" { return Ok(self.snapshot(other_session)); }
        let job = self.job.as_mut().filter(|job| job.submission == request.submission).ok_or("PluginWatchJobChanged")?;
        match action {
            "plugin_watch_cancel" => {
                if job.result.is_none() { job.control.stop("cancelled"); }
            }
            "plugin_watch_read" => {
                if job.result.is_none() { return Err("PluginWatchPending".into()); }
                job.reviewed = true;
            }
            "plugin_watch_acknowledge" => {
                if !job.reviewed { return Err("PluginWatchReviewRequired".into()); }
                self.history.push_front(job.snapshot(false));
                self.history.truncate(MAX_HISTORY);
                self.job = None;
            }
            _ => return Err("UnknownPluginAction".into()),
        }
        Ok(self.snapshot(other_session))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Engine, Reply};
    use morrow_fs_watch_v1::Kind;

    const WINDOWS_SOURCE_GUEST: &[u8] = include_bytes!("../tests/fixtures/watch/rust-watch.mplugin");

    #[test]
    fn windows_source_guest_echoes_ordered_observations_and_a_gap_without_names() {
        let package = Package::decode(WINDOWS_SOURCE_GUEST).unwrap();
        let runtime = Runtime::new_watch(package).unwrap();
        let epoch = [8; 32];
        let limits = Limits { frames: 4, changes: 512, wire_bytes: 8192 };
        let mut recorder = Recorder {
            epoch, limits, client: ClientState::new(epoch, limits).unwrap(),
            io_bytes_left: 8192, fuel: 20_000_000, host_calls: 6, deliveries: vec![],
        };
        let control = Control { progress: Mutex::default(), deadline: Instant::now() + Duration::from_secs(5) };
        let mut batches = VecDeque::from([
            VecDeque::from([Change {
                kind: Kind::RenameOldName, name_utf16_le: "原稿.txt".encode_utf16().flat_map(u16::to_le_bytes).collect(),
            }]),
            VecDeque::from([Change {
                kind: Kind::RenameNewName, name_utf16_le: "新稿.txt".encode_utf16().flat_map(u16::to_le_bytes).collect(),
            }]),
        ]);
        assert_eq!(recorder.observe(&runtime, &control, |_, _| batches.pop_front().map(Some).ok_or("gap")), Err("gap"));
        let packets = recorder.deliveries.iter().map(|delivery| Batch::decode(&delivery.wire).unwrap()).collect::<Vec<_>>();
        assert_eq!(packets.iter().map(|batch| batch.sequence).collect::<Vec<_>>(), [1, 2, 3]);
        assert_eq!(packets[0].changes[0].kind, Kind::RenameOldName);
        assert_eq!(packets[1].changes[0].kind, Kind::RenameNewName);
        assert_eq!(packets[2].end, End::Gap);
        assert!(packets[2].changes.is_empty());
        assert_eq!(recorder.host_calls, 0);
        assert!(recorder.fuel < 20_000_000);
        assert_eq!(control.progress().frames, 3);
    }

    fn dispatch(engine: &mut Engine, action: &str, plugin: Value) -> Result<Reply> {
        engine.execute(serde_json::from_value(json!({"action": action, "plugin": plugin})).unwrap())
    }

    #[test]
    fn observations_require_both_approvals_and_release_the_slot_after_join_and_review() {
        let temp = tempfile::tempdir().unwrap();
        let path = temp.path().join("hmos-development.sqlite");
        let file = temp.path().join("not-a-folder");
        std::fs::write(&file, b"regular file").unwrap();
        let mut engine = Engine::open(&path).unwrap();
        let package = Package::decode(WINDOWS_SOURCE_GUEST).unwrap();
        let id = &package.manifest().package_id;
        let digest = hex(&package.digest());
        let import = serde_json::from_value(json!({"action":"plugin_import","plugin":{
            "id":id,"digest":digest,"revision":"0",
        }})).unwrap();
        let installed = engine.import_from(import, &mut &WINDOWS_SOURCE_GUEST[..]).unwrap().plugin.unwrap();
        let update = |engine: &mut Engine, action: &str, revision: &Value, fields: Value| {
            let mut args = fields;
            args["id"] = json!(id);
            args["digest"] = json!(digest);
            args["revision"] = revision.clone();
            dispatch(engine, action, args).unwrap().plugin.unwrap()["revision"].clone()
        };
        let enabled = update(&mut engine, "plugin_enable", &installed["revision"], json!({"enabled":true}));
        let listed = update(&mut engine, "plugin_io_approve", &enabled, json!({"approvedIo":["file-list"]}));
        let submission = "01".repeat(32);
        let start = |engine: &mut Engine, revision: &Value| {
            let request = serde_json::from_value(json!({"action": START, "plugin": {
                "id": id, "digest": digest, "revision": revision, "handler": "observe", "watchTask": {
                    "submission": submission, "folder": "fixture", "maxFrames": 2, "maxWireBytes": 4096, "windowMs": 5000
                }
            }})).unwrap();
            engine.start_plugin_file(request, File::open(&file).unwrap())
        };
        assert_eq!(start(&mut engine, &listed).err().unwrap(), "PluginWatchApprovalRequired");
        let watch = update(&mut engine, "plugin_watch_approve", &listed, json!({"watchApproved":true}));
        let unlisted = update(&mut engine, "plugin_io_approve", &watch, json!({"approvedIo":[]}));
        assert_eq!(start(&mut engine, &unlisted).err().unwrap(), "PluginWatchApprovalRequired");
        let ready = update(&mut engine, "plugin_io_approve", &unlisted, json!({"approvedIo":["file-list"]}));

        drop(engine);
        let mut engine = Engine::open(&path).unwrap();
        assert_eq!(start(&mut engine, &ready).unwrap().effect, "committed");
        let foreign = dispatch(&mut engine, "plugin_directory_status", json!({"directoryTask":{}})).unwrap().plugin.unwrap();
        assert_eq!(foreign["otherSession"], true);
        let control = |engine: &mut Engine, action: &str| dispatch(engine, action, json!({"watchTask":{"submission":submission}}));
        assert_eq!(control(&mut engine, "plugin_watch_acknowledge").err().unwrap(), "PluginWatchReviewRequired");
        let until = Instant::now() + Duration::from_secs(3);
        loop {
            let frame = control(&mut engine, "plugin_watch_status").unwrap().plugin.unwrap();
            if frame["job"]["terminal"] == true { break; }
            assert!(Instant::now() < until);
            thread::sleep(Duration::from_millis(5));
        }
        let reviewed = control(&mut engine, "plugin_watch_read").unwrap().plugin.unwrap();
        assert_eq!(reviewed["job"]["phase"], "openFailed");
        assert_eq!(reviewed["job"]["batches"], json!([]));
        let ended = control(&mut engine, "plugin_watch_acknowledge").unwrap().plugin.unwrap();
        assert_eq!(ended["job"], Value::Null);
        assert_eq!(ended["history"][0]["submission"], submission);
        assert_eq!(start(&mut engine, &ready).err().unwrap(), "PluginWatchSubmissionUsed");
    }
}
