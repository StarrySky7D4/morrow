use super::{
    Error, GuardedSqliteConnection, Identity, PrivateDirectory, SqlitePermissions, State,
    StoreHeaderAdmission,
    descriptor::{ACTUAL_OPENS, DESCRIPTORS, MAX_DESCRIPTORS, RETIRED, reap_retired},
    file::{VfsFile, x_close, x_open, x_read, x_write},
    registration::{MAX_REGISTRATIONS, REGISTRATIONS, Registration, x_access, x_delete},
};
use rusqlite::{Connection, OpenFlags, ffi};
use std::os::unix::fs::PermissionsExt;
use std::{
    ffi::c_int,
    os::fd::AsRawFd,
    path::Path,
    ptr,
    sync::{Arc, Mutex, atomic::Ordering},
};

// Pool counters are process-wide. These two pool/ABI tests run under this
// lock, independently of metadata-only library tests.
static UNIT_LOCK: Mutex<()> = Mutex::new(());
#[test]
fn singlethread_runtime_probe() {
    let Some(path) = std::env::var_os("MORROW_SQLITE_SINGLETHREAD_PROBE") else {
        return;
    };
    // This helper runs alone in a fresh subprocess, before any SQLite
    // initialization. Never change global threading in the live test suite.
    assert_eq!(
        unsafe { ffi::sqlite3_config(ffi::SQLITE_CONFIG_SINGLETHREAD) },
        ffi::SQLITE_OK
    );
    assert!(matches!(
        GuardedSqliteConnection::open_store(Path::new(&path), true, 0x4d4f5252, 24),
        Err(Error::Storage)
    ));
    assert!(!Path::new(&path).exists());
    assert_eq!(ACTUAL_OPENS.load(Ordering::SeqCst), 0);
    std::process::exit(0);
}
#[test]
fn runtime_singlethread_mode_refuses_before_main_create_or_registry_use() {
    let dir = directory();
    let path = dir.path().join("not-created.db");
    let status = std::process::Command::new(std::env::current_exe().unwrap())
        .args([
            "--exact",
            "linux_storage::sqlite_vfs::tests::singlethread_runtime_probe",
            "--nocapture",
        ])
        .env("MORROW_SQLITE_SINGLETHREAD_PROBE", &path)
        .status()
        .unwrap();
    assert_eq!(status.code(), Some(0));
    assert!(!path.exists());
}
#[test]
fn rejected_store_header_construction_unregisters_name_before_owner_drop() {
    let dir = directory();
    let path = dir.path().join("unsupported-header.db");
    let state = State::prepare_for(
        &path,
        true,
        Some(StoreHeaderAdmission {
            application_id: 0x4d4f5252,
            version: 24,
            create: false,
        }),
    )
    .unwrap();
    let registration = Registration::new(state).unwrap();
    let name = registration.name().to_owned();
    assert!(
        Connection::open_with_flags_and_vfs(
            &path,
            OpenFlags::SQLITE_OPEN_READ_WRITE,
            name.to_str().unwrap()
        )
        .is_err()
    );
    drop(registration);
    assert!(unsafe { ffi::sqlite3_vfs_find(name.as_ptr()) }.is_null());
    assert!(std::fs::read(path).unwrap().is_empty());
}
#[test]
fn named_memory_borrower_survives_owner_drop_without_live_file_authority() {
    let dir = directory();
    let path = dir.path().join("memory-bypass.db");
    let owned = GuardedSqliteConnection::open(&path, true).unwrap();
    let state = Arc::downgrade(&owned.registration.state);
    let pointer = owned.registration.pointer();
    let name = owned.registration.name().to_owned();
    let outside = Connection::open_with_flags_and_vfs(
        ":memory:",
        OpenFlags::SQLITE_OPEN_READ_WRITE | OpenFlags::SQLITE_OPEN_CREATE,
        name.to_str().unwrap(),
    )
    .unwrap();
    let (ready_tx, ready_rx) = std::sync::mpsc::channel();
    let (after_tx, after_rx) = std::sync::mpsc::channel();
    let target = path.clone();
    let borrower = std::thread::spawn(move || {
        let mut attach = outside.prepare("ATTACH DATABASE ?1 AS stale").unwrap();
        ready_tx.send(()).unwrap();
        after_rx.recv().unwrap();
        // Exercises the retained pVfs after unregister, through safe SQLite
        // APIs. No dangling callback is ever invoked: retention is in force.
        let timestamp: String = outside
            .query_row("SELECT CURRENT_TIMESTAMP", [], |r| r.get(0))
            .unwrap();
        assert!(!timestamp.is_empty());
        assert!(attach.execute([target.to_str().unwrap()]).is_err());
        drop(attach);
        outside
            .execute_batch("CREATE TABLE memory_only(x); INSERT INTO memory_only VALUES(7)")
            .unwrap();
        assert_eq!(
            outside
                .query_row("SELECT x FROM memory_only", [], |r| r.get::<_, i64>(0))
                .unwrap(),
            7
        );
    });
    ready_rx.recv().unwrap();
    drop(owned);
    assert!(
        state.upgrade().is_none(),
        "retired dispatch must release State and all file pins"
    );
    assert!(unsafe { ffi::sqlite3_vfs_find(name.as_ptr()) }.is_null());
    assert!(unsafe { super::registration::state(pointer) }.is_err());
    let mut output = 1;
    assert_eq!(
        unsafe {
            x_access(
                pointer,
                name.as_ptr(),
                ffi::SQLITE_ACCESS_EXISTS,
                &mut output,
            )
        },
        ffi::SQLITE_IOERR_ACCESS
    );
    assert_eq!(output, 0);
    after_tx.send(()).unwrap();
    borrower.join().unwrap();
    // Named memory borrower did not retain main OFD/file authority.
    let mut fresh = GuardedSqliteConnection::open(&path, false).unwrap();
    fresh.execute("CREATE TABLE released(x)", []).unwrap();
}
#[test]
fn file_callbacks_keep_detached_state_until_exact_close_then_release_resources() {
    let _lock = UNIT_LOCK.lock().unwrap();
    let dir = directory();
    let path = dir.path().join("callback.db");
    let state = State::prepare(&path, true).unwrap();
    let weak = Arc::downgrade(&state);
    let registration = Registration::new(state.clone()).unwrap();
    let mut file = VfsFile {
        base: ffi::sqlite3_file {
            pMethods: ptr::null(),
        },
        owned: ptr::null_mut(),
    };
    let baseline = DESCRIPTORS.load(Ordering::SeqCst);
    assert_eq!(
        unsafe {
            x_open(
                registration.pointer(),
                state.main_path.as_ptr(),
                &mut file.base,
                ffi::SQLITE_OPEN_MAIN_DB | ffi::SQLITE_OPEN_READWRITE,
                ptr::null_mut(),
            )
        },
        ffi::SQLITE_OK
    );
    assert_eq!(DESCRIPTORS.load(Ordering::SeqCst), baseline + 1);
    drop(state);
    drop(registration);
    assert!(
        weak.upgrade().is_some(),
        "real sqlite3_file owns its callback state"
    );
    let mut bytes = [0xffu8; 16];
    assert_eq!(
        unsafe {
            x_read(
                &mut file.base,
                bytes.as_mut_ptr().cast(),
                bytes.len() as c_int,
                0,
            )
        },
        ffi::SQLITE_IOERR_SHORT_READ
    );
    assert_eq!(bytes, [0; 16]);
    assert_eq!(unsafe { x_close(&mut file.base) }, ffi::SQLITE_OK);
    assert!(weak.upgrade().is_none());
    assert_eq!(DESCRIPTORS.load(Ordering::SeqCst), baseline);
}
#[test]
fn registration_limit_probe() {
    let Some(path) = std::env::var_os("MORROW_REGISTRATION_LIMIT_PROBE") else {
        return;
    };
    let path = Path::new(&path);
    let state = State::prepare(path, true).unwrap();
    for _ in 0..MAX_REGISTRATIONS {
        drop(Registration::new(state.clone()).unwrap());
        assert_eq!(
            Arc::strong_count(&state),
            1,
            "retirement retains no live State"
        );
    }
    let opens = ACTUAL_OPENS.load(Ordering::SeqCst);
    let missing = path.with_file_name("over-limit.db");
    assert!(matches!(
        GuardedSqliteConnection::open(&missing, true),
        Err(Error::Limit)
    ));
    assert!(matches!(
        GuardedSqliteConnection::open_store(&missing, true, 0x4d4f5252, 24),
        Err(Error::Limit)
    ));
    assert!(!missing.exists());
    assert_eq!(ACTUAL_OPENS.load(Ordering::SeqCst), opens);
    assert_eq!(REGISTRATIONS.load(Ordering::SeqCst), MAX_REGISTRATIONS);
    std::process::exit(0);
}
#[test]
fn stable_registration_retirement_is_bounded_before_runtime_or_state_effects() {
    let dir = directory();
    let path = dir.path().join("quota.db");
    let status = std::process::Command::new(std::env::current_exe().unwrap())
        .args([
            "--exact",
            "linux_storage::sqlite_vfs::tests::registration_limit_probe",
            "--nocapture",
        ])
        .env("MORROW_REGISTRATION_LIMIT_PROBE", &path)
        .status()
        .unwrap();
    assert_eq!(status.code(), Some(0));
    assert!(!dir.path().join("over-limit.db").exists());
}
fn directory() -> tempfile::TempDir {
    tempfile::Builder::new()
        .permissions(std::fs::Permissions::from_mode(0o700))
        .tempdir()
        .unwrap()
}
#[test]
fn actual_xopen_fd_rejects_path_aba_before_header_read_or_methods_admission() {
    let _lock = UNIT_LOCK.lock().unwrap();
    let dir = directory();
    let path = dir.path().join("main.db");
    let state = State::prepare(&path, true).unwrap();
    let candidate = dir.path().join("candidate.db");
    drop(
        PrivateDirectory::open(dir.path(), false)
            .unwrap()
            .create_new(Path::new("candidate.db"))
            .unwrap(),
    );
    *state.admission_swap.lock().unwrap() =
        Some((candidate.clone(), dir.path().join("displaced.db")));
    let registration = Registration::new(state.clone()).unwrap();
    let mut file = VfsFile {
        base: ffi::sqlite3_file {
            pMethods: ptr::null(),
        },
        owned: ptr::null_mut(),
    };
    let mut flags = 0;
    let result = unsafe {
        x_open(
            registration.pointer(),
            state.main_path.as_ptr(),
            &mut file.base,
            ffi::SQLITE_OPEN_READWRITE | ffi::SQLITE_OPEN_MAIN_DB,
            &mut flags,
        )
    };
    assert_ne!(result, ffi::SQLITE_OK);
    assert!(
        file.base.pMethods.is_null(),
        "no IO methods may be admitted for the wrong opened inode"
    );
    assert!(file.owned.is_null());
    assert_eq!(
        state.header_reads.load(Ordering::SeqCst),
        0,
        "wrong fd must reject before even our header preflight"
    );
    assert!(state.poisoned.load(Ordering::Acquire));
    // The pathname is again A; only an actual opened-fd identity proof
    // distinguishes B from the apparently intact pre/post pathname pin.
    assert_eq!(
        Identity::of(
            &state
                .permissions
                .dir
                .inspect(&state.permissions.leaf)
                .unwrap()
        )
        .unwrap(),
        state.main
    );
    assert!(candidate.exists());
}
#[test]
fn rejected_descriptor_retirement_is_bounded_before_open_and_reaps_after_unlock() {
    let _lock = UNIT_LOCK.lock().unwrap();
    reap_retired();
    assert_eq!(DESCRIPTORS.load(Ordering::SeqCst), 0);
    let dir = directory();
    let path = dir.path().join("legacy.db");
    drop(SqlitePermissions::prepare(&path, true).unwrap());
    let legacy = Connection::open(&path).unwrap();
    legacy
        .execute_batch("CREATE TABLE t(x); BEGIN IMMEDIATE; INSERT INTO t VALUES(7)")
        .unwrap();
    let before = ACTUAL_OPENS.load(Ordering::SeqCst);
    for _ in 0..MAX_DESCRIPTORS {
        assert!(matches!(
            GuardedSqliteConnection::open(&path, false),
            Err(Error::StorageBusy)
        ));
    }
    assert_eq!(DESCRIPTORS.load(Ordering::SeqCst), MAX_DESCRIPTORS);
    assert_eq!(
        ACTUAL_OPENS.load(Ordering::SeqCst) - before,
        MAX_DESCRIPTORS
    );
    assert!(matches!(
        GuardedSqliteConnection::open(&path, false),
        Err(Error::StorageBusy)
    ));
    assert_eq!(
        ACTUAL_OPENS.load(Ordering::SeqCst) - before,
        MAX_DESCRIPTORS,
        "capacity must reject BEFORE any extra actual fd open"
    );
    assert_eq!(
        RETIRED.get().unwrap().lock().unwrap().len(),
        MAX_DESCRIPTORS
    );
    legacy.execute_batch("ROLLBACK").unwrap();
    drop(legacy);
    reap_retired();
    assert_eq!(DESCRIPTORS.load(Ordering::SeqCst), 0);
    assert!(RETIRED.get().unwrap().lock().unwrap().is_empty());
    let mut owned = GuardedSqliteConnection::open(&path, false).unwrap();
    assert_eq!(
        owned
            .query_row("SELECT count(*) FROM t", [], |row| row.get::<_, i64>(0))
            .unwrap(),
        0
    );
    drop(owned);
    assert_eq!(DESCRIPTORS.load(Ordering::SeqCst), 0);
}
#[test]
fn commit_sync_error_is_unknown_and_stickily_poisoned() {
    let _lock = UNIT_LOCK.lock().unwrap();
    let dir = directory();
    let mut db = GuardedSqliteConnection::open(&dir.path().join("sync.db"), true).unwrap();
    db.execute("CREATE TABLE t(x)", []).unwrap();
    db.registration
        .state
        .fail_sync
        .store(true, Ordering::Release);
    assert_eq!(
        db.execute("INSERT INTO t VALUES(7)", []),
        Err(Error::CommitUnknown)
    );
    assert!(db.verify().is_err());
    assert!(
        db.query_row("SELECT count(*) FROM t", [], |row| row.get::<_, i64>(0))
            .is_err()
    );
    assert!(db.execute("INSERT INTO t VALUES(8)", []).is_err());
}
#[test]
fn failed_explicit_rollback_stickily_poisons_connection() {
    let _lock = UNIT_LOCK.lock().unwrap();
    let dir = directory();
    let mut db = GuardedSqliteConnection::open(&dir.path().join("rollback.db"), true).unwrap();
    db.execute("CREATE TABLE t(x)", []).unwrap();
    let result = db.transaction::<()>(|transaction| {
        transaction.execute("INSERT INTO t VALUES(9)", [])?;
        transaction
            .state
            .fail_rollback
            .store(true, Ordering::Release);
        Err(Error::Integrity)
    });
    assert_eq!(result, Err(Error::Integrity));
    assert!(db.verify().is_err());
    assert!(
        db.query_row("SELECT count(*) FROM t", [], |row| row.get::<_, i64>(0))
            .is_err()
    );
}
#[test]
fn readonly_journal_fd_is_owned_writable_for_safe_retirement_and_short_reads_zero_fill() {
    let _lock = UNIT_LOCK.lock().unwrap();
    let dir = directory();
    let path = dir.path().join("readonly.db");
    drop(SqlitePermissions::prepare(&path, true).unwrap());
    drop(
        PrivateDirectory::open(dir.path(), false)
            .unwrap()
            .create_new(Path::new("readonly.db-journal"))
            .unwrap(),
    );
    let state = State::prepare(&path, false).unwrap();
    let registration = Registration::new(state.clone()).unwrap();
    let mut file = VfsFile {
        base: ffi::sqlite3_file {
            pMethods: ptr::null(),
        },
        owned: ptr::null_mut(),
    };
    let mut flags = 0;
    assert_eq!(
        unsafe {
            x_open(
                registration.pointer(),
                state.journal_path.as_ptr(),
                &mut file.base,
                ffi::SQLITE_OPEN_READONLY | ffi::SQLITE_OPEN_MAIN_JOURNAL,
                &mut flags,
            )
        },
        ffi::SQLITE_OK
    );
    let actual_flags =
        unsafe { libc::fcntl((*file.owned).descriptor.file().as_raw_fd(), libc::F_GETFL) };
    assert_eq!(actual_flags & libc::O_ACCMODE, libc::O_RDWR);
    assert_ne!(flags & ffi::SQLITE_OPEN_READONLY, 0);
    let mut bytes = [0xffu8; 16];
    assert_eq!(
        unsafe {
            x_read(
                &mut file.base,
                bytes.as_mut_ptr().cast(),
                bytes.len() as c_int,
                0,
            )
        },
        ffi::SQLITE_IOERR_SHORT_READ
    );
    assert_eq!(bytes, [0; 16]);
    assert_eq!(
        unsafe {
            x_write(
                &mut file.base,
                bytes.as_ptr().cast(),
                bytes.len() as c_int,
                0,
            )
        },
        ffi::SQLITE_READONLY
    );
    assert_eq!(unsafe { x_close(&mut file.base) }, ffi::SQLITE_OK);
    assert_eq!(
        DESCRIPTORS.load(Ordering::SeqCst),
        0,
        "underlying readonly descriptor must not be stranded with EBADF"
    );
}
#[test]
fn journal_delete_refuses_replaced_private_inode_and_preserves_both_objects() {
    let _lock = UNIT_LOCK.lock().unwrap();
    let dir = directory();
    let path = dir.path().join("delete.db");
    let state = State::prepare(&path, true).unwrap();
    let registration = Registration::new(state.clone()).unwrap();
    let mut file = VfsFile {
        base: ffi::sqlite3_file {
            pMethods: ptr::null(),
        },
        owned: ptr::null_mut(),
    };
    assert_eq!(
        unsafe {
            x_open(
                registration.pointer(),
                state.journal_path.as_ptr(),
                &mut file.base,
                ffi::SQLITE_OPEN_READWRITE
                    | ffi::SQLITE_OPEN_CREATE
                    | ffi::SQLITE_OPEN_MAIN_JOURNAL,
                ptr::null_mut(),
            )
        },
        ffi::SQLITE_OK
    );
    assert_eq!(unsafe { x_close(&mut file.base) }, ffi::SQLITE_OK);
    let journal = dir.path().join("delete.db-journal");
    let retained = dir.path().join("original-journal");
    std::fs::rename(&journal, &retained).unwrap();
    drop(
        PrivateDirectory::open(dir.path(), false)
            .unwrap()
            .create_new(Path::new("delete.db-journal"))
            .unwrap(),
    );
    assert_eq!(
        unsafe { x_delete(registration.pointer(), state.journal_path.as_ptr(), 1) },
        ffi::SQLITE_IOERR_DELETE
    );
    assert!(journal.exists());
    assert!(retained.exists());
    assert!(state.poisoned.load(Ordering::Acquire));
}
