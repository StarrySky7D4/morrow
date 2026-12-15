//! VFS registration, dispatch lifetime and path-level SQLite callbacks.
use super::{
    MAX_PATH, Role, State, callback,
    descriptor::reap_retired,
    file::{VfsFile, x_open},
    invalid, sqlite_runtime_admission,
};
use crate::{Error, Result, linux_storage::name};
use rusqlite::ffi;
use std::{
    cell::UnsafeCell,
    ffi::{CStr, CString, c_char, c_int, c_void},
    io,
    os::fd::AsRawFd,
    ptr,
    sync::{
        Arc, Mutex, OnceLock,
        atomic::{AtomicU64, AtomicUsize, Ordering},
    },
    time::{Duration, SystemTime, UNIX_EPOCH},
};

// Public SQLite has no VFS reference-count query. Unregistered names/dispatch
// allocations remain stable for possible named memory borrowers until exit.
// This is an explicit experimental process-lifetime availability ceiling, not
// a reclaimable cache. Reserve before runtime/state/file effects; never reset.
pub(super) const MAX_REGISTRATIONS: usize = 1024;
pub(super) static REGISTRATIONS: AtomicUsize = AtomicUsize::new(0);
static RETIRED_REGISTRATIONS: OnceLock<Mutex<Vec<StableVfs>>> = OnceLock::new();
pub(super) struct RegistrationSlot;
impl RegistrationSlot {
    pub(super) fn reserve() -> Result<Self> {
        REGISTRATIONS
            .fetch_update(Ordering::AcqRel, Ordering::Acquire, |count| {
                (count < MAX_REGISTRATIONS).then_some(count + 1)
            })
            .map_err(|_| Error::Limit)?;
        Ok(Self)
    }
}
impl Drop for RegistrationSlot {
    fn drop(&mut self) {
        REGISTRATIONS.fetch_sub(1, Ordering::AcqRel);
    }
}
static NEXT_VFS: AtomicU64 = AtomicU64::new(1);

pub(super) struct DispatchEntry {
    accepting_opens: bool,
    state: Option<Arc<State>>,
}
pub(super) struct DispatchContext {
    entry: Mutex<DispatchEntry>,
}
impl DispatchContext {
    pub(super) fn admit_open(
        &self,
    ) -> io::Result<(std::sync::MutexGuard<'_, DispatchEntry>, Arc<State>)> {
        let entry = self.entry.lock().map_err(|_| invalid())?;
        if !entry.accepting_opens {
            return Err(invalid());
        }
        let state = entry.state.clone().ok_or_else(invalid)?;
        // Hold the admission mutex through pMethods installation. Owner
        // retirement cannot close its main between this check and admission.
        Ok((entry, state))
    }
    fn clone_state(&self) -> io::Result<Arc<State>> {
        let entry = self.entry.lock().map_err(|_| invalid())?;
        entry.state.clone().ok_or_else(invalid)
    }
    fn disable_opens(&self) {
        self.entry
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .accepting_opens = false;
    }
    fn detach(&self) {
        let mut entry = self.entry.lock().unwrap_or_else(|e| e.into_inner());
        entry.accepting_opens = false;
        entry.state = None;
    }
}
// pAppData now targets the lifetime-stable dispatch context, not a State that
// a named :memory: SQLite connection can outlive. Every callback acquires its
// own Arc before the live context can detach; file callbacks already own Arcs.
pub(super) unsafe fn state(vfs: *mut ffi::sqlite3_vfs) -> io::Result<Arc<State>> {
    unsafe { &*(*vfs).pAppData.cast::<DispatchContext>() }.clone_state()
}

pub(super) unsafe extern "C" fn x_delete(
    vfs: *mut ffi::sqlite3_vfs,
    path: *const c_char,
    sync: c_int,
) -> c_int {
    callback(|| {
        if path.is_null() {
            return ffi::SQLITE_IOERR_DELETE;
        }
        let state = match unsafe { state(vfs) } {
            Ok(state) => state,
            Err(_) => return ffi::SQLITE_IOERR_DELETE,
        };
        if !matches!(
            state.role(unsafe { CStr::from_ptr(path) }),
            Ok(Role::Journal)
        ) {
            return ffi::SQLITE_IOERR_DELETE;
        }
        if state.verify().is_err() {
            return ffi::SQLITE_IOERR_DELETE;
        }
        let mut journal = match state.journal.lock() {
            Ok(value) => value,
            Err(_) => return ffi::SQLITE_IOERR_DELETE,
        };
        if journal.open {
            return ffi::SQLITE_IOERR_DELETE;
        }
        if journal.pin.is_none() {
            return ffi::SQLITE_OK;
        }
        let leaf = match name(&state.journal_leaf) {
            Ok(value) => value,
            Err(_) => return ffi::SQLITE_IOERR_DELETE,
        };
        // Every component and the pinned current journal were verified above.
        // POSIX unlinkat has no conditional-inode primitive. This does not
        // promise isolation against an actively malicious same-UID path race.
        let status =
            unsafe { libc::unlinkat(state.permissions.dir.file.as_raw_fd(), leaf.as_ptr(), 0) };
        if status != 0 {
            state.reject();
            return ffi::SQLITE_IOERR_DELETE;
        }
        journal.pin = None;
        drop(journal);
        if state.verify().is_err() || (sync != 0 && state.permissions.dir.sync().is_err()) {
            state.reject();
            return ffi::SQLITE_IOERR_DELETE;
        }
        ffi::SQLITE_OK
    })
}
pub(super) unsafe extern "C" fn x_access(
    vfs: *mut ffi::sqlite3_vfs,
    path: *const c_char,
    flags: c_int,
    output: *mut c_int,
) -> c_int {
    callback(|| {
        unsafe {
            *output = 0;
        }
        if path.is_null()
            || !matches!(
                flags,
                ffi::SQLITE_ACCESS_EXISTS | ffi::SQLITE_ACCESS_READ | ffi::SQLITE_ACCESS_READWRITE
            )
        {
            return ffi::SQLITE_IOERR_ACCESS;
        }
        let state = match unsafe { state(vfs) } {
            Ok(state) => state,
            Err(_) => return ffi::SQLITE_IOERR_ACCESS,
        };
        if state.verify().is_err() {
            return ffi::SQLITE_IOERR_ACCESS;
        }
        let path = unsafe { CStr::from_ptr(path) };
        // SQLite probes the exact absent WAL pathname during rollback bootstrap.
        // verify() has proved WAL and SHM absent. Reporting that absence is not
        // admitting their xOpen, which remains unsupported.
        if let Some(suffix) = path.to_bytes().strip_prefix(state.main_path.as_bytes()) {
            if matches!(suffix, b"-wal" | b"-shm") {
                return ffi::SQLITE_OK;
            }
        }
        let role = match state.role(path) {
            Ok(role) => role,
            Err(_) => return ffi::SQLITE_IOERR_ACCESS,
        };
        match state.permissions.dir.inspect(state.leaf(role)) {
            Ok(file) => {
                // Match the default Unix VFS: a zero-byte journal is not hot.
                unsafe {
                    *output = c_int::from(
                        flags != ffi::SQLITE_ACCESS_EXISTS
                            || file.metadata().map(|m| m.len() > 0).unwrap_or(false),
                    );
                }
                ffi::SQLITE_OK
            }
            Err(error) if error.kind() == io::ErrorKind::NotFound => ffi::SQLITE_OK,
            Err(_) => {
                state.reject();
                ffi::SQLITE_IOERR_ACCESS
            }
        }
    })
}
unsafe extern "C" fn x_full_path(
    vfs: *mut ffi::sqlite3_vfs,
    path: *const c_char,
    amount: c_int,
    output: *mut c_char,
) -> c_int {
    callback(|| {
        if path.is_null() || amount <= 0 {
            return ffi::SQLITE_CANTOPEN;
        }
        let state = match unsafe { state(vfs) } {
            Ok(state) => state,
            Err(_) => return ffi::SQLITE_CANTOPEN,
        };
        let path = unsafe { CStr::from_ptr(path) };
        // The wrapper provides this exact absolute no-follow anchored path.
        if !matches!(state.role(path), Ok(Role::Main))
            || path.to_bytes_with_nul().len() > amount as usize
            || state.verify().is_err()
        {
            return ffi::SQLITE_CANTOPEN;
        }
        unsafe {
            ptr::copy_nonoverlapping(path.as_ptr(), output, path.to_bytes_with_nul().len());
        }
        ffi::SQLITE_OK
    })
}
unsafe extern "C" fn x_dl_open(_vfs: *mut ffi::sqlite3_vfs, _path: *const c_char) -> *mut c_void {
    ptr::null_mut()
}
unsafe extern "C" fn x_dl_error(_vfs: *mut ffi::sqlite3_vfs, amount: c_int, output: *mut c_char) {
    if amount > 0 {
        unsafe {
            *output = 0;
        }
    }
}
unsafe extern "C" fn x_dl_close(_vfs: *mut ffi::sqlite3_vfs, _handle: *mut c_void) {}
unsafe extern "C" fn x_random(
    _vfs: *mut ffi::sqlite3_vfs,
    amount: c_int,
    output: *mut c_char,
) -> c_int {
    callback(|| {
        if amount <= 0 {
            return 0;
        }
        let bytes = unsafe { std::slice::from_raw_parts_mut(output.cast::<u8>(), amount as usize) };
        bytes.fill(0);
        let result = unsafe { libc::getrandom(bytes.as_mut_ptr().cast(), bytes.len(), 0) };
        if result < 0 { 0 } else { result as c_int }
    })
}
unsafe extern "C" fn x_sleep(_vfs: *mut ffi::sqlite3_vfs, microseconds: c_int) -> c_int {
    callback(|| {
        if microseconds > 0 {
            std::thread::sleep(Duration::from_micros(microseconds as u64));
        }
        microseconds.max(0)
    })
}
unsafe extern "C" fn x_time(_vfs: *mut ffi::sqlite3_vfs, output: *mut f64) -> c_int {
    callback(|| match SystemTime::now().duration_since(UNIX_EPOCH) {
        Ok(time) => {
            unsafe {
                *output = 2440587.5 + time.as_secs_f64() / 86400.0;
            }
            ffi::SQLITE_OK
        }
        Err(_) => ffi::SQLITE_ERROR,
    })
}
unsafe extern "C" fn x_last_error(
    _vfs: *mut ffi::sqlite3_vfs,
    amount: c_int,
    output: *mut c_char,
) -> c_int {
    if amount > 0 {
        unsafe {
            *output = 0;
        }
    }
    0
}

struct StableVfs {
    vfs: Box<UnsafeCell<ffi::sqlite3_vfs>>,
    name: CString,
    context: Arc<DispatchContext>,
    _slot: RegistrationSlot,
}
// SAFETY: vfs (Box), name (CString buffer), and context (Arc) are stable heap
// allocations. Only SQLite changes pNext, under its validated global registry
// mutex; UnsafeCell permits those C-side mutations without Rust mutable aliases.
// Other VFS fields are immutable. Callbacks synchronize live State acquisition,
// or own a file Arc; retirement detaches live authority but never frees these
// allocations/name/context. Moving this owner transfers ownership only. It
// grants Send, never Sync or concurrent use of a NOMUTEX connection.
unsafe impl Send for StableVfs {}
pub(super) struct Registration {
    stable: Option<StableVfs>,
    pub(super) state: Arc<State>,
}
impl Registration {
    #[cfg(test)]
    pub(super) fn new(state: Arc<State>) -> Result<Self> {
        Self::new_reserved(state, RegistrationSlot::reserve()?)
    }
    pub(super) fn new_reserved(state: Arc<State>, slot: RegistrationSlot) -> Result<Self> {
        // Runtime SingleThread is rejected through the pinned safe rusqlite
        // constructor before our first VFS registry operation. Memory-only,
        // discarded, no private DB initialization or fallback.
        sqlite_runtime_admission()?;
        let id = NEXT_VFS
            .fetch_update(Ordering::AcqRel, Ordering::Acquire, |id| id.checked_add(1))
            .map_err(|_| Error::Limit)?;
        let name = CString::new(format!("morrow-owned-linux-{}-{id}", std::process::id()))
            .map_err(|_| Error::Io)?;
        let context = Arc::new(DispatchContext {
            entry: Mutex::new(DispatchEntry {
                accepting_opens: true,
                state: Some(state.clone()),
            }),
        });
        let vfs = Box::new(UnsafeCell::new(ffi::sqlite3_vfs {
            iVersion: 1,
            szOsFile: std::mem::size_of::<VfsFile>() as c_int,
            mxPathname: MAX_PATH as c_int,
            pNext: ptr::null_mut(),
            zName: name.as_ptr(),
            pAppData: Arc::as_ptr(&context).cast_mut().cast(),
            xOpen: Some(x_open),
            xDelete: Some(x_delete),
            xAccess: Some(x_access),
            xFullPathname: Some(x_full_path),
            xDlOpen: Some(x_dl_open),
            xDlError: Some(x_dl_error),
            xDlSym: None,
            xDlClose: Some(x_dl_close),
            xRandomness: Some(x_random),
            xSleep: Some(x_sleep),
            xCurrentTime: Some(x_time),
            xGetLastError: Some(x_last_error),
            xCurrentTimeInt64: None,
            xSetSystemCall: None,
            xGetSystemCall: None,
            xNextSystemCall: None,
        }));

        if unsafe { ffi::sqlite3_initialize() } != ffi::SQLITE_OK
            || !unsafe { ffi::sqlite3_vfs_find(name.as_ptr()) }.is_null()
            || unsafe { ffi::sqlite3_vfs_register(vfs.get(), 0) } != ffi::SQLITE_OK
        {
            return Err(Error::Storage);
        }
        Ok(Self {
            stable: Some(StableVfs {
                vfs,
                name,
                context,
                _slot: slot,
            }),
            state,
        })
    }
    #[cfg(test)]
    pub(super) fn pointer(&self) -> *mut ffi::sqlite3_vfs {
        self.stable.as_ref().expect("live registration").vfs.get()
    }
    pub(super) fn name(&self) -> &CStr {
        self.stable
            .as_ref()
            .expect("live registration")
            .name
            .as_c_str()
    }
    pub(super) fn disable_opens(&self) {
        self.stable
            .as_ref()
            .expect("live registration")
            .context
            .disable_opens();
    }
}
impl Drop for Registration {
    fn drop(&mut self) {
        if let Some(stable) = self.stable.take() {
            stable.context.disable_opens();
            // Owned Connection closes first. A named memory borrower may still
            // retain pVfs, so unregister does NOT authorize freeing its address.
            unsafe {
                ffi::sqlite3_vfs_unregister(stable.vfs.get());
            }
            stable.context.detach();
            RETIRED_REGISTRATIONS
                .get_or_init(Default::default)
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .push(stable);
        }
        // Detached context retains no State/pins. In-flight callback/file Arcs
        // retain actual resources until their exact callback lifetime ends.
        reap_retired();
    }
}
