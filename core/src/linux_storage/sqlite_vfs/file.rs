//! Owned SQLite file layout and callbacks. Publish the method table only after
//! the actual opened descriptor and its metadata have been checked.
use super::{
    Identity, Role, State, callback,
    descriptor::{Descriptor, exclusive_ofd},
    invalid, io_code,
    registration::DispatchContext,
};
use rusqlite::ffi;
use std::{
    ffi::{CStr, c_char, c_int, c_void},
    io,
    os::unix::fs::FileExt,
    ptr,
    sync::{Arc, atomic::Ordering},
};

pub(super) struct OpenFile {
    pub(super) descriptor: Descriptor,
    state: Arc<State>,
    role: Role,
    identity: Identity,
    writable: bool,
    lock: c_int,
}
impl OpenFile {
    fn verify(&self) -> io::Result<()> {
        self.state.verify()?;
        let actual = Identity::of(self.descriptor.file()).map_err(|_| self.state.reject())?;
        let current = self
            .state
            .permissions
            .dir
            .inspect(self.state.leaf(self.role))
            .map_err(|_| self.state.reject())?;
        if actual != self.identity || Identity::of(&current)? != self.identity {
            return Err(self.state.reject());
        }
        Ok(())
    }
}
#[repr(C)]
pub(super) struct VfsFile {
    pub(super) base: ffi::sqlite3_file,
    pub(super) owned: *mut OpenFile,
}
// SQLite allocates szOsFile bytes with its standard pointer alignment. The
// repr(C) prefix is the public sqlite3_file, not an inferred Unix-VFS layout.
unsafe fn opened<'a>(file: *mut ffi::sqlite3_file) -> &'a mut OpenFile {
    unsafe { &mut *(*file.cast::<VfsFile>()).owned }
}

pub(super) unsafe extern "C" fn x_open(
    vfs: *mut ffi::sqlite3_vfs,
    path: *const c_char,
    file: *mut ffi::sqlite3_file,
    flags: c_int,
    out: *mut c_int,
) -> c_int {
    // SQLite requires pMethods to be NULL on a failed unopened object.
    unsafe {
        ptr::write(
            file.cast::<VfsFile>(),
            VfsFile {
                base: ffi::sqlite3_file {
                    pMethods: ptr::null(),
                },
                owned: ptr::null_mut(),
            },
        );
    }
    callback(|| {
        if path.is_null()
            || flags
                & (ffi::SQLITE_OPEN_DELETEONCLOSE | ffi::SQLITE_OPEN_URI | ffi::SQLITE_OPEN_MEMORY)
                != 0
        {
            return ffi::SQLITE_CANTOPEN;
        }
        let context = unsafe { &*(*vfs).pAppData.cast::<DispatchContext>() };
        let (_admission, state) = match context.admit_open() {
            Ok(value) => value,
            Err(_) => return ffi::SQLITE_CANTOPEN,
        };
        let role = match state.role(unsafe { CStr::from_ptr(path) }) {
            Ok(role) => role,
            Err(_) => return ffi::SQLITE_CANTOPEN,
        };
        let object_flags = flags
            & (ffi::SQLITE_OPEN_MAIN_DB
                | ffi::SQLITE_OPEN_MAIN_JOURNAL
                | ffi::SQLITE_OPEN_TEMP_DB
                | ffi::SQLITE_OPEN_TEMP_JOURNAL
                | ffi::SQLITE_OPEN_TRANSIENT_DB
                | ffi::SQLITE_OPEN_SUBJOURNAL
                | ffi::SQLITE_OPEN_SUPER_JOURNAL
                | ffi::SQLITE_OPEN_WAL);
        if object_flags
            != match role {
                Role::Main => ffi::SQLITE_OPEN_MAIN_DB,
                Role::Journal => ffi::SQLITE_OPEN_MAIN_JOURNAL,
            }
        {
            return ffi::SQLITE_CANTOPEN;
        }
        if state.verify().is_err() {
            return ffi::SQLITE_IOERR;
        }
        if role == Role::Main
            && (flags & ffi::SQLITE_OPEN_READWRITE == 0 || state.main_open.load(Ordering::Acquire))
        {
            return ffi::SQLITE_CANTOPEN;
        }
        let result = (|| -> io::Result<OpenFile> {
            // Every actual descriptor is O_RDWR, including SQLite read-only
            // journal playback. xWrite still honors SQLite's readonly flag.
            // This avoids EBADF retirement of an underlying O_RDONLY fd.
            let mut open_flags = libc::O_RDWR;
            if role == Role::Journal {
                let journal = state.journal.lock().map_err(|_| invalid())?;
                if journal.open {
                    return Err(invalid());
                }
                if journal.pin.is_none() {
                    if flags & ffi::SQLITE_OPEN_CREATE == 0 {
                        return Err(io::Error::from_raw_os_error(libc::ENOENT));
                    }
                    open_flags |= libc::O_CREAT | libc::O_EXCL;
                } else if flags & ffi::SQLITE_OPEN_EXCLUSIVE != 0 {
                    return Err(io::Error::from_raw_os_error(libc::EEXIST));
                }
            }
            // Unit-only deterministic A->B->A admission race: the pathname is
            // restored before fstat/anchored attestation, but the real fd is B.
            // No hook exists in production or the public API.
            #[cfg(test)]
            let swap = state.admission_swap.lock().map_err(|_| invalid())?.take();
            #[cfg(test)]
            if let Some((candidate, displaced)) = &swap {
                let main = state.permissions.dir.path().join(&state.permissions.leaf);
                std::fs::rename(&main, displaced)?;
                std::fs::rename(candidate, &main)?;
            }
            let descriptor_result =
                Descriptor::open(&state.permissions.dir, state.leaf(role), open_flags);
            #[cfg(test)]
            if let Some((candidate, displaced)) = &swap {
                let main = state.permissions.dir.path().join(&state.permissions.leaf);
                std::fs::rename(&main, candidate)?;
                std::fs::rename(displaced, &main)?;
            }
            let descriptor = descriptor_result?;
            let identity = Identity::of(descriptor.file()).map_err(|_| state.reject())?;
            let pin = state
                .permissions
                .dir
                .inspect(state.leaf(role))
                .map_err(|_| state.reject())?;
            if identity != Identity::of(&pin)?
                || (role == Role::Main && identity != state.main)
                || (role == Role::Journal && identity == state.main)
            {
                return Err(state.reject());
            }
            if role == Role::Main {
                // A whole-file OFD lock conflicts with SQLite's POSIX lock bytes
                // and survives unrelated descriptor closes. No timeout/fallback.
                exclusive_ofd(descriptor.file())?;
                state.verify()?;
                // Refuse a WAL header before SQLite reads it or can downgrade it.
                let mut header = [0; 100];
                #[cfg(test)]
                state.header_reads.fetch_add(1, Ordering::SeqCst);
                let count = descriptor.file().read_at(&mut header, 0)?;
                if count >= 20
                    && &header[..16] == b"SQLite format 3\0"
                    && (header[18] != 1 || header[19] != 1)
                {
                    return Err(state.reject());
                }
                if let Some(policy) = state.store_header {
                    let empty = descriptor.file().metadata()?.len() == 0;
                    if !(empty && policy.create)
                        && (count != header.len()
                            || &header[..16] != b"SQLite format 3\0"
                            || u32::from_be_bytes(header[60..64].try_into().expect("header span"))
                                != policy.version
                            || u32::from_be_bytes(header[68..72].try_into().expect("header span"))
                                != policy.application_id)
                    {
                        return Err(state.reject());
                    }
                    // A journal appearing after preflight must still reject
                    // before SQLite can perform hot-journal recovery.
                    if state.journal.lock().map_err(|_| invalid())?.pin.is_some() {
                        return Err(state.reject());
                    }
                }
            } else {
                let mut journal = state.journal.lock().map_err(|_| invalid())?;
                if let Some(expected) = &journal.pin {
                    if Identity::of(expected)? != identity {
                        return Err(state.reject());
                    }
                } else {
                    journal.pin = Some(pin);
                }
                journal.open = true;
            }
            let owned = OpenFile {
                descriptor,
                state: state.clone(),
                role,
                identity,
                writable: flags & ffi::SQLITE_OPEN_READWRITE != 0,
                lock: ffi::SQLITE_LOCK_NONE,
            };
            owned.verify()?;
            if role == Role::Main {
                state.main_open.store(true, Ordering::Release);
            }
            Ok(owned)
        })();
        match result {
            Ok(owned) => {
                unsafe {
                    (*file.cast::<VfsFile>()).owned = Box::into_raw(Box::new(owned));
                    (*file).pMethods = &IO_METHODS;
                    if !out.is_null() {
                        *out = flags;
                    }
                }
                ffi::SQLITE_OK
            }
            Err(error) => io_code(error, ffi::SQLITE_CANTOPEN),
        }
    })
}
pub(super) unsafe extern "C" fn x_close(file: *mut ffi::sqlite3_file) -> c_int {
    callback(|| {
        let pointer = unsafe { (*file.cast::<VfsFile>()).owned };
        unsafe {
            (*file).pMethods = ptr::null();
            (*file.cast::<VfsFile>()).owned = ptr::null_mut();
        }
        if pointer.is_null() {
            return ffi::SQLITE_OK;
        }
        let owned = unsafe { Box::from_raw(pointer) };
        let safe = owned.verify().is_ok();
        match owned.role {
            Role::Main => owned.state.main_open.store(false, Ordering::Release),
            Role::Journal => {
                if let Ok(mut journal) = owned.state.journal.lock() {
                    journal.open = false;
                }
            }
        }
        drop(owned);
        if safe {
            ffi::SQLITE_OK
        } else {
            ffi::SQLITE_IOERR_CLOSE
        }
    })
}
pub(super) unsafe extern "C" fn x_read(
    file: *mut ffi::sqlite3_file,
    buffer: *mut c_void,
    amount: c_int,
    offset: i64,
) -> c_int {
    callback(|| {
        if amount < 0 || offset < 0 || buffer.is_null() {
            return ffi::SQLITE_IOERR_READ;
        }
        let output =
            unsafe { std::slice::from_raw_parts_mut(buffer.cast::<u8>(), amount as usize) };
        output.fill(0); // Also zero on rejected reads; short-read zero fill is ABI-required.
        let owned = unsafe { opened(file) };
        if owned.verify().is_err() {
            return ffi::SQLITE_IOERR_READ;
        }
        let mut count = 0;
        while count < output.len() {
            match owned
                .descriptor
                .file()
                .read_at(&mut output[count..], offset as u64 + count as u64)
            {
                Ok(0) => break,
                Ok(bytes) => count += bytes,
                Err(error) if error.kind() == io::ErrorKind::Interrupted => continue,
                Err(error) => {
                    output.fill(0);
                    return io_code(error, ffi::SQLITE_IOERR_READ);
                }
            }
        }
        if owned.verify().is_err() {
            output.fill(0);
            return ffi::SQLITE_IOERR_READ;
        }
        if count == output.len() {
            ffi::SQLITE_OK
        } else {
            ffi::SQLITE_IOERR_SHORT_READ
        }
    })
}
pub(super) unsafe extern "C" fn x_write(
    file: *mut ffi::sqlite3_file,
    buffer: *const c_void,
    amount: c_int,
    offset: i64,
) -> c_int {
    callback(|| {
        if amount < 0 || offset < 0 || buffer.is_null() {
            return ffi::SQLITE_IOERR_WRITE;
        }
        let owned = unsafe { opened(file) };
        if !owned.writable {
            return ffi::SQLITE_READONLY;
        }
        if owned.verify().is_err() {
            return ffi::SQLITE_IOERR_WRITE;
        }
        let input = unsafe { std::slice::from_raw_parts(buffer.cast::<u8>(), amount as usize) };
        let mut count = 0;
        while count < input.len() {
            match owned
                .descriptor
                .file()
                .write_at(&input[count..], offset as u64 + count as u64)
            {
                Ok(0) => return ffi::SQLITE_IOERR_WRITE,
                Ok(bytes) => count += bytes,
                Err(error) if error.kind() == io::ErrorKind::Interrupted => continue,
                Err(error) => return io_code(error, ffi::SQLITE_IOERR_WRITE),
            }
        }
        if owned.verify().is_ok() {
            ffi::SQLITE_OK
        } else {
            ffi::SQLITE_IOERR_WRITE
        }
    })
}
unsafe extern "C" fn x_truncate(file: *mut ffi::sqlite3_file, size: i64) -> c_int {
    callback(|| {
        let owned = unsafe { opened(file) };
        if size < 0 || !owned.writable || owned.verify().is_err() {
            return ffi::SQLITE_IOERR_TRUNCATE;
        }
        match owned.descriptor.file().set_len(size as u64) {
            Ok(()) if owned.verify().is_ok() => ffi::SQLITE_OK,
            Err(error) => io_code(error, ffi::SQLITE_IOERR_TRUNCATE),
            _ => ffi::SQLITE_IOERR_TRUNCATE,
        }
    })
}
unsafe extern "C" fn x_sync(file: *mut ffi::sqlite3_file, _flags: c_int) -> c_int {
    callback(|| {
        let owned = unsafe { opened(file) };
        if owned.verify().is_err() {
            return ffi::SQLITE_IOERR_FSYNC;
        }
        #[cfg(test)]
        if owned.state.fail_sync.swap(false, Ordering::AcqRel) {
            return ffi::SQLITE_IOERR_FSYNC;
        }
        // Always the stronger fsync, including directory publication. No
        // assertion about storage hardware honoring fsync or true power loss.
        if let Err(error) = owned
            .descriptor
            .file()
            .sync_all()
            .and_then(|_| owned.state.permissions.dir.sync())
        {
            return io_code(error, ffi::SQLITE_IOERR_FSYNC);
        }
        if owned.verify().is_ok() {
            ffi::SQLITE_OK
        } else {
            ffi::SQLITE_IOERR_FSYNC
        }
    })
}
unsafe extern "C" fn x_size(file: *mut ffi::sqlite3_file, size: *mut i64) -> c_int {
    callback(|| {
        unsafe {
            *size = 0;
        }
        let owned = unsafe { opened(file) };
        if owned.verify().is_err() {
            return ffi::SQLITE_IOERR_FSTAT;
        }
        match owned
            .descriptor
            .file()
            .metadata()
            .and_then(|m| i64::try_from(m.len()).map_err(|_| invalid()))
        {
            Ok(value) if owned.verify().is_ok() => {
                unsafe {
                    *size = value;
                }
                ffi::SQLITE_OK
            }
            _ => ffi::SQLITE_IOERR_FSTAT,
        }
    })
}
unsafe extern "C" fn x_lock(file: *mut ffi::sqlite3_file, lock: c_int) -> c_int {
    callback(|| {
        let owned = unsafe { opened(file) };
        if owned.role != Role::Main
            || owned.verify().is_err()
            || !(ffi::SQLITE_LOCK_SHARED..=ffi::SQLITE_LOCK_EXCLUSIVE).contains(&lock)
        {
            return ffi::SQLITE_IOERR_LOCK;
        }
        owned.lock = owned.lock.max(lock);
        ffi::SQLITE_OK // Actual whole-file OFD exclusive lock never downgrades.
    })
}
unsafe extern "C" fn x_unlock(file: *mut ffi::sqlite3_file, lock: c_int) -> c_int {
    callback(|| {
        let owned = unsafe { opened(file) };
        if owned.verify().is_err()
            || !matches!(lock, ffi::SQLITE_LOCK_NONE | ffi::SQLITE_LOCK_SHARED)
        {
            return ffi::SQLITE_IOERR_UNLOCK;
        }
        owned.lock = owned.lock.min(lock);
        ffi::SQLITE_OK
    })
}
unsafe extern "C" fn x_reserved(file: *mut ffi::sqlite3_file, output: *mut c_int) -> c_int {
    callback(|| {
        unsafe {
            *output = 0;
        }
        let owned = unsafe { opened(file) };
        if owned.verify().is_err() {
            return ffi::SQLITE_IOERR_CHECKRESERVEDLOCK;
        }
        // Logical lock, not the lifetime exclusion lease: on SHARED hot-journal
        // detection must see false, allowing SQLite to perform real playback.
        // The actual OFD exclusive lease excludes all other POSIX lock holders.
        unsafe {
            *output = c_int::from(owned.lock >= ffi::SQLITE_LOCK_RESERVED);
        }
        ffi::SQLITE_OK
    })
}
unsafe extern "C" fn x_control(
    file: *mut ffi::sqlite3_file,
    operation: c_int,
    argument: *mut c_void,
) -> c_int {
    callback(|| {
        let owned = unsafe { opened(file) };
        if owned.verify().is_err() {
            return ffi::SQLITE_IOERR;
        }
        if operation == ffi::SQLITE_FCNTL_LOCKSTATE {
            unsafe {
                *argument.cast::<c_int>() = owned.lock;
            }
            ffi::SQLITE_OK
        } else {
            // Unsupported public controls, including FILE_POINTER/HAS_MOVED,
            // are never used as descriptor identity proof.
            ffi::SQLITE_NOTFOUND
        }
    })
}
unsafe extern "C" fn x_sector(_file: *mut ffi::sqlite3_file) -> c_int {
    4096
}
unsafe extern "C" fn x_characteristics(_file: *mut ffi::sqlite3_file) -> c_int {
    0
}
static IO_METHODS: ffi::sqlite3_io_methods = ffi::sqlite3_io_methods {
    iVersion: 1,
    xClose: Some(x_close),
    xRead: Some(x_read),
    xWrite: Some(x_write),
    xTruncate: Some(x_truncate),
    xSync: Some(x_sync),
    xFileSize: Some(x_size),
    xLock: Some(x_lock),
    xUnlock: Some(x_unlock),
    xCheckReservedLock: Some(x_reserved),
    xFileControl: Some(x_control),
    xSectorSize: Some(x_sector),
    xDeviceCharacteristics: Some(x_characteristics),
    xShmMap: None,
    xShmLock: None,
    xShmBarrier: None,
    xShmUnmap: None,
    xFetch: None,
    xUnfetch: None,
};
