#![cfg(target_os = "windows")]
use morrow_audit::{
    library::{Error, Registry},
    session::{OpenMode, Session, SessionError},
};
use prost::Message;
use sha2::{Digest, Sha256};

#[derive(Clone, PartialEq, Message)]
struct Selection {
    #[prost(uint32, tag = "1")]
    version: u32,
    #[prost(uint64, tag = "2")]
    generation: u64,
    #[prost(string, tag = "3")]
    directory: String,
    #[prost(string, tag = "4")]
    log_id: String,
    #[prost(bytes = "vec", tag = "5")]
    public_key: Vec<u8>,
}
fn encoded(value: &Selection) -> Vec<u8> {
    let raw = value.encode_to_vec();
    let mut bytes = b"MORROWL1".to_vec();
    bytes.extend_from_slice(&Sha256::digest(&raw));
    bytes.extend(lz4_flex::block::compress_prepend_size(&raw));
    bytes
}

#[test]
fn activation_requires_exclusive_writable_access_and_unchanged_identity() {
    use std::os::windows::fs::OpenOptionsExt;
    let root = tempfile::tempdir().unwrap();
    let target = tempfile::tempdir().unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    drop(registry.open_session(Default::default()).unwrap());
    let db = target.path().join("workbench.db");
    let key = target.path().join("workbench.db.audit-key");
    let selection = root.path().join("active-library.pb.lz4");
    let selected = std::fs::read(&selection).unwrap();
    let session = Session::open(&db, Default::default(), OpenMode::Initialize).unwrap();
    assert!(matches!(
        registry.activate(target.path()),
        Err(Error::Session(SessionError::Busy))
    ));
    drop(session);
    let before = std::fs::read(&db).unwrap();
    let original_key = std::fs::read(&key).unwrap();
    let read_only = std::fs::File::options()
        .read(true)
        .share_mode(1)
        .open(&db)
        .unwrap();
    assert!(registry.activate(target.path()).is_err());
    drop(read_only);
    let other = tempfile::tempdir().unwrap();
    let other_db = other.path().join("workbench.db");
    std::fs::copy(&db, &other_db).unwrap();
    std::fs::copy(&key, other.path().join("workbench.db.audit-key")).unwrap();
    let same_identity = Session::open(&other_db, Default::default(), OpenMode::Existing).unwrap();
    assert!(matches!(
        registry.activate(target.path()),
        Err(Error::Session(SessionError::IdentityBusy))
    ));
    drop(same_identity);
    assert_eq!(std::fs::read(&key).unwrap(), original_key);
    let wrong = std::fs::read(root.path().join("workbench.db.audit-key")).unwrap();
    std::fs::write(&key, &wrong).unwrap();
    assert!(registry.activate(target.path()).is_err());
    assert_eq!(std::fs::read(&key).unwrap(), wrong);
    assert_eq!(std::fs::read(&db).unwrap(), before);
    assert_eq!(std::fs::read(&selection).unwrap(), selected);
    assert_eq!(registry.generation(), 1);
    std::fs::write(&key, original_key).unwrap();
    registry.activate(target.path()).unwrap();
    assert_eq!(registry.generation(), 2);
    assert_eq!(
        registry.selected_database().unwrap(),
        db.canonicalize().unwrap()
    );
}

#[test]
fn activation_reports_corruption_before_contention_without_retrying() {
    use morrow_audit::{keys::Key, sealer::Sealer};
    let root = tempfile::tempdir().unwrap();
    let target = tempfile::tempdir().unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    drop(registry.open_session(Default::default()).unwrap());
    let db = target.path().join("workbench.db");
    let mut session = Session::open(&db, Default::default(), OpenMode::Initialize).unwrap();
    session
        .runtime()
        .store_local_mut()
        .create_local(
            "create",
            &morrow_core::content::CardRecord::new("card", "text", 1, "kept", vec![1]).unwrap(),
        )
        .unwrap();
    let trust = session.trust();
    drop(session);
    rusqlite::Connection::open(&db)
        .unwrap()
        .execute_batch("UPDATE cards SET payload=x'01' WHERE id='card'")
        .unwrap();
    let before = std::fs::read(&db).unwrap();
    let expected = morrow_core::store::Store::open_read_only_audited(&db, trust)
        .err()
        .unwrap();
    let mut check = || {
        assert!(matches!(
            registry.activate(target.path()),
            Err(Error::Session(SessionError::Core(e))) if e == expected
        ));
        assert_eq!(registry.generation(), 1);
    };
    let guard = std::fs::File::options()
        .read(true)
        .write(true)
        .open(target.path().join("workbench.db.audit-lock"))
        .unwrap();
    guard.try_lock().unwrap();
    check();
    drop(guard);
    let sealer =
        Sealer::new(Key::load(&target.path().join("workbench.db.audit-key")).unwrap()).unwrap();
    check();
    drop(sealer);
    let writer = rusqlite::Connection::open(&db).unwrap();
    writer.execute_batch("BEGIN IMMEDIATE").unwrap();
    check();
    writer.execute_batch("ROLLBACK").unwrap();
    drop(writer);
    assert_eq!(std::fs::read(&db).unwrap(), before);
}

#[test]
fn activation_rejects_damage_before_index_repair_or_registry_publication() {
    let root = tempfile::tempdir().unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    drop(registry.open_session(Default::default()).unwrap());
    let selection = root.path().join("active-library.pb.lz4");
    let selected = std::fs::read(&selection).unwrap();
    for damage in [
        "UPDATE cards SET payload=x'01' WHERE id='card'",
        "PRAGMA user_version=4",
        "UPDATE service_authority_identity SET payload=x'01'",
    ] {
        let target = tempfile::tempdir().unwrap();
        let db = target.path().join("workbench.db");
        let key = target.path().join("workbench.db.audit-key");
        let mut session = Session::open(&db, Default::default(), OpenMode::Initialize).unwrap();
        session
            .runtime()
            .store_local_mut()
            .create_local(
                "create",
                &morrow_core::content::CardRecord::new("card", "text", 1, "kept", vec![1]).unwrap(),
            )
            .unwrap();
        drop(session);
        let conn = rusqlite::Connection::open(&db).unwrap();
        conn.execute_batch("DROP INDEX read_archive_preparations")
            .unwrap();
        conn.execute_batch(damage).unwrap();
        drop(conn);
        let before = std::fs::read(&db).unwrap();
        let protected = std::fs::read(&key).unwrap();
        assert!(registry.activate(target.path()).is_err());
        assert_eq!(std::fs::read(&db).unwrap(), before);
        assert_eq!(std::fs::read(&key).unwrap(), protected);
        assert_eq!(std::fs::read(&selection).unwrap(), selected);
        assert_eq!(registry.generation(), 1);
    }
}
#[test]
fn registered_missing_target_never_recreates_or_falls_back_to_initial_library() {
    let root = tempfile::tempdir().unwrap();
    let candidate = tempfile::tempdir().unwrap();
    drop(
        Session::open(
            &candidate.path().join("workbench.db"),
            Default::default(),
            OpenMode::Initialize,
        )
        .unwrap(),
    );
    let mut registry = Registry::open(root.path()).unwrap();
    drop(registry.open_session(Default::default()).unwrap());
    registry.activate(candidate.path()).unwrap();
    assert_eq!(registry.generation(), 2);
    drop(registry);
    let removed = candidate.path().to_path_buf();
    candidate.close().unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    assert!(registry.open_session(Default::default()).is_err());
    assert!(!removed.exists());
    assert!(root.path().join("workbench.db").exists());
}
#[test]
fn same_path_replacement_by_another_valid_library_fails_without_mutating_it() {
    let root = tempfile::tempdir().unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    drop(registry.open_session(Default::default()).unwrap());
    drop(registry);
    let other = tempfile::tempdir().unwrap();
    drop(
        Session::open(
            &other.path().join("workbench.db"),
            Default::default(),
            OpenMode::Initialize,
        )
        .unwrap(),
    );
    for name in ["workbench.db", "workbench.db.audit-key"] {
        std::fs::copy(other.path().join(name), root.path().join(name)).unwrap();
    }
    let before = std::fs::read(root.path().join("workbench.db")).unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    assert!(matches!(
        registry.open_session(Default::default()),
        Err(Error::IdentityMismatch)
    ));
    assert_eq!(
        std::fs::read(root.path().join("workbench.db")).unwrap(),
        before
    );
}
#[test]
fn malformed_registry_is_bounded_and_never_interpreted_as_first_use() {
    let root = tempfile::tempdir().unwrap();
    let mut valid = Selection {
        version: 1,
        generation: 1,
        directory: root.path().canonicalize().unwrap().to_str().unwrap().into(),
        log_id: "test".into(),
        public_key: vec![0; 32],
    };
    let mut cases = vec![vec![], vec![1; 32769], b"MORROWL1".to_vec()];
    valid.version = 2;
    cases.push(encoded(&valid));
    valid.version = 1;
    valid.generation = 0;
    cases.push(encoded(&valid));
    valid.generation = 1;
    valid.directory = "relative/path".into();
    cases.push(encoded(&valid));
    valid.directory = "C:\\bad\0path".into();
    cases.push(encoded(&valid));
    let mut excessive = b"MORROWL1".to_vec();
    excessive.extend([0; 32]);
    excessive.extend(u32::MAX.to_le_bytes());
    cases.push(excessive);
    for bytes in cases {
        std::fs::write(root.path().join("active-library.pb.lz4"), bytes).unwrap();
        assert!(Registry::open(root.path()).is_err());
        assert!(!root.path().join("workbench.db").exists());
    }
}
#[test]
fn registry_lease_prevents_second_owner_and_releases_without_removing_guard() {
    let root = tempfile::tempdir().unwrap();
    let registry = Registry::open(root.path()).unwrap();
    assert!(matches!(Registry::open(root.path()), Err(Error::Busy)));
    assert!(std::fs::remove_file(root.path().join("active-library.lock")).is_err());
    drop(registry);
    assert!(Registry::open(root.path()).is_ok());
}

#[test]
fn publish_error_requires_new_registry_even_after_filesystem_obstruction_is_removed() {
    use std::os::windows::fs::OpenOptionsExt;
    let root = tempfile::tempdir().unwrap();
    let other = tempfile::tempdir().unwrap();
    drop(
        Session::open(
            &other.path().join("workbench.db"),
            Default::default(),
            OpenMode::Initialize,
        )
        .unwrap(),
    );
    let mut registry = Registry::open(root.path()).unwrap();
    drop(registry.open_session(Default::default()).unwrap());
    let blocker = std::fs::File::options()
        .read(true)
        .share_mode(1)
        .open(root.path().join("active-library.pb.lz4"))
        .unwrap();
    assert!(matches!(
        registry.activate(other.path()),
        Err(Error::PublishUnknown)
    ));
    drop(blocker);
    assert!(matches!(
        registry.selected_database(),
        Err(Error::PublishUnknown)
    ));
    assert!(matches!(
        registry.open_session(Default::default()),
        Err(Error::PublishUnknown)
    ));
    assert!(matches!(
        registry.activate(other.path()),
        Err(Error::PublishUnknown)
    ));
    drop(registry);
    let mut reopened = Registry::open(root.path()).unwrap();
    assert_eq!(reopened.generation(), 1);
    drop(reopened.open_session(Default::default()).unwrap());
    reopened.activate(other.path()).unwrap();
    assert_eq!(reopened.generation(), 2);
}

#[test]
fn expected_identity_is_checked_before_writes_and_never_initializes_missing_database() {
    let root = tempfile::tempdir().unwrap();
    let original = root.path().join("original.db");
    let source = Session::open(&original, Default::default(), OpenMode::Initialize).unwrap();
    let expected = source.trust();
    drop(source);
    let different = root.path().join("different.db");
    drop(Session::open(&different, Default::default(), OpenMode::Initialize).unwrap());
    let db_before = std::fs::read(&different).unwrap();
    let key_path = morrow_audit::session::key_path(&different).unwrap();
    let key_before = std::fs::read(&key_path).unwrap();
    assert!(matches!(
        Session::open_expected(&different, Default::default(), &expected),
        Err(morrow_audit::session::SessionError::KeyMismatch)
    ));
    assert_eq!(std::fs::read(&different).unwrap(), db_before);
    assert_eq!(std::fs::read(&key_path).unwrap(), key_before);
    let missing = root.path().join("missing.db");
    assert!(matches!(
        Session::open_expected(&missing, Default::default(), &expected),
        Err(morrow_audit::session::SessionError::MissingDatabase)
    ));
    assert!(!missing.exists());
    assert!(!morrow_audit::session::key_path(&missing).unwrap().exists());
    assert!(Session::open_expected(&original, Default::default(), &expected).is_ok());
}

#[test]
fn registered_open_checks_content_even_when_protected_identity_is_unchanged() {
    let root = tempfile::tempdir().unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    let mut session = registry.open_session(Default::default()).unwrap();
    session
        .runtime()
        .store_local_mut()
        .create_local(
            "create",
            &morrow_core::content::CardRecord::new("card", "text", 1, "kept", vec![1]).unwrap(),
        )
        .unwrap();
    drop(session);
    drop(registry);
    let db = root.path().join("workbench.db");
    let connection = rusqlite::Connection::open(&db).unwrap();
    connection
        .execute_batch(
            "UPDATE cards SET payload=x'01' WHERE id='card'; DROP INDEX read_archive_preparations",
        )
        .unwrap();
    drop(connection);
    let before = std::fs::read(&db).unwrap();
    let key = std::fs::read(root.path().join("workbench.db.audit-key")).unwrap();
    let selected = std::fs::read(root.path().join("active-library.pb.lz4")).unwrap();
    let mut registry = Registry::open(root.path()).unwrap();
    assert!(registry.open_session(Default::default()).is_err());
    drop(registry);
    assert_eq!(std::fs::read(&db).unwrap(), before);
    assert_eq!(
        std::fs::read(root.path().join("workbench.db.audit-key")).unwrap(),
        key
    );
    assert_eq!(
        std::fs::read(root.path().join("active-library.pb.lz4")).unwrap(),
        selected
    );
    let connection = rusqlite::Connection::open(&db).unwrap();
    let repaired: i64 = connection
        .query_row(
            "SELECT count(*) FROM sqlite_schema WHERE name='read_archive_preparations'",
            [],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(
        repaired, 0,
        "failed verification must not repair derived indexes"
    );
}
