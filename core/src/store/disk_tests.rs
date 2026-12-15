use super::*;
std::thread_local! {
    static INTEGRITY_PASSES: std::cell::Cell<usize> = const { std::cell::Cell::new(0) };
}
pub(super) fn record_integrity_pass() {
    INTEGRITY_PASSES.with(|count| count.set(count.get() + 1));
}
#[test]
fn prepared_blob_rebinds_and_preserves_absence_and_limit_errors() {
    let db = Connection::open_in_memory().unwrap();
    let mut statement = db
        .prepare("SELECT CASE ?1 WHEN 'a' THEN x'01' ELSE x'0203' END WHERE ?1!='missing'")
        .unwrap();
    assert_eq!(prepared_blob(&mut statement, "a", 1), Ok(Some(vec![1])));
    assert_eq!(prepared_blob(&mut statement, "b", 1), Err(Error::Limit));
    assert_eq!(prepared_blob(&mut statement, "missing", 0), Ok(None));
    assert_eq!(prepared_blob(&mut statement, "b", 2), Ok(Some(vec![2, 3])));
    let fail = |_: &[u8]| -> Result<()> { Err(Error::UnsupportedVersion) };
    assert_eq!(
        with_prepared_blob(&mut statement, "b", 1, fail),
        Err(Error::Limit)
    );
    assert_eq!(
        with_prepared_blob(&mut statement, "a", 1, fail),
        Err(Error::UnsupportedVersion)
    );
    let mut invalid = db.prepare("SELECT ?1").unwrap();
    assert_eq!(
        with_prepared_blob(&mut invalid, "text", 10, fail),
        Err(Error::Storage)
    );
}
#[cfg(not(target_arch = "wasm32"))]
#[test]
fn latest_create_checks_the_full_card_including_unknown_fields_on_reopen() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("cards.db");
    let mut store = Store::open(&path, Default::default()).unwrap();
    let original = CardRecord::new("a", "text", 1, "original", vec![7]).unwrap();
    let mut wire = original.encode();
    wire.extend_from_slice(&[0x08, 1, 0xa2, 0x06, 1, 0xff]);
    let card = CardRecord::decode(&wire).unwrap();
    assert_eq!(original.summary(), card.summary());
    store.create_local("create-a", &card).unwrap();
    drop(store);
    let store = Store::open_existing(&path, Default::default()).unwrap();
    assert_eq!(store.card("a").unwrap().unwrap().original_bytes(), wire);
    // A validly packed replacement with identical visible fields still
    // differs from the committed card and must fail the final hash check.
    store
        .connection
        .execute(
            "UPDATE cards SET payload=?1 WHERE id='a'",
            [envelope::encode(&original).unwrap()],
        )
        .unwrap();
    drop(store);
    assert!(matches!(
        Store::open_existing(&path, Default::default()),
        Err(Error::Integrity)
    ));
}
#[test]
fn latest_card_events_survive_v27_migration_and_reject_stale_payloads() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("cards.db");
    let mut store = Store::open(&path, Default::default()).unwrap();
    for id in ["a", "b"] {
        let card = CardRecord::new(id, "text", 1, "original", vec![7]).unwrap();
        store.create_local(&format!("create-{id}"), &card).unwrap();
    }
    let before = envelope::encode(&store.card("b").unwrap().unwrap()).unwrap();
    store
        .rename(
            &RenameRequest {
                operation_id: "rename-b".into(),
                card_id: "b".into(),
                expected_revision: 1,
                title: "updated".into(),
            },
            || Ok(()),
        )
        .unwrap();
    // Exercise both sides of the migration without relying on a history index.
    store
        .connection
        .execute_batch(concat!(
            include_str!("../../tests/schemas/without_reviewed_history.sql"),
            "PRAGMA user_version=27;"
        ))
        .unwrap();
    drop(store);
    let store = Store::open_existing(&path, Default::default()).unwrap();
    store.integrity_check().unwrap();
    store
        .connection
        .execute("UPDATE cards SET payload=?1 WHERE id='b'", [before])
        .unwrap();
    assert_eq!(store.integrity_check(), Err(Error::Integrity));
}
#[cfg(target_os = "windows")]
#[test]
fn activation_validates_once_per_open_and_rejects_damage_after_probe() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("workbench.db");
    let trust = crate::audit::TrustedLog {
        id: "activation-test".into(),
        key: ed25519_dalek::SigningKey::from_bytes(&[47; 32]).verifying_key(),
    };
    let mut store = Store::open_audited(&path, Default::default(), true, trust.clone()).unwrap();
    store
        .create_local(
            "create",
            &CardRecord::new("card", "text", 1, "kept", vec![1]).unwrap(),
        )
        .unwrap();
    drop(store);
    for _ in 0..2 {
        INTEGRITY_PASSES.with(|count| count.set(0));
        let candidate = ActivationCandidate::inspect(&path, &trust).unwrap();
        assert_eq!(INTEGRITY_PASSES.with(|count| count.get()), 0);
        let opened = candidate
            .open(&path, Default::default(), trust.clone())
            .unwrap();
        assert!(opened.card("card").unwrap().is_some());
        assert_eq!(INTEGRITY_PASSES.with(|count| count.get()), 1);
    }
    let candidate = ActivationCandidate::inspect(&path, &trust).unwrap();
    Connection::open(&path)
        .unwrap()
        .execute_batch(
            "UPDATE cards SET payload=x'01' WHERE id='card'; DROP INDEX read_archive_preparations",
        )
        .unwrap();
    let before = std::fs::read(&path).unwrap();
    INTEGRITY_PASSES.with(|count| count.set(0));
    assert!(candidate.open(&path, Default::default(), trust).is_err());
    assert_eq!(INTEGRITY_PASSES.with(|count| count.get()), 1);
    assert_eq!(std::fs::read(&path).unwrap(), before);
}
#[test]
fn bound_current_wal_open_verifies_once_and_rechecks_on_every_open() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("open.db");
    let key = ed25519_dalek::SigningKey::from_bytes(&[47; 32]);
    let trust = crate::audit::TrustedLog {
        id: "open-test".into(),
        key: key.verifying_key(),
    };
    let mut store = Store::open_audited(&path, Default::default(), true, trust.clone()).unwrap();
    store
        .create_local(
            "create",
            &CardRecord::new("card", "text", 1, "kept", vec![1]).unwrap(),
        )
        .unwrap();
    drop(store);
    // Also exercise repair of a derived index under the verified transaction.
    let raw = Connection::open(&path).unwrap();
    raw.execute_batch("DROP INDEX read_archive_preparations")
        .unwrap();
    drop(raw);
    let writer = Connection::open(&path).unwrap();
    writer.execute_batch("BEGIN IMMEDIATE").unwrap();
    assert!(matches!(
        Store::open_audited(&path, Default::default(), false, trust.clone()),
        Err(Error::StorageBusy)
    ));
    writer.execute_batch("ROLLBACK").unwrap();
    drop(writer);
    for _ in 0..2 {
        INTEGRITY_PASSES.with(|count| count.set(0));
        let reopened =
            Store::open_audited(&path, Default::default(), false, trust.clone()).unwrap();
        assert!(reopened.card("card").unwrap().is_some());
        assert_eq!(INTEGRITY_PASSES.with(|count| count.get()), 1);
    }
    let raw = Connection::open(&path).unwrap();
    raw.execute_batch("UPDATE cards SET payload=x'01' WHERE id='card'")
        .unwrap();
    drop(raw);
    INTEGRITY_PASSES.with(|count| count.set(0));
    assert!(Store::open_audited(&path, Default::default(), false, trust).is_err());
    assert_eq!(INTEGRITY_PASSES.with(|count| count.get()), 1);
}
#[test]
#[cfg(any(windows, unix))]
fn explicit_native_vfs_uses_authority_lock_when_snapshots_are_disabled() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("vfs-owner.db");
    let mut owner = Store::open(&path, EventBudget::default()).unwrap();
    let lease = owner.pin_service_authority().unwrap();
    let copy = dir.path().join("vfs-copy.db");
    owner.snapshot_to(&copy, 32 * 1024 * 1024).unwrap();
    let vfs = if cfg!(windows) { "win32" } else { "unix" };
    let mut other = Store::open_adapter(
        &copy,
        EventBudget::default(),
        false,
        Some(vfs),
        false,
        None,
        AuthorityProfile::Native,
    )
    .unwrap();
    assert!(other.snapshot_origin.is_none());
    let config =
        crate::service_config::Config::encode(crate::service_config::proto::Configuration {
            schema_version: 1,
            id: "locked-api".into(),
            revision: 1,
            namespace: vec![4; 32],
            retention_ms: 1000,
            service: "service.example".into(),
            handler: "api".into(),
            package_sha256: vec![5; 32],
            disabled: false,
            principals: vec![],
            approval_references: vec![],
        })
        .unwrap();
    assert_eq!(
        other.save_service_config_local(&config, 0),
        Err(Error::StorageBusy)
    );
    lease.check().unwrap();
    drop(owner);
    other.pin_service_authority().unwrap();
    other.save_service_config_local(&config, 0).unwrap();
    assert!(matches!(
        Store::open_adapter(
            &path,
            EventBudget::default(),
            false,
            Some("morrow-unregistered-vfs"),
            false,
            None,
            AuthorityProfile::Native,
        ),
        Err(Error::Storage)
    ));
}
#[test]
#[cfg(not(target_arch = "wasm32"))]
fn native_unknown_backing_cannot_be_classified_as_memory_writer() {
    let connection = Connection::open_in_memory().unwrap();
    assert_eq!(
        native_service_authority_supported(&connection, Path::new(":memory:"), None),
        Ok(false)
    );
    assert!(
        native_service_authority_supported(&connection, Path::new("unknown.db"), None).is_err()
    );
    assert!(
        native_service_authority_supported(&connection, Path::new(":memory:"), Some("custom-vfs"))
            .is_err()
    );
}
#[test]
fn sqlite_full_during_raw_stage_leaves_no_partial_blob() {
    let dir = tempfile::tempdir().unwrap();
    let mut store = Store::open(&dir.path().join("full.db"), EventBudget::default()).unwrap();
    let pages: i64 = store
        .connection
        .query_row("PRAGMA page_count", [], |r| r.get(0))
        .unwrap();
    store
        .connection
        .pragma_update(None, "max_page_count", pages)
        .unwrap();
    let result = store.stage_blob(&mut std::io::repeat(7), 1024 * 1024, None, 0);
    assert!(matches!(result, Err(Error::StorageFull)));
    assert!(store.list_blobs_local("", 128).unwrap().is_empty());
    store.integrity_check().unwrap();
}

#[test]
fn sqlite_full_rolls_back_all_three_records() {
    let dir = tempfile::tempdir().unwrap();
    let mut store = Store::open(&dir.path().join("full.db"), EventBudget::default()).unwrap();
    let pages: i64 = store
        .connection
        .query_row("PRAGMA page_count", [], |r| r.get(0))
        .unwrap();
    store
        .connection
        .pragma_update(None, "max_page_count", pages)
        .unwrap();
    let mut seed = 0x12345678u32;
    let body: Vec<u8> = (0..512 * 1024)
        .map(|_| {
            seed ^= seed << 13;
            seed ^= seed >> 17;
            seed ^= seed << 5;
            seed as u8
        })
        .collect();
    let card = CardRecord::new("large", "unknown", 1, "test", body).unwrap();
    assert_eq!(store.create_local("full", &card), Err(Error::StorageFull));
    assert!(store.card("large").unwrap().is_none());
    assert_eq!(store.lookup("full").unwrap(), Lookup::Absent);
    assert!(store.pending(0, 10).unwrap().is_empty());
    store.integrity_check().unwrap();
}

#[test]
fn sqlite_full_rolls_back_forward_format_migration() {
    let dir = tempfile::tempdir().unwrap();
    let mut store = Store::open(
        &dir.path().join("migration-full.db"),
        EventBudget::default(),
    )
    .unwrap();
    let original = CardRecord::new("card", "unknown", 1, "original", vec![0, 255]).unwrap();
    store.create_local("seed", &original).unwrap();
    let pages: i64 = store
        .connection
        .query_row("PRAGMA page_count", [], |r| r.get(0))
        .unwrap();
    store
        .connection
        .pragma_update(None, "max_page_count", pages)
        .unwrap();
    let mut seed = 0x12345678u32;
    let body: Vec<u8> = (0..512 * 1024)
        .map(|_| {
            seed ^= seed << 13;
            seed ^= seed >> 17;
            seed ^= seed << 5;
            seed as u8
        })
        .collect();
    let migration = crate::content_migration::ContentMigration {
        operation_id: "migrate-full".into(),
        source_card: original.encode(),
        target_format_version: 2,
        body,
        preview_text: "new preview".into(),
    };
    assert_eq!(
        store.migrate_content_with_evidence(&migration, &[], || Ok(())),
        Err(Error::StorageFull)
    );
    assert_eq!(
        store.card("card").unwrap().unwrap().encode(),
        original.encode()
    );
    assert_eq!(store.lookup("migrate-full").unwrap(), Lookup::Absent);
    assert_eq!(store.pending(0, 10).unwrap().len(), 1);
    store.integrity_check().unwrap();
}
