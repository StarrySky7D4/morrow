//! Nonrecursive observation of the directory already selected by the system picker.
use std::{collections::VecDeque, fs::File};

use morrow_fs_watch_v1::Change;

type Result<T> = std::result::Result<T, &'static str>;

#[cfg(any(target_os = "linux", target_env = "ohos"))]
mod linux {
    use super::*;
    use morrow_fs_watch_v1::Kind;
    use std::{
        collections::BTreeMap,
        ffi::{CStr, CString},
        io::{self, ErrorKind},
        mem::MaybeUninit,
        os::fd::{AsRawFd, FromRawFd, IntoRawFd, OwnedFd},
        ptr::NonNull,
        time::{Duration, Instant},
    };

    const TERMINAL: u32 = libc::IN_Q_OVERFLOW | libc::IN_UNMOUNT | libc::IN_DELETE_SELF
        | libc::IN_MOVE_SELF | libc::IN_IGNORED;
    const CHANGES: u32 = libc::IN_CREATE | libc::IN_DELETE | libc::IN_MODIFY | libc::IN_ATTRIB
        | libc::IN_MOVED_FROM | libc::IN_MOVED_TO;
    const SNAPSHOT_INTERVAL: Duration = Duration::from_millis(500);
    const MAX_SNAPSHOT_ENTRIES: usize = 4096;
    const APPEARED: u8 = 1;
    const DISAPPEARED: u8 = 2;
    const ALTERED: u8 = 4;

    struct Directory(NonNull<libc::DIR>);

    impl Drop for Directory {
        fn drop(&mut self) { unsafe { libc::closedir(self.0.as_ptr()); } }
    }

    #[derive(PartialEq, Eq)]
    struct Entry {
        device: u64,
        inode: u64,
        mode: u32,
        content: Option<(i64, i64, i64, i64, i64)>,
    }

    type Snapshot = BTreeMap<Vec<u8>, Entry>;

    struct Comparison {
        baseline: Snapshot,
        native_changes: BTreeMap<Vec<u8>, u8>,
        next: Instant,
    }

    pub(crate) struct NativeWatch {
        events: OwnedFd,
        watch: i32,
        directory: Directory,
        comparison: Option<Comparison>,
    }

    impl NativeWatch {
        pub(crate) fn open(folder: File) -> Result<Self> {
            if !folder.metadata().map_err(|_| "openFailed")?.is_dir() {
                return Err("openFailed");
            }
            let flags = unsafe { libc::fcntl(folder.as_raw_fd(), libc::F_GETFL) };
            if flags < 0 || flags & libc::O_ACCMODE != libc::O_RDONLY {
                return Err("openFailed");
            }
            let fd = unsafe { libc::inotify_init1(libc::IN_NONBLOCK | libc::IN_CLOEXEC) };
            if fd < 0 { return Err("openFailed"); }
            let events = unsafe { OwnedFd::from_raw_fd(fd) };
            // The live descriptor pins the picked object. Never resolve a UI path or
            // an event name into a second file or directory.
            let path = CString::new(format!("/proc/self/fd/{}", folder.as_raw_fd()))
                .map_err(|_| "openFailed")?;
            let watch = unsafe {
                libc::inotify_add_watch(events.as_raw_fd(), path.as_ptr(),
                    CHANGES | libc::IN_DELETE_SELF | libc::IN_MOVE_SELF | libc::IN_ONLYDIR)
            };
            if watch < 0 { return Err("openFailed"); }
            let stream = NonNull::new(unsafe { libc::fdopendir(folder.as_raw_fd()) }).ok_or("openFailed")?;
            let _descriptor_owned_by_stream = folder.into_raw_fd();
            Ok(Self { events, watch, directory: Directory(stream), comparison: None })
        }

        pub(crate) fn prime(&mut self, charge: impl FnMut(u64) -> Result<()>) -> Result<()> {
            let baseline = self.snapshot(charge)?.ok_or("gap")?;
            self.comparison = Some(Comparison {
                baseline, native_changes: BTreeMap::new(), next: Instant::now() + SNAPSHOT_INTERVAL,
            });
            Ok(())
        }

        fn snapshot(&self, mut charge: impl FnMut(u64) -> Result<()>) -> Result<Option<Snapshot>> {
            let stream = self.directory.0.as_ptr();
            let descriptor = unsafe { libc::dirfd(stream) };
            if descriptor < 0 { return Err("gap"); }
            unsafe { libc::rewinddir(stream); }
            let mut snapshot = BTreeMap::new();
            loop {
                charge(0)?;
                let dirent = unsafe {
                    *libc::__errno_location() = 0;
                    libc::readdir(stream)
                };
                if dirent.is_null() {
                    return match io::Error::last_os_error().raw_os_error() {
                        Some(0) => Ok(Some(snapshot)),
                        Some(libc::EINTR) => Ok(None),
                        _ => Err("gap"),
                    };
                }
                let name = unsafe { CStr::from_ptr((*dirent).d_name.as_ptr()) };
                let bytes = name.to_bytes();
                if bytes == b"." || bytes == b".." { continue; }
                if snapshot.len() >= MAX_SNAPSHOT_ENTRIES { return Err("limited"); }
                charge(128 + 2 * bytes.len() as u64)?;
                let name_utf16_le = encode_name(bytes)?;
                let mut state = MaybeUninit::<libc::stat>::uninit();
                if unsafe { libc::fstatat(descriptor, name.as_ptr(), state.as_mut_ptr(), libc::AT_SYMLINK_NOFOLLOW) } != 0 {
                    return match io::Error::last_os_error().raw_os_error() {
                        Some(libc::EINTR | libc::ENOENT) => Ok(None),
                        _ => Err("gap"),
                    };
                }
                let state = unsafe { state.assume_init() };
                // A child's activity can alter its parent directory timestamps.
                // Ignore directory size and times so the observation stays nonrecursive.
                let content = (state.st_mode & libc::S_IFMT != libc::S_IFDIR).then_some((
                    state.st_size, state.st_mtime, state.st_mtime_nsec, state.st_ctime, state.st_ctime_nsec,
                ));
                let entry = Entry { device: state.st_dev, inode: state.st_ino, mode: state.st_mode, content };
                if snapshot.insert(name_utf16_le, entry).is_some() { return Err("gap"); }
            }
        }

        pub(crate) fn observe(&mut self, wait_ms: i32, charge: impl FnMut(u64) -> Result<()>) -> Result<Option<VecDeque<Change>>> {
            let mut pending = self.poll(wait_ms)?.unwrap_or_default();
            if self.comparison.as_ref().is_some_and(|state| Instant::now() >= state.next) {
                let snapshot = self.snapshot(charge)?;
                if let Some(changes) = self.poll(0)? { pending.extend(changes); }
                if let Some(state) = self.comparison.as_mut() {
                    state.mark_native(&pending);
                    state.next = Instant::now() + SNAPSHOT_INTERVAL;
                    if let Some(snapshot) = snapshot {
                        state.reconcile(snapshot, &mut pending);
                    }
                }
            } else if let Some(state) = self.comparison.as_mut() {
                state.mark_native(&pending);
            }
            Ok((!pending.is_empty()).then_some(pending))
        }

        pub(crate) fn poll(&self, wait_ms: i32) -> Result<Option<VecDeque<Change>>> {
            let mut poll = libc::pollfd { fd: self.events.as_raw_fd(), events: libc::POLLIN, revents: 0 };
            let ready = unsafe { libc::poll(&mut poll, 1, wait_ms) };
            if ready == 0 { return Ok(None); }
            if ready < 0 {
                return if io::Error::last_os_error().kind() == ErrorKind::Interrupted {
                    Ok(None)
                } else { Err("observationFailed") };
            }
            if poll.revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL) != 0 {
                return Err("observationFailed");
            }
            let mut buffer = [0u8; 16 * 1024];
            let count = unsafe { libc::read(poll.fd, buffer.as_mut_ptr().cast(), buffer.len()) };
            if count < 0 {
                return match io::Error::last_os_error().kind() {
                    ErrorKind::WouldBlock | ErrorKind::Interrupted => Ok(None),
                    _ => Err("observationFailed"),
                };
            }
            if count == 0 { return Err("observationFailed"); }
            parse(&buffer[..count as usize], self.watch).map(Some)
        }
    }

    impl Comparison {
        fn mark_native(&mut self, changes: &VecDeque<Change>) {
            for change in changes {
                let flag = match change.kind {
                    Kind::Added | Kind::RenameNewName => APPEARED,
                    Kind::Removed | Kind::RenameOldName => DISAPPEARED,
                    Kind::Modified => ALTERED,
                };
                *self.native_changes.entry(change.name_utf16_le.clone()).or_default() |= flag;
            }
        }

        fn reconcile(&mut self, current: Snapshot, out: &mut VecDeque<Change>) {
            for name in self.baseline.keys().filter(|name| !current.contains_key(*name)) {
                if self.native_changes.get(name).copied().unwrap_or(0) & DISAPPEARED == 0 {
                    out.push_back(Change { kind: Kind::Removed, name_utf16_le: name.clone() });
                }
            }
            for (name, entry) in &current {
                let seen = self.native_changes.get(name).copied().unwrap_or(0);
                let kind = match self.baseline.get(name) {
                    None if seen & APPEARED == 0 => Kind::Added,
                    Some(previous) if previous != entry && seen == 0 => Kind::Modified,
                    _ => continue,
                };
                out.push_back(Change { kind, name_utf16_le: name.clone() });
            }
            self.baseline = current;
            self.native_changes.clear();
        }
    }

    fn encode_name(bytes: &[u8]) -> Result<Vec<u8>> {
        let name = std::str::from_utf8(bytes).map_err(|_| "gap")?;
        if name.is_empty() || matches!(name, "." | "..") || name.contains(['/', '\\', ':']) {
            return Err("gap");
        }
        Ok(name.encode_utf16().flat_map(u16::to_le_bytes).collect())
    }

    fn parse(mut buffer: &[u8], expected_watch: i32) -> Result<VecDeque<Change>> {
        let mut changes = VecDeque::new();
        while !buffer.is_empty() {
            let (header, rest) = buffer.split_at_checked(16).ok_or("gap")?;
            let watch = i32::from_ne_bytes(header[..4].try_into().unwrap());
            let mask = u32::from_ne_bytes(header[4..8].try_into().unwrap());
            let length = u32::from_ne_bytes(header[12..16].try_into().unwrap()) as usize;
            let (name, rest) = rest.split_at_checked(length).ok_or("gap")?;
            if watch != expected_watch || mask & TERMINAL != 0 {
                return Err("gap");
            }
            let end = name.iter().position(|&byte| byte == 0).ok_or("gap")?;
            let name_utf16_le = encode_name(&name[..end])?;
            let kind = match mask & CHANGES {
                libc::IN_MOVED_FROM => Kind::RenameOldName,
                libc::IN_MOVED_TO => Kind::RenameNewName,
                libc::IN_CREATE => Kind::Added,
                libc::IN_DELETE => Kind::Removed,
                mask if mask & (libc::IN_MODIFY | libc::IN_ATTRIB) != 0 => Kind::Modified,
                _ => return Err("gap"),
            };
            changes.push_back(Change { kind, name_utf16_le });
            buffer = rest;
        }
        Ok(changes)
    }
}

#[cfg(any(target_os = "linux", target_env = "ohos"))]
pub(crate) use linux::NativeWatch;

#[cfg(not(any(target_os = "linux", target_env = "ohos")))]
pub(crate) struct NativeWatch;

#[cfg(not(any(target_os = "linux", target_env = "ohos")))]
impl NativeWatch {
    pub(crate) fn open(_: File) -> Result<Self> { Err("openFailed") }
    pub(crate) fn prime(&mut self, _: impl FnMut(u64) -> Result<()>) -> Result<()> { Err("openFailed") }
    pub(crate) fn observe(&mut self, _: i32, _: impl FnMut(u64) -> Result<()>) -> Result<Option<VecDeque<Change>>> {
        Err("observationFailed")
    }
}
