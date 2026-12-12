#![cfg(target_os = "windows")]
use capnp::{
    message::{Builder, ReaderOptions},
    serialize,
};
use morrow_core::plugin_package::{
    Package,
    proto::{Capability, TransformHandler},
};
use morrow_workbench_host::{
    Workbench, content_api_capnp as content, host_capnp as wire, protocol,
};
use morrow_workbench_plugin::{Idea, PACKAGE_VERSION};
#[test]
fn concurrent_frames_use_the_digest_of_each_normalized_schema() {
    use sha2::{Digest, Sha256};
    let expected = |schema: &str| -> [u8; 32] {
        Sha256::digest(schema.replace("\r\n", "\n").as_bytes()).into()
    };
    let host = expected(include_str!("../schemas/host.capnp"));
    let content = expected(include_str!("../schemas/content_api.capnp"));
    assert_ne!(host, content);
    std::thread::scope(|scope| {
        for _ in 0..4 {
            scope.spawn(|| {
                for _ in 0..16 {
                    assert_eq!(protocol::digest(), host);
                    assert_eq!(morrow_workbench_host::content_api::digest(), content);
                }
            });
        }
    });
}
fn package() -> Package {
    let module = std::fs::read(
        std::env::var("MORROW_WORKBENCH_WASM").expect("real compiled Rust guest path"),
    )
    .unwrap();
    let mut manifest = Package::manifest_for_transform(
        "test.cards-owner",
        PACKAGE_VERSION,
        &module,
        [
            (
                "studio.command",
                "morrow.studio.request.v1",
                "morrow.studio.response.v1",
            ),
            (
                "workbench.command",
                "morrow.workbench.request.v1",
                "morrow.workbench.response.v1",
            ),
            (
                "workbench.tasks.v2",
                "morrow.workbench.tasks.request.v2",
                "morrow.workbench.tasks.response.v2",
            ),
            (
                "workbench.cards.v2",
                "morrow.workbench.cards.request.v2",
                "morrow.workbench.cards.response.v2",
            ),
        ]
        .into_iter()
        .map(|(handler, input_type, output_type)| TransformHandler {
            handler: handler.into(),
            input_type: input_type.into(),
            output_type: output_type.into(),
            max_input_bytes: 65536,
            max_output_bytes: 65536,
        })
        .collect(),
    );
    manifest.requested_capabilities = vec![
        Capability::CreateContent as i32,
        Capability::EditContent as i32,
        Capability::ReadContent as i32,
    ];
    Package::build(manifest, &module).unwrap()
}

fn request(
    action: wire::Action,
    id: &str,
    operation: &str,
    revision: u64,
    capture: bool,
) -> Vec<u8> {
    let mut message = Builder::new_default();
    let mut request = message.init_root::<wire::request::Builder>();
    request.set_version(1);
    request.set_digest(&protocol::digest());
    request.set_action(action);
    request.set_id(id);
    request.set_operation(operation);
    request.set_revision(revision);
    request.set_limit(1);
    if capture {
        request.set_capture_scope("unvalidated-editor-scope");
    }
    serialize::write_message_to_words(&message)
}
fn reply(host: &mut Workbench, request: &[u8]) -> capnp::message::Reader<serialize::OwnedSegments> {
    let bytes = protocol::respond(host, request).unwrap();
    assert!(bytes.len() <= 128 * 1024);
    serialize::read_message(&mut bytes.as_slice(), ReaderOptions::new()).unwrap()
}

const RECORDS: &str = "morrow.content.page.records.v1";

fn page(kind: &str, cursor: &str, limit: u32, payload: &[u8], capture: bool) -> Vec<u8> {
    let mut message = Builder::new_default();
    let mut r = message.init_root::<wire::request::Builder>();
    r.set_version(1);
    r.set_digest(&protocol::digest());
    r.set_action(wire::Action::PageVersioned);
    r.set_kind(kind);
    r.set_cursor(cursor);
    r.set_limit(limit);
    r.set_payload(payload);
    if capture {
        r.set_capture_scope("unvalidated-editor-scope");
    }
    serialize::write_message_to_words(&message)
}

fn assert_mixed_page(host: &mut Workbench, read_only: bool) {
    for kind in ["", "morrow.content.page.records.v2", RECORDS] {
        let response = reply(host, &page(kind, "", 0, &[], false));
        let r = response.get_root::<wire::response::Reader>().unwrap();
        assert_eq!(r.get_error().unwrap().to_str().unwrap(), "");
        assert_eq!(r.get_read_only(), read_only);
        let ids = r.get_ids().unwrap();
        assert_eq!(ids.len(), 2);
        assert_eq!(ids.get(0).unwrap().to_str().unwrap(), "card");
        assert_eq!(ids.get(1).unwrap().to_str().unwrap(), "second");
        assert_eq!(r.get_cursor().unwrap().to_str().unwrap(), "second");
        let mut bytes = r.get_payload().unwrap();
        if kind != RECORDS {
            assert!(bytes.is_empty());
            continue;
        }
        assert_eq!(&bytes[..8], b"MVP1\x02\0\0\0");
        bytes = &bytes[8..];
        for (id, revision) in [("card", 2u64), ("second", 1u64)] {
            let single = reply(
                host,
                &request(wire::Action::ReadVersioned, id, "", 0, false),
            );
            let row = single.get_root::<wire::response::Reader>().unwrap();
            assert_eq!(row.get_revision(), revision);
            let envelope = row.get_payload().unwrap();
            assert!(!envelope.is_empty());
            assert_eq!(&bytes[..8], &revision.to_le_bytes());
            assert_eq!(&bytes[8..12], &(envelope.len() as u32).to_le_bytes());
            assert_eq!(&bytes[12..12 + envelope.len()], envelope);
            bytes = &bytes[12 + envelope.len()..];
        }
        assert!(bytes.is_empty());
    }
    for invalid in [
        page(RECORDS, "", 1, &[1], false),
        page(RECORDS, "", 1, &[], true),
        page(RECORDS, "", 4097, &[], false),
    ] {
        let response = reply(host, &invalid);
        let r = response.get_root::<wire::response::Reader>().unwrap();
        assert!(!r.get_error().unwrap().is_empty());
        assert!(r.get_payload().unwrap().is_empty());
        assert_eq!(r.get_ids().unwrap().len(), 0);
    }
}

#[test]
fn private_routes_preserve_migration_receipts_and_reject_incomplete_capture() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("db");
    let mut host = Workbench::open(&path, Some(package())).unwrap();
    host.create(
        "seed",
        Idea {
            id: "card".into(),
            title: "Card".into(),
            category: "进行中".into(),
            stage: "计划中".into(),
            todos: vec!["same".into(), "same".into()],
            completed: vec!["same".into()],
            ..Default::default()
        },
    )
    .unwrap();
    let plan = host.plan_tasks_migration("card").unwrap();
    for action in [
        wire::Action::ReadVersioned,
        wire::Action::PageVersioned,
        wire::Action::PlanTasksMigration,
        wire::Action::MigrateTasks,
        wire::Action::EditTasks,
        wire::Action::EditCard,
        wire::Action::QueryVersioned,
    ] {
        let response = reply(
            &mut host,
            &request(action, "card", &plan.operation, 1, true),
        );
        let r = response.get_root::<wire::response::Reader>().unwrap();
        assert!(
            r.get_error()
                .unwrap()
                .to_str()
                .unwrap()
                .contains("capture metadata")
        );
        assert!(r.get_payload().unwrap().is_empty());
        assert_eq!(host.read("card").unwrap().revision, 1);
    }
    let frame = request(
        wire::Action::MigrateTasks,
        "card",
        &plan.operation,
        1,
        false,
    );
    for repeated in [false, true] {
        let response = reply(&mut host, &frame);
        let r = response.get_root::<wire::response::Reader>().unwrap();
        assert_eq!(r.get_error().unwrap().to_str().unwrap(), "");
        assert_eq!(r.get_revision(), 2);
        let envelope =
            serialize::read_message(&mut r.get_payload().unwrap(), ReaderOptions::new()).unwrap();
        let e = envelope.get_root::<content::envelope::Reader>().unwrap();
        assert_eq!(e.get_kind().unwrap(), content::EnvelopeKind::Commit);
        assert_eq!(e.get_repeated(), repeated);
        assert_eq!(e.get_source_revision(), 1);
        let record = e.get_record().unwrap();
        assert_eq!(record.get_format_version(), 2);
        assert_eq!(record.get_tasks().unwrap().len(), 2);
        assert_eq!(record.get_ambiguous_count(), 2);
    }
    host.create(
        "seed-b",
        Idea {
            id: "second".into(),
            title: "Legacy".into(),
            category: "进行中".into(),
            stage: "计划中".into(),
            ..Default::default()
        },
    )
    .unwrap();
    assert_mixed_page(&mut host, false);
    // Closing the sole owner and reopening without any guest still permits
    // typed reads and enumeration. No migration or plugin execution is needed.
    drop(host);
    let mut readonly = Workbench::open(&path, None).unwrap();
    assert_mixed_page(&mut readonly, true);
    for action in [wire::Action::ReadVersioned, wire::Action::PageVersioned] {
        let response = reply(&mut readonly, &request(action, "card", "", 0, false));
        let r = response.get_root::<wire::response::Reader>().unwrap();
        assert_eq!(r.get_error().unwrap().to_str().unwrap(), "");
        assert!(r.get_read_only());
        if action == wire::Action::ReadVersioned {
            assert_eq!(r.get_revision(), 2);
        } else {
            assert!(r.get_payload().unwrap().is_empty());
            assert_eq!(r.get_ids().unwrap().len(), 1);
            assert_eq!(
                r.get_ids().unwrap().get(0).unwrap().to_str().unwrap(),
                "card"
            );
        }
    }
}

#[test]
fn non_idea_page_advances_physical_cursor_then_returns_empty_tail() {
    use morrow_audit::session::{OpenMode, Session};
    use morrow_core::content::CardRecord;
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("db");
    let mut session = Session::open(&path, Default::default(), OpenMode::Initialize).unwrap();
    let card = CardRecord::new("other", "text", 1, "Other", vec![7]).unwrap();
    session
        .runtime()
        .store_local_mut()
        .create_local("seed", &card)
        .unwrap();
    drop(session);
    let mut host = Workbench::open(&path, None).unwrap();
    for (after, expected) in [("", "other"), ("other", "")] {
        let response = reply(&mut host, &page(RECORDS, after, 1, &[], false));
        let r = response.get_root::<wire::response::Reader>().unwrap();
        assert_eq!(r.get_error().unwrap().to_str().unwrap(), "");
        assert_eq!(r.get_cursor().unwrap().to_str().unwrap(), expected);
        assert_eq!(r.get_ids().unwrap().len(), 0);
        assert!(r.get_payload().unwrap().is_empty());
    }
}
