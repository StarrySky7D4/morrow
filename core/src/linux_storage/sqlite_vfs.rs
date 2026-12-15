//! Owned SQLite VFS foundation using only the public sqlite3_vfs/io_methods ABI.
//!
//! This is deliberately a single-main-database, rollback-journal, lifetime
//! exclusive Linux OFD-lock profile. It is not the enabled private Store, audit
//! owner, snapshot/backup/recovery API, or malicious-same-UID isolation. No
//! default-VFS file callback, private unixFile layout, or /proc fd inference is
//! used. An owned fd is attested before pMethods is installed or any SQLite IO.
//!
//! Public methods bracket even cache-only SQL with metadata checks. The typed
//! transaction checks again immediately before commit and withholds results on
//! post-commit failure. No public raw Connection, statement, or handle escapes.
//! WAL/SHM, mmap, attachments, temporary files, extensions and other journal
//! profiles are unsupported. Production Store entry points remain unavailable.
//! Named memory connections can retain pVfs without any xOpen callback. Owner
//! retirement disables opens, closes owned SQLite, unregisters and detaches
//! live file state, but retains the stable VFS/name/dispatch tombstone until
//! process exit. At most 1024 registrations may ever be published per process;
//! exhaustion returns Limit before runtime or filesystem effects. The separate
//! 64 normal-descriptor active/retired ceiling is unchanged. This experimental
//! availability bound is not a full private Store/product qualification.

mod authorizer;
mod descriptor;
mod file;
mod registration;
#[cfg(test)]
mod tests;

use super::{PrivateDirectory, SqlitePermissions, check_sidecars, invalid, private_file};
use crate::{Error, Result};
use authorizer::authorizer;
use descriptor::Descriptor;
use registration::{Registration, RegistrationSlot};
use rusqlite::{Connection, OpenFlags, Params, Row, TransactionBehavior, ffi};
#[cfg(test)]
use std::sync::atomic::AtomicUsize;
use std::{
    ffi::{CStr, CString, c_int},
    fs::File,
    io,
    os::unix::{ffi::OsStrExt, fs::MetadataExt},
    path::{Path, PathBuf},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
    },
    time::Duration,
};

const MAX_PATH: usize = 4096;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Identity {
    device: u64,
    inode: u64,
}
impl Identity {
    fn of(file: &File) -> io::Result<Self> {
        let metadata = private_file(file)?;
        Ok(Self {
            device: metadata.dev(),
            inode: metadata.ino(),
        })
    }
}
#[derive(Clone, Copy, PartialEq, Eq)]
enum Role {
    Main,
    Journal,
}
struct Journal {
    // Only O_PATH pins. Retain until authorized deletion so inode reuse cannot
    // pass an identity comparison after close and before xDelete.
    pin: Option<File>,
    open: bool,
}
struct State {
    permissions: SqlitePermissions,
    main_path: CString,
    journal_path: CString,
    journal_leaf: PathBuf,
    main: Identity,
    main_open: AtomicBool,
    journal: Mutex<Journal>,
    poisoned: AtomicBool,
    internal_control: AtomicBool,
    store_read_only: AtomicBool,
    internal_store_init: AtomicBool,
    store_header: Option<StoreHeaderAdmission>,
    #[cfg(test)]
    admission_swap: Mutex<Option<(PathBuf, PathBuf)>>,
    #[cfg(test)]
    header_reads: AtomicUsize,
    #[cfg(test)]
    fail_sync: AtomicBool,
    #[cfg(test)]
    fail_rollback: AtomicBool,
}
#[derive(Clone, Copy)]
struct StoreHeaderAdmission {
    application_id: u32,
    version: u32,
    create: bool,
}
impl State {
    fn prepare(path: &Path, create: bool) -> io::Result<Arc<Self>> {
        Self::prepare_for(path, create, None)
    }
    fn prepare_for(
        path: &Path,
        create: bool,
        store_header: Option<StoreHeaderAdmission>,
    ) -> io::Result<Arc<Self>> {
        // Reject an unsupported existing sidecar before creating a main file.
        let directory = PrivateDirectory::open(
            path.parent()
                .filter(|parent| !parent.as_os_str().is_empty())
                .unwrap_or(Path::new(".")),
            create,
        )?;
        let leaf = PathBuf::from(path.file_name().ok_or_else(invalid)?);
        check_sidecars(&directory, &leaf)?;
        for suffix in ["-wal", "-shm"] {
            let mut sidecar = leaf.as_os_str().to_os_string();
            sidecar.push(suffix);
            match directory.inspect(Path::new(&sidecar)) {
                Err(error) if error.kind() == io::ErrorKind::NotFound => (),
                _ => return Err(invalid()),
            }
        }
        if store_header.is_some() {
            // The bounded Store slice has no authorized recovery policy. Refuse
            // even a metadata-valid journal before a missing main is created.
            let mut journal = leaf.as_os_str().to_os_string();
            journal.push("-journal");
            match directory.inspect(Path::new(&journal)) {
                Err(error) if error.kind() == io::ErrorKind::NotFound => (),
                _ => return Err(invalid()),
            }
        }
        let pin = match directory.inspect(&leaf) {
            Err(error) if create && error.kind() == io::ErrorKind::NotFound => {
                // New main creation participates in the same bounded, safe
                // descriptor-retirement rule, rather than open-and-close.
                let actual = Descriptor::open(
                    &directory,
                    &leaf,
                    libc::O_RDWR | libc::O_CREAT | libc::O_EXCL,
                )?;
                let pin = directory.inspect(&leaf)?;
                if Identity::of(actual.file())? != Identity::of(&pin)? {
                    return Err(invalid());
                }
                drop(actual);
                pin
            }
            value => value?,
        };
        let permissions = SqlitePermissions {
            dir: directory,
            leaf,
            pin,
        };
        permissions.verify()?;
        let full = permissions.dir.path().join(&permissions.leaf);
        let main_path = CString::new(full.as_os_str().as_bytes()).map_err(|_| invalid())?;
        if main_path.as_bytes().len() + 12 >= MAX_PATH {
            return Err(invalid());
        }
        let mut journal_leaf = permissions.leaf.as_os_str().to_os_string();
        journal_leaf.push("-journal");
        let journal_leaf = PathBuf::from(journal_leaf);
        let journal_path = CString::new(
            permissions
                .dir
                .path()
                .join(&journal_leaf)
                .as_os_str()
                .as_bytes(),
        )
        .map_err(|_| invalid())?;
        let pin = match permissions.dir.inspect(&journal_leaf) {
            Ok(pin) => Some(pin),
            Err(error) if error.kind() == io::ErrorKind::NotFound => None,
            Err(error) => return Err(error),
        };
        let state = Arc::new(Self {
            main: Identity::of(&permissions.pin)?,
            permissions,
            main_path,
            journal_path,
            journal_leaf,
            main_open: AtomicBool::new(false),
            journal: Mutex::new(Journal { pin, open: false }),
            poisoned: AtomicBool::new(false),
            internal_control: AtomicBool::new(false),
            store_read_only: AtomicBool::new(false),
            internal_store_init: AtomicBool::new(false),
            store_header,
            #[cfg(test)]
            admission_swap: Mutex::new(None),
            #[cfg(test)]
            header_reads: AtomicUsize::new(0),
            #[cfg(test)]
            fail_sync: AtomicBool::new(false),
            #[cfg(test)]
            fail_rollback: AtomicBool::new(false),
        });
        state.verify()?;
        Ok(state)
    }
    fn reject(&self) -> io::Error {
        self.poisoned.store(true, Ordering::Release);
        invalid()
    }
    fn verify(&self) -> io::Result<()> {
        if self.poisoned.load(Ordering::Acquire) {
            return Err(invalid());
        }
        self.verify_inner().map_err(|_| self.reject())
    }
    fn verify_inner(&self) -> io::Result<()> {
        self.permissions.verify()?;
        // WAL/SHM are rejected even when their metadata is otherwise private.
        // We cannot downgrade an existing WAL database to rollback mode.
        for suffix in ["-wal", "-shm"] {
            let mut leaf = self.permissions.leaf.as_os_str().to_os_string();
            leaf.push(suffix);
            match self.permissions.dir.inspect(Path::new(&leaf)) {
                Err(error) if error.kind() == io::ErrorKind::NotFound => (),
                _ => return Err(invalid()),
            }
        }
        let journal = self.journal.lock().map_err(|_| invalid())?;
        match (
            journal.pin.as_ref(),
            self.permissions.dir.inspect(&self.journal_leaf),
        ) {
            (None, Err(error)) if error.kind() == io::ErrorKind::NotFound => Ok(()),
            (Some(pin), Ok(current)) if Identity::of(pin)? == Identity::of(&current)? => Ok(()),
            _ => Err(invalid()),
        }
    }
    fn role(&self, path: &CStr) -> io::Result<Role> {
        if path == self.main_path.as_c_str() {
            Ok(Role::Main)
        } else if path == self.journal_path.as_c_str() {
            Ok(Role::Journal)
        } else {
            Err(invalid())
        }
    }
    fn leaf(&self, role: Role) -> &Path {
        match role {
            Role::Main => &self.permissions.leaf,
            Role::Journal => &self.journal_leaf,
        }
    }
}

fn callback(operation: impl FnOnce() -> c_int) -> c_int {
    // Never unwind across the C ABI. Ordinary guard failures separately poison
    // their connection; a panic is an IO failure, never successful admission.
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(operation)).unwrap_or(ffi::SQLITE_IOERR)
}
fn io_code(error: io::Error, fallback: c_int) -> c_int {
    match error.raw_os_error() {
        Some(libc::EACCES | libc::EAGAIN | libc::EBUSY) => ffi::SQLITE_BUSY,
        Some(libc::ENOSPC | libc::EDQUOT) => ffi::SQLITE_FULL,
        _ => fallback,
    }
}

fn sqlite<T>(result: rusqlite::Result<T>) -> Result<T> {
    result.map_err(|error| match error.sqlite_error_code() {
        Some(rusqlite::ErrorCode::DatabaseBusy | rusqlite::ErrorCode::DatabaseLocked) => {
            Error::StorageBusy
        }
        Some(rusqlite::ErrorCode::DiskFull) => Error::StorageFull,
        _ => Error::Storage,
    })
}
fn sqlite_runtime_admission() -> Result<()> {
    drop(sqlite(Connection::open_in_memory())?);
    Ok(())
}
fn verify(state: &State) -> Result<()> {
    state
        .verify()
        .map_err(|_| Error::Invalid("unsafe owned Linux SQLite object"))
}
struct MetadataExit<'state>(&'state State);
impl Drop for MetadataExit<'_> {
    fn drop(&mut self) {
        // Unwind must observe metadata even when no VFS IO or rollback callback
        // runs. Detection poisons State before an outer catcher can restore it.
        let _ = verify(self.0);
    }
}
struct InternalControl<'state>(&'state State);
impl<'state> InternalControl<'state> {
    fn begin(state: &'state State) -> Self {
        state.internal_control.store(true, Ordering::Release);
        Self(state)
    }
}
impl Drop for InternalControl<'_> {
    fn drop(&mut self) {
        self.0.internal_control.store(false, Ordering::Release);
    }
}
fn readonly_row<T, P: Params>(
    connection: &Connection,
    text: &str,
    params: P,
    row: impl FnOnce(&Row<'_>) -> rusqlite::Result<T>,
) -> Result<T> {
    let mut statement = sqlite(connection.prepare(text))?;
    if !statement.readonly() {
        return Err(Error::Invalid("owned SQLite query must be readonly"));
    }
    sqlite(statement.query_row(params, row))
}

/// Experimental owned-VFS connection foundation, not protected Store admission.
/// One lifetime-exclusive read/write main database with DELETE rollback journal.
/// All operations and transaction boundaries verify current private metadata.
/// Unsupported kernels or profiles reject without a default-VFS fallback.
/// Ownership may move between threads; concurrent sharing is forbidden.
/// ```compile_fail
/// fn require_sync<T: Sync>() {}
/// require_sync::<morrow_core::linux_storage::GuardedSqliteConnection>();
/// ```
pub struct GuardedSqliteConnection {
    connection: Option<Connection>,
    registration: Registration,
    #[cfg(test)]
    after_store_read: Option<Box<dyn FnOnce() + Send>>,
    #[cfg(test)]
    after_store_commit: Option<Box<dyn FnOnce() + Send>>,
}
impl GuardedSqliteConnection {
    /// Opens an anchored private 0600 single-link file beneath a private 0700
    /// directory. Existing unsafe metadata is rejected rather than repaired.
    /// WAL headers/sidecars reject before any SQLite header read or SQL.
    pub fn open(path: &Path, create: bool) -> Result<Self> {
        let slot = RegistrationSlot::reserve()?;
        sqlite_runtime_admission()?;
        let state = State::prepare(path, create)
            .map_err(|_| Error::Invalid("unsafe owned Linux SQLite object"))?;
        Self::open_state(state, slot)
    }
    /// The bounded Store policy rejects unsupported headers before pMethods or
    /// SQLite IO; it does not perform hot-journal recovery or old-schema migration.
    pub(crate) fn open_store(
        path: &Path,
        create: bool,
        application_id: u32,
        version: u32,
    ) -> Result<Self> {
        let slot = RegistrationSlot::reserve()?;
        sqlite_runtime_admission()?;
        let state = State::prepare_for(
            path,
            create,
            Some(StoreHeaderAdmission {
                application_id,
                version,
                create,
            }),
        )
        .map_err(|_| Error::Invalid("unsafe owned Linux SQLite object"))?;
        Self::open_state(state, slot)
    }
    fn open_state(state: Arc<State>, slot: RegistrationSlot) -> Result<Self> {
        let registration = Registration::new_reserved(state, slot)?;
        let path = Path::new(std::ffi::OsStr::from_bytes(
            registration.state.main_path.as_bytes(),
        ));
        let connection = sqlite(Connection::open_with_flags_and_vfs(
            path,
            OpenFlags::SQLITE_OPEN_READ_WRITE | OpenFlags::SQLITE_OPEN_NO_MUTEX,
            registration.name().to_str().map_err(|_| Error::Io)?,
        ))?;
        verify(&registration.state)?;
        sqlite(connection.busy_timeout(Duration::ZERO))?;
        sqlite(connection.execute_batch("PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL; PRAGMA temp_store=MEMORY; PRAGMA mmap_size=0; PRAGMA trusted_schema=OFF;"))?;
        verify(&registration.state)?;
        let journal: String =
            sqlite(connection.query_row("PRAGMA journal_mode", [], |row| row.get(0)))?;
        if journal != "delete" {
            return Err(Error::Invalid("owned SQLite rollback profile unavailable"));
        }
        let result = unsafe {
            ffi::sqlite3_set_authorizer(
                connection.handle(),
                Some(authorizer),
                Arc::as_ptr(&registration.state).cast_mut().cast(),
            )
        };
        if result != ffi::SQLITE_OK {
            return Err(Error::Storage);
        }
        Ok(Self {
            connection: Some(connection),
            registration,
            #[cfg(test)]
            after_store_read: None,
            #[cfg(test)]
            after_store_commit: None,
        })
    }
    /// Executes a single statement inside the typed transaction. Mutations
    /// cannot autocommit before its immediate pre-commit object check.
    pub fn execute<P: Params>(&mut self, statement: &str, params: P) -> Result<usize> {
        self.transaction(|transaction| transaction.execute(statement, params))
    }
    /// Returns a row only after post-read object validation succeeds.
    pub fn query_row<T, P: Params>(
        &mut self,
        statement: &str,
        params: P,
        row: impl FnOnce(&Row<'_>) -> rusqlite::Result<T>,
    ) -> Result<T> {
        let _exit = MetadataExit(&self.registration.state);
        verify(&self.registration.state)?;
        let result = readonly_row(
            self.connection.as_ref().ok_or(Error::Storage)?,
            statement,
            params,
            row,
        );
        verify(&self.registration.state)?;
        result
    }
    /// Runs a guarded IMMEDIATE transaction with an explicit pre-commit check.
    /// An error/panic requests rollback through SQLite. Unsafe IO may prevent
    /// that rollback; the connection is poisoned and recovery is not claimed.
    /// An uncertain commit or unsafe
    /// post-commit object is CommitUnknown; it is never presented as rollback.
    pub fn transaction<T>(
        &mut self,
        operation: impl FnOnce(&mut GuardedSqliteTransaction<'_>) -> Result<T>,
    ) -> Result<T> {
        let state = self.registration.state.clone();
        let _exit = MetadataExit(&state);
        verify(&state)?;
        let control = InternalControl::begin(&state);
        let transaction = sqlite(
            self.connection
                .as_mut()
                .ok_or(Error::Storage)?
                .transaction_with_behavior(TransactionBehavior::Immediate),
        )?;
        drop(control);
        let mut guarded = GuardedSqliteTransaction {
            transaction: Some(transaction),
            state: state.clone(),
        };
        let value = operation(&mut guarded)?;
        verify(&guarded.state)?;
        let control_state = guarded.state.clone();
        let control = InternalControl::begin(&control_state);
        let committed = guarded.transaction.take().ok_or(Error::Storage)?.commit();
        drop(control);
        if committed.is_err() {
            guarded.state.reject();
            return Err(Error::CommitUnknown);
        }
        if verify(&guarded.state).is_err() {
            return Err(Error::CommitUnknown);
        }
        Ok(value)
    }
    /// Verifies the still-owned object without reading SQLite headers/pages.
    pub fn verify(&self) -> Result<()> {
        verify(&self.registration.state)
    }

    /// Fixed initialization capability, not an arbitrary PRAGMA or SQL escape.
    /// No caller code runs while the authorizer temporarily permits this exact
    /// setting. Existing DELETE/FULL/trusted-schema/mmap policy is unchanged.
    pub(crate) fn configure_store(&mut self) -> Result<()> {
        let state = &self.registration.state;
        verify(state)?;
        let _init = StoreInitScope::begin(state);
        let connection = self.connection.as_ref().ok_or(Error::Storage)?;
        let result = sqlite(connection.execute_batch("PRAGMA foreign_keys=ON"));
        verify(state)?;
        result?;
        let enabled: bool = sqlite(connection.query_row("PRAGMA foreign_keys", [], |r| r.get(0)))?;
        if !enabled {
            state.reject();
            return Err(Error::Storage);
        }
        Ok(())
    }

    /// Crate-private borrowed read adapter for shared Store SQL routines. All
    /// returned data must be owned: the higher-ranked borrow cannot escape as a
    /// Connection/Row/Statement/Transaction. The authorizer denies writes and
    /// caller transaction control, and cached statements are flushed on entry.
    /// Even empty/cached/error results require explicit rollback and postcheck.
    pub(crate) fn store_read<T>(
        &mut self,
        operation: impl for<'db> FnOnce(&'db Connection, StoreObjectGuard<'db>) -> Result<T>,
    ) -> Result<T> {
        let state = self.registration.state.clone();
        let _exit = MetadataExit(&state);
        verify(&state)?;
        let connection = self.connection.as_mut().ok_or(Error::Storage)?;
        connection.flush_prepared_statement_cache();
        let control = InternalControl::begin(&state);
        let transaction =
            sqlite(connection.transaction_with_behavior(TransactionBehavior::Deferred))?;
        drop(control);
        let mut guarded = GuardedSqliteTransaction {
            transaction: Some(transaction),
            state: state.clone(),
        };
        let _read = StoreReadScope::begin(&state);
        let result = operation(
            guarded.transaction.as_ref().ok_or(Error::Storage)?,
            StoreObjectGuard { state: &state },
        );
        #[cfg(test)]
        if let Some(hook) = self.after_store_read.take() {
            hook();
        }
        // Do not return even an error/empty value before validating the object.
        verify(&state)?;
        guarded.finish_unchanged()?;
        result
    }

    /// Crate-private mutation adapter. Shared SQL routines do not own COMMIT or
    /// ROLLBACK: their typed outcome selects this wrapper's verified exit.
    /// Exact retries/duplicate ACKs explicitly rollback instead of committing.
    /// Authorizer rejection prevents an early COMMIT/SAVEPOINT escape, including
    /// DML RETURNING. No SQLite view escapes this exclusively borrowed operation.
    pub(crate) fn store_transaction<T>(
        &mut self,
        operation: impl for<'db> FnOnce(
            &'db Connection,
            StoreObjectGuard<'db>,
        ) -> Result<GuardedStoreOutcome<T>>,
    ) -> Result<T> {
        let state = self.registration.state.clone();
        let _exit = MetadataExit(&state);
        verify(&state)?;
        let connection = self.connection.as_mut().ok_or(Error::Storage)?;
        connection.flush_prepared_statement_cache();
        let control = InternalControl::begin(&state);
        let transaction =
            sqlite(connection.transaction_with_behavior(TransactionBehavior::Immediate))?;
        drop(control);
        let mut guarded = GuardedSqliteTransaction {
            transaction: Some(transaction),
            state: state.clone(),
        };
        let result = operation(
            guarded.transaction.as_ref().ok_or(Error::Storage)?,
            StoreObjectGuard { state: &state },
        );
        verify(&state)?;
        match result {
            Ok(GuardedStoreOutcome::Unchanged(value)) => {
                guarded.finish_unchanged()?;
                Ok(value)
            }
            Err(error) => {
                guarded.finish_unchanged()?;
                Err(error)
            }
            Ok(GuardedStoreOutcome::Commit(value)) => {
                // Last object check is after all caller authority callbacks,
                // immediately before the only permitted COMMIT.
                verify(&state)?;
                let _control = InternalControl::begin(&state);
                if guarded
                    .transaction
                    .take()
                    .ok_or(Error::Storage)?
                    .commit()
                    .is_err()
                {
                    state.reject();
                    return Err(Error::CommitUnknown);
                }
                #[cfg(test)]
                if let Some(hook) = self.after_store_commit.take() {
                    hook();
                }
                if verify(&state).is_err() {
                    return Err(Error::CommitUnknown);
                }
                Ok(value)
            }
        }
    }

    #[cfg(test)]
    pub(crate) fn test_after_store_read(&mut self, hook: impl FnOnce() + Send + 'static) {
        self.after_store_read = Some(Box::new(hook));
    }
    #[cfg(test)]
    pub(crate) fn test_after_store_commit(&mut self, hook: impl FnOnce() + Send + 'static) {
        self.after_store_commit = Some(Box::new(hook));
    }
    #[cfg(test)]
    pub(crate) fn test_fail_store_sync(&self) {
        self.registration
            .state
            .fail_sync
            .store(true, Ordering::Release);
    }
    #[cfg(test)]
    pub(crate) fn test_fail_store_rollback(&self) {
        self.registration
            .state
            .fail_rollback
            .store(true, Ordering::Release);
    }
}

pub(crate) enum GuardedStoreOutcome<T> {
    Commit(T),
    Unchanged(T),
}
/// Metadata-only borrowed guard for external authorization callbacks inside a
/// Store operation. It grants no Connection/IO handle and cannot extend its life.
pub(crate) struct StoreObjectGuard<'operation> {
    state: &'operation State,
}
impl StoreObjectGuard<'_> {
    pub(crate) fn verify(&self) -> Result<()> {
        verify(self.state)
    }
    pub(crate) fn verify_on_exit(&self) -> impl Drop + '_ {
        MetadataExit(self.state)
    }
}
struct StoreReadScope<'operation>(&'operation State);
impl<'operation> StoreReadScope<'operation> {
    fn begin(state: &'operation State) -> Self {
        state.store_read_only.store(true, Ordering::Release);
        Self(state)
    }
}
impl Drop for StoreReadScope<'_> {
    fn drop(&mut self) {
        self.0.store_read_only.store(false, Ordering::Release);
    }
}
struct StoreInitScope<'operation>(&'operation State);
impl<'operation> StoreInitScope<'operation> {
    fn begin(state: &'operation State) -> Self {
        state.internal_store_init.store(true, Ordering::Release);
        Self(state)
    }
}
impl Drop for StoreInitScope<'_> {
    fn drop(&mut self) {
        self.0.internal_store_init.store(false, Ordering::Release);
    }
}
impl Drop for GuardedSqliteConnection {
    fn drop(&mut self) {
        // Close admission before owned SQLite close. Cleanup callbacks can
        // still acquire State until close returns, and file callbacks own Arcs.
        self.registration.disable_opens();
        drop(self.connection.take());
        // Registration Drop unregisters and detaches, retaining a stable
        // tombstone for any independently created named memory connection.
    }
}
/// Borrowed guarded transaction. Neither its SQLite connection nor raw handle
/// is public, and no statement/backup can escape the owning operation.
pub struct GuardedSqliteTransaction<'connection> {
    transaction: Option<rusqlite::Transaction<'connection>>,
    state: Arc<State>,
}
impl GuardedSqliteTransaction<'_> {
    fn finish_unchanged(&mut self) -> Result<()> {
        verify(&self.state)?;
        let _control = InternalControl::begin(&self.state);
        if self
            .transaction
            .take()
            .ok_or(Error::Storage)?
            .rollback()
            .is_err()
        {
            self.state.reject();
            return Err(Error::Storage);
        }
        verify(&self.state)
    }
    /// Brackets a transaction statement with current-object verification.
    pub fn execute<P: Params>(&mut self, statement: &str, params: P) -> Result<usize> {
        verify(&self.state)?;
        let result = sqlite(
            self.transaction
                .as_ref()
                .ok_or(Error::Storage)?
                .execute(statement, params),
        );
        verify(&self.state)?;
        result
    }
    /// Withholds a cached row when the transaction's object became unsafe.
    pub fn query_row<T, P: Params>(
        &mut self,
        statement: &str,
        params: P,
        row: impl FnOnce(&Row<'_>) -> rusqlite::Result<T>,
    ) -> Result<T> {
        verify(&self.state)?;
        let result = readonly_row(
            self.transaction.as_ref().ok_or(Error::Storage)?,
            statement,
            params,
            row,
        );
        verify(&self.state)?;
        result
    }
}
impl Drop for GuardedSqliteTransaction<'_> {
    fn drop(&mut self) {
        // Check before and after rollback, including cache-only unwinding.
        // Unsafe metadata makes poisoning sticky even if rollback returns OK.
        let _ = verify(&self.state);
        if let Some(transaction) = self.transaction.take() {
            let _control = InternalControl::begin(&self.state);
            if transaction.rollback().is_err() {
                self.state.reject();
            }
        }
        let _ = verify(&self.state);
    }
}
