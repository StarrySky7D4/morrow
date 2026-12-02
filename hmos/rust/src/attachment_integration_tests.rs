//! Actual JSON/stream Engine scenarios, also used by the isolated native runner.
#![allow(dead_code)]
use crate::{Engine, Request};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    fs,
    io::{Cursor, Read, Write},
    path::Path,
};

fn request(value: Value) -> Request {
    serde_json::from_value(value).unwrap()
}
fn run(engine: &mut Engine, value: Value) -> Value {
    serde_json::to_value(engine.execute(request(value)).unwrap()).unwrap()
}
fn digest(bytes: &[u8]) -> String {
    Sha256::digest(bytes)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}
fn raw(text: &str) -> Value {
    json!({"text":text,"selection_base":-1,"selection_extent":-1,"affinity":0,"directional":false,"composing_start":-1,"composing_end":-1})
}
fn values(title: &str, description: &str, category: &str, stage: &str) -> Value {
    json!({"title":raw(title),"description":raw(description),"hypothesis":raw("kept hypothesis"),"conclusion":raw("kept finding"),
        "todos":raw(""),"category":category,"stage":stage})
}
fn draft_save(
    engine: &mut Engine,
    id: &str,
    draft: &str,
    kind: u32,
    revision: &str,
    expected: &str,
    operation: &str,
    values: &Value,
    assets: Value,
) -> Value {
    run(engine,json!({"action":"draft_save","draft":{"card_id":id,"draft_id":draft,"source_kind":kind,"source_revision":revision,
        "expected_generation":expected,"operation_id":operation,"values":values,"assets":assets}}))["drafts"][0].clone()
}
fn card(reply: &Value, id: &str) -> Value {
    reply["cards"]
        .as_array()
        .unwrap()
        .iter()
        .find(|c| c["id"] == id)
        .unwrap()
        .clone()
}
fn import_wire(
    id: &str,
    draft: &str,
    generation: &str,
    operation: &str,
    name: &str,
    kind: &str,
    bytes: &[u8],
) -> Value {
    json!({"action":"import_file","import_request":{"card_id":id,"draft_id":draft,"expected_generation":generation,"operation_id":operation,
        "name":name,"kind":kind,"byte_length":bytes.len().to_string(),"sha256":digest(bytes)}})
}
fn import_file(engine: &mut Engine, root: &Path, value: Value, bytes: &[u8], name: &str) -> Value {
    let spool = root.join(name);
    fs::write(&spool, bytes).unwrap();
    let reply = {
        let mut file = fs::File::open(&spool).unwrap();
        serde_json::to_value(engine.import_from(request(value), &mut file).unwrap()).unwrap()
    };
    fs::remove_file(&spool).unwrap();
    assert!(!spool.exists());
    reply["imports"][0].clone()
}
fn selection(id: &Value) -> Value {
    json!({"origin":2,"asset_id":id,"aliases":["attachment:raw-alias","😀"]})
}
fn export(engine: &mut Engine, value: Value, expected: &[u8]) {
    let mut bytes = Vec::new();
    let info = serde_json::to_value(engine.export_to(request(value), &mut bytes).unwrap()).unwrap();
    assert_eq!(bytes, expected);
    assert_eq!(info["byte_length"], expected.len().to_string());
    assert_eq!(info["sha256"], digest(expected));
}
fn fresh(root: &Path) -> Engine {
    fs::create_dir(root).expect("requires a NEW isolated fixture directory");
    Engine::open(&root.join("hmos-development.sqlite")).unwrap()
}

fn publication(
    action: &str,
    id: &str,
    source: &Value,
    draft: &Value,
    operation: &str,
    values: &Value,
) -> Value {
    json!({"action":action,"id":id,"source":source,"operation":operation,"draft_id":draft["scope"]["draft_id"],
        "generation":draft["generation"],"draft_operation":draft["operation_id"],"title":values["title"]["text"],
        "description":values["description"]["text"],"hypothesis":values["hypothesis"]["text"],"conclusion":values["conclusion"]["text"],
        "category":values["category"],"stage":values["stage"]})
}
fn reject(engine: &mut Engine, value: Value) -> String {
    engine.execute(request(value)).unwrap_err()
}

fn import_decision_wire(action: &str, original: &Value, generation: &str, operation: &str) -> Value {
    json!({"action": action, "import_decision": {"request": original, "operation": operation, "expected_generation": generation}})
}

#[test]
fn import_abandon_decision_survives_restart_and_cancellation_seals_the_original_operation() {
    let root = tempfile::tempdir().unwrap();
    let folder = root.path().join("import-decision");
    let mut engine = fresh(&folder);
    let id = "decision-card";
    let draft = "decision-draft";
    let input = values("Retained idea", "Unchanged saved input", "灵感", "待整理");
    draft_save(&mut engine, id, draft, 1, "0", "0", "original-draft", &input, json!([]));
    let bytes = b"exact fixture bytes";
    let imported = import_file(&mut engine, &folder, import_wire(id, draft, "1", "selected-original",
        "retained fixture.txt", "file", bytes), bytes, "retained.spool");
    let original = &imported["request"];
    let decision = |action| import_decision_wire(action, original, "1", "original-abandon");
    let list = json!({"action":"import_decision_list","import_decision":{}});
    let imports = json!({"action":"import_list","id":id,"draft_id":draft});
    let draft_read = json!({"action":"draft_read","id":id,"draft_id":draft});
    let draft_before = run(&mut engine, draft_read.clone())["drafts"].clone();
    let imports_before = run(&mut engine, imports.clone())["imports"].clone();

    assert!(reject(&mut engine, decision("import_decision_commit")).contains("ImportDecisionMissing"));
    assert_eq!(run(&mut engine, decision("import_decision_prepare"))["import_decisions"][0]["status"], "pending");
    assert!(reject(&mut engine, import_decision_wire("import_decision_prepare", original, "1", "second-abandon"))
        .contains("already has an abandonment decision"));
    drop(engine);

    let mut engine = Engine::open(&folder.join("hmos-development.sqlite")).unwrap();
    let observed = run(&mut engine, list.clone());
    assert_eq!(observed["effect"], "not_committed");
    assert_eq!(observed["import_decisions"][0]["operation"], "original-abandon");
    assert_eq!(observed["import_decisions"][0]["status"], "pending");
    assert!(run(&mut engine, json!({"action":"list"}))["cards"].as_array().unwrap().is_empty());
    engine.workspace_mode = true;
    let catalog = run(&mut engine, json!({"action":"workspace_page","workspace":{"token":"decision-catalog","index":0}}));
    assert_eq!(catalog["workspace"]["done"], true);
    assert!(catalog["cards"].as_array().unwrap().is_empty());
    assert_eq!(run(&mut engine, imports.clone())["imports"], imports_before);
    let cancelled = run(&mut engine, decision("import_decision_cancel"))["import_decisions"][0].clone();
    assert_eq!(cancelled["status"], "cancelled");
    assert_eq!(cancelled["decision_revision"], "2");
    assert_eq!(run(&mut engine, decision("import_decision_cancel"))["import_decisions"][0], cancelled);
    assert!(reject(&mut engine, decision("import_decision_commit")).contains("conflicts with current state"));
    assert_eq!(run(&mut engine, imports.clone())["imports"], imports_before);

    let fresh_decision = |action| import_decision_wire(action, original, "1", "confirmed-abandon");
    run(&mut engine, fresh_decision("import_decision_prepare"));
    let committed = run(&mut engine, fresh_decision("import_decision_commit"))["import_decisions"][0].clone();
    assert_eq!(committed["status"], "committed");
    assert_eq!(committed["cleanup_pending"], true);
    assert_eq!(run(&mut engine, imports.clone())["imports"][0]["phase"], "retired");
    drop(engine);

    let mut engine = Engine::open(&folder.join("hmos-development.sqlite")).unwrap();
    assert_eq!(run(&mut engine, fresh_decision("import_decision_commit"))["import_decisions"][0], committed);
    assert!(reject(&mut engine, fresh_decision("import_decision_cancel")).contains("conflicts with current state"));
    let cleaned = run(&mut engine, fresh_decision("import_decision_cleanup"))["import_decisions"][0].clone();
    assert_eq!(cleaned["status"], "committed");
    assert_eq!(cleaned["cleanup_pending"], false);
    assert_eq!(cleaned["committed_revision"], committed["committed_revision"]);
    assert!(run(&mut engine, imports)["imports"].as_array().unwrap().is_empty());
    assert_eq!(run(&mut engine, draft_read)["drafts"], draft_before);
    assert_eq!(run(&mut engine, list)["import_decisions"].as_array().unwrap().len(), 2);
}

#[test]
fn import_decision_conflict_cannot_follow_a_new_draft_generation_or_changed_request() {
    let root = tempfile::tempdir().unwrap();
    let folder = root.path().join("import-decision-conflict");
    let mut engine = fresh(&folder);
    let id = "conflict-card";
    let draft = "conflict-draft";
    let input = values("Retained original", "Unchanged", "灵感", "待整理");
    draft_save(&mut engine, id, draft, 1, "0", "0", "original-save", &input, json!([]));
    let bytes = b"fixture for generation drift";
    let imported = import_file(&mut engine, &folder, import_wire(id, draft, "1", "source-import",
        "drift fixture.txt", "file", bytes), bytes, "drift.spool");
    let original = &imported["request"];
    let decision = |action| import_decision_wire(action, original, "1", "abandon-original");
    run(&mut engine, decision("import_decision_prepare"));
    draft_save(&mut engine, id, draft, 1, "0", "1", "next-save", &input, json!([]));
    let readback = run(&mut engine, decision("import_decision_read"));
    assert_eq!(readback["effect"], "not_committed");
    assert_eq!(readback["import_decisions"][0]["status"], "conflict");
    assert_eq!(readback["import_decisions"][0]["cancellable"], true);
    assert!(reject(&mut engine, decision("import_decision_commit")).contains("conflicts with current state"));
    let mut altered = original.clone();
    altered["name"] = json!("other file.txt");
    assert!(reject(&mut engine, import_decision_wire("import_decision_cancel", &altered, "1", "abandon-original"))
        .contains("scope changed"));
    assert_eq!(run(&mut engine, decision("import_decision_cancel"))["import_decisions"][0]["status"], "cancelled");
    let current = run(&mut engine, json!({"action":"import_list","id":id,"draft_id":draft}));
    assert_eq!(current["imports"][0]["phase"], "ready");
    assert_eq!(current["imports"][0]["bytes_retained"], true);
}

#[test]
fn retired_draft_history_preserves_exact_text_and_closed_auxiliary_without_restoring_pins() {
    let root = tempfile::tempdir().unwrap();
    let folder = root.path().join("retired-draft-history");
    let mut engine = fresh(&folder);
    let id = "history-card";
    let draft = "history-draft";
    let mut input = values("原始草稿 🧪", "## original\r\nsecond paragraph", "实验", "待验证");
    input["description"]["selection_base"] = json!(6);
    input["description"]["selection_extent"] = json!(2);
    input["description"]["directional"] = json!(true);
    draft_save(&mut engine, id, draft, 1, "0", "0", "saved-original", &input, json!([]));
    let proof = |record: &Value, archive: &str| json!({"card_id":id, "draft_id":draft,
        "generation":record["generation"],"request_sha256":record["request_sha256"],"archive_operation":archive});
    let action = |name: &str, proof: Value, operation: &str| json!({"action":name,
        "draft_history":{"proof":proof,"operation":operation}});
    let main = b"original selected fixture payload";
    let first = import_file(&mut engine, &folder, import_wire(id, draft, "1", "pinned-history",
        "pinned-history.txt", "file", main), main, "pinned.spool");
    let active = draft_save(&mut engine, id, draft, 1, "0", "1", "saved-with-pin", &input, json!([selection(&first["asset_id"])]));
    assert_eq!(reject(&mut engine, action("draft_history_archive", proof(&active, ""), "archive-active")), "DraftHistorySnapshotChanged");
    let staged = b"unselected history fixture payload";
    let second = import_file(&mut engine, &folder, import_wire(id, draft, "2", "unselected-history",
        "unselected-history.txt", "file", staged), staged, "unselected.spool");
    let decision = |name| import_decision_wire(name, &second["request"], "2", "history-abandon-decision");
    run(&mut engine, decision("import_decision_prepare"));
    let retired = run(&mut engine, json!({"action":"draft_discard","id":id,"draft_id":draft,
        "generation":"2","operation":"retired-original"}))["drafts"][0].clone();
    assert_eq!(retired["current_active"], false);
    assert_eq!(retired["generation"], "3");
    let exact = proof(&retired, "");
    assert_eq!(reject(&mut engine, action("draft_history_archive", exact.clone(), "archive-history")), "DraftHistoryAuxiliaryOpen");
    assert_eq!(run(&mut engine, action("draft_history_read", exact.clone(), ""))["draft_history"]["blocked"], true);
    run(&mut engine, decision("import_decision_cancel"));
    let archived = run(&mut engine, action("draft_history_archive", exact.clone(), "archive-history"));
    assert_eq!(archived["draft_history"]["archive_operation"], "archive-history");
    assert_eq!(archived["drafts"][0], retired);
    assert_eq!(run(&mut engine, action("draft_history_archive", exact, "archive-history"))["effect"], "committed");
    assert_eq!(reject(&mut engine, action("draft_history_archive", proof(&retired, ""), "another-archive")), "DraftHistoryArchiveOperationChanged");
    assert!(run(&mut engine, json!({"action":"list"}))["cards"].as_array().unwrap().is_empty());
    drop(engine);

    let mut engine = Engine::open(&folder.join("hmos-development.sqlite")).unwrap();
    let exact = proof(&retired, "archive-history");
    let loaded = run(&mut engine, action("draft_history_read", exact.clone(), ""));
    assert_eq!(loaded["drafts"][0]["values"], retired["values"]);
    let mut output = Vec::new();
    let result = engine.export_to(request(action("draft_history_export", exact, "")), &mut output).unwrap();
    assert_eq!(result.sha256, digest(&output));
    let payload: Value = serde_json::from_slice(&output).unwrap();
    assert_eq!(payload["format"], "morrow.hmos.retired-editor-draft.v1");
    assert_eq!(payload["values"]["description"], input["description"]);
    assert_eq!(payload["attachments"][0]["sha256"], digest(main));
    assert_eq!(payload["released_blobs_included"], false);
    assert_eq!(payload["business_replay_authority"], false);
    assert_eq!(payload["auxiliary_journals"].as_array().unwrap().len(), 2);
    assert!(payload["auxiliary_journals"].as_array().unwrap().iter().all(|entry| entry["closed"] == true));
    assert!(!output.windows(main.len()).any(|slice| slice == main));
    let mut stale = proof(&retired, "");
    stale["request_sha256"] = json!("a".repeat(64));
    let mut empty = Vec::new();
    assert!(engine.export_to(request(action("draft_history_export", stale, "")), &mut empty).is_err());
    assert!(empty.is_empty());
}

#[test]
fn draft_archive_exports_exact_current_request_raw_values_and_pins_without_writing_the_journal() {
    let root = tempfile::tempdir().unwrap();
    let folder = root.path().join("draft-export");
    let mut engine = fresh(&folder);
    let id = "draft-export-card";
    let draft = "draft-export-draft";
    let mut input = values("原始草稿 🧪", "**raw**\r\nsecond row", "实验", "待验证");
    input["description"]["selection_base"] = json!(5);
    input["description"]["selection_extent"] = json!(2);
    input["description"]["directional"] = json!(true);
    input["initial_favorite"] = json!(true);
    draft_save(&mut engine, id, draft, 1, "0", "0", "begin-draft", &input, json!([]));
    let binary: Vec<u8> = (0..98_321).map(|offset| (offset % 251) as u8).collect();
    let imported = import_file(&mut engine, &folder,
        import_wire(id, draft, "1", "selected-fixture", "原件 🧪.bin", "file", &binary), &binary, "picked.spool");
    let preserved = draft_save(&mut engine, id, draft, 1, "0", "1", "confirmed-draft", &input,
        json!([selection(&imported["asset_id"])]));
    let reviewed = json!({"action":"draft_archive_export","id":id,"draft_id":draft,"generation":preserved["generation"],
        "draft_operation":preserved["operation_id"],"draft_request_sha256":preserved["request_sha256"]});
    let read = json!({"action":"draft_read","id":id,"draft_id":draft});
    let before = run(&mut engine, read.clone());

    let mut bytes = Vec::new();
    let metadata = engine.export_to(request(reviewed.clone()), &mut bytes).unwrap();
    assert_eq!(metadata.byte_length, bytes.len().to_string());
    assert_eq!(metadata.sha256, digest(&bytes));
    let mut archive = zip::ZipArchive::new(Cursor::new(bytes)).unwrap();
    assert_eq!(archive.len(), 4);
    let mut entry = |name: &str| {
        let mut data = Vec::new();
        archive.by_name(name).unwrap().read_to_end(&mut data).unwrap();
        data
    };
    let manifest: Value = serde_json::from_slice(&entry("manifest.json")).unwrap();
    assert_eq!(manifest["complete"], true);
    assert_eq!(manifest["read_only_recovery_copy"], true);
    assert_eq!(manifest["save_operation"], "confirmed-draft");
    assert_eq!(manifest["generation"], "2");
    assert_eq!(manifest["absence_proves_rollback"], false);
    let entries = manifest["files"].as_array().unwrap();
    assert_eq!(entries.len(), 3);
    for descriptor in entries {
        let payload = entry(descriptor["file"].as_str().unwrap());
        assert_eq!(descriptor["bytes"], payload.len());
        assert_eq!(descriptor["sha256"], digest(&payload));
    }
    let original_request = entry("request.pb");
    assert_eq!(manifest["request_sha256"], digest(&original_request));
    assert_eq!(preserved["request_sha256"], digest(&original_request));
    let raw: Value = serde_json::from_slice(&entry("raw-values.json")).unwrap();
    assert_eq!(raw["description"], input["description"]);
    assert_eq!(raw["initial_favorite"], true);
    assert_eq!(raw["assets"][0]["aliases"], preserved["values"]["assets"][0]["aliases"]);
    assert_eq!(raw["assets"][0]["id"], imported["asset_id"]);
    assert_eq!(entry("asset-0.bin"), binary);
    assert_eq!(run(&mut engine, read.clone()), before);
    assert!(engine.export_to(request(reviewed.clone()), &mut BrokenWriter).is_err());

    let mut wrong = reviewed.clone();
    wrong["draft_request_sha256"] = json!("0".repeat(64));
    let mut destination = Vec::new();
    assert_eq!(engine.export_to(request(wrong), &mut destination).unwrap_err(),
        "DraftExportSnapshotChanged");
    assert!(destination.is_empty());
    draft_save(&mut engine, id, draft, 1, "0", "2", "later-snapshot", &input, json!([]));
    assert_eq!(engine.export_to(request(reviewed), &mut destination).unwrap_err(),
        "DraftExportSnapshotChanged");
    assert!(destination.is_empty());
}

/// A complete existing/new-card import, confirmation, publication, retry,
/// removal and restart flow. Every operation uses actual Engine JSON + streams.
pub fn run_round_trip(root: &Path) -> Value {
    let mut engine = fresh(root);
    let first = run(
        &mut engine,
        json!({"action":"create","id":"existing-card","operation":"existing-create","title":"Existing card",
        "description":"original body","hypothesis":"kept hypothesis","conclusion":"kept finding","category":"实验","stage":"验证中"}),
    );
    let mut baseline = card(&first, "existing-card");
    for task in ["task-one", "task-two"] {
        let reply = run(
            &mut engine,
            json!({"action":"task_add","id":"existing-card","operation":format!("add-{task}"),
            "source":baseline["source"],"task_id":task,"text":"same task text"}),
        );
        baseline = card(&reply, "existing-card");
    }
    baseline = card(
        &run(
            &mut engine,
            json!({"action":"task_toggle","id":"existing-card","operation":"complete-one","source":baseline["source"],"task_id":"task-one","flag":true}),
        ),
        "existing-card",
    );
    let earlier_source = baseline["source"].clone();
    baseline = card(
        &run(
            &mut engine,
            json!({"action":"favorite","id":"existing-card","operation":"favorite-existing","source":baseline["source"],"flag":true}),
        ),
        "existing-card",
    );
    let mut edited = values(
        "Existing card",
        "file draft before autosave",
        "实验",
        "验证中",
    );
    draft_save(
        &mut engine,
        "existing-card",
        "existing-draft",
        0,
        baseline["revision"].as_str().unwrap(),
        "0",
        "existing-journal-first",
        &edited,
        json!([]),
    );
    let created_values = values("New file card", "new attachment body", "灵感", "待整理");
    draft_save(
        &mut engine,
        "new-card",
        "new-draft",
        1,
        "0",
        "0",
        "new-journal-first",
        &created_values,
        json!([]),
    );
    let bytes: Vec<u8> = (0..98_321).map(|n| (n % 251) as u8).collect();
    let imported = import_file(
        &mut engine,
        root,
        import_wire(
            "existing-card",
            "existing-draft",
            "1",
            "large-import",
            "跨块原文.bin",
            "file",
            &bytes,
        ),
        &bytes,
        "selected-large.spool",
    );
    let empty = import_file(
        &mut engine,
        root,
        import_wire(
            "existing-card",
            "existing-draft",
            "1",
            "empty-import",
            "empty.bin",
            "file",
            &[],
        ),
        &[],
        "selected-empty.spool",
    );
    assert_eq!(imported["phase"], "ready");
    assert_eq!(empty["request"]["sha256"], digest(&[]));
    export(
        &mut engine,
        json!({"action":"import_export","id":"existing-card","draft_id":"existing-draft","generation":"1","operation":"large-import"}),
        &bytes,
    );
    let selected = json!([
        selection(&imported["asset_id"]),
        selection(&empty["asset_id"])
    ]);
    let pinned = draft_save(
        &mut engine,
        "existing-card",
        "existing-draft",
        0,
        baseline["revision"].as_str().unwrap(),
        "1",
        "existing-journal-pins",
        &edited,
        selected.clone(),
    );
    assert_eq!(pinned["assets"].as_array().unwrap().len(), 2);
    assert_eq!(pinned["consumed_imports"].as_array().unwrap().len(), 2);
    edited["description"] = raw("text autosave keeps both selected pins");
    let confirmed = draft_save(
        &mut engine,
        "existing-card",
        "existing-draft",
        0,
        baseline["revision"].as_str().unwrap(),
        "2",
        "existing-journal-autosave",
        &edited,
        selected.clone(),
    );
    assert_eq!(confirmed["consumed_imports"], json!([]));
    assert_eq!(confirmed["values"]["assets"], selected);
    assert_eq!(
        run(&mut engine, json!({"action":"list"}))["cards"]
            .as_array()
            .unwrap()
            .len(),
        1
    );
    let query = run(
        &mut engine,
        json!({"action":"query","section":"概览","filter":"全部","text":"","sort":"最近添加"}),
    );
    assert_eq!(query["ids"], json!(["existing-card"]));
    drop(engine);
    let mut engine = Engine::open(&root.join("hmos-development.sqlite")).unwrap();
    export(
        &mut engine,
        json!({"action":"draft_asset_export","id":"existing-card","draft_id":"existing-draft","generation":"3","attachment_id":imported["asset_id"]}),
        &bytes,
    );
    export(
        &mut engine,
        json!({"action":"draft_asset_export","id":"existing-card","draft_id":"existing-draft","generation":"3","attachment_id":empty["asset_id"]}),
        &[],
    );
    let command = publication(
        "edit",
        "existing-card",
        &baseline["source"],
        &confirmed,
        "existing-business-publish",
        &edited,
    );
    let published = run(&mut engine, command.clone());
    let published_card = card(&published, "existing-card");
    assert_eq!(published_card["assets"].as_array().unwrap().len(), 2);
    assert_eq!(published_card["tasks"], baseline["tasks"]);
    assert_eq!(published_card["favorite"], true);
    assert_eq!(published_card["category"], "实验");
    assert_eq!(published_card["stage"], "验证中");
    assert_eq!(published_card["hypothesis"], baseline["hypothesis"]);
    assert_eq!(published_card["conclusion"], baseline["conclusion"]);
    let repeated = run(&mut engine, command.clone());
    assert_eq!(repeated["receipt_revision"], published["receipt_revision"]);
    assert_eq!(repeated["cards"], published["cards"]);
    let mut changed = command.clone();
    changed["description"] = json!("modified retry body");
    assert!(reject(&mut engine, changed).contains("Mismatch"));
    let mut changed = command.clone();
    changed["source"] = earlier_source;
    assert!(reject(&mut engine, changed).contains("source"));
    let mut changed = command.clone();
    changed["generation"] = json!("2");
    assert!(reject(&mut engine, changed).contains("generation"));
    let mut changed = command.clone();
    changed["draft_operation"] = json!("other-draft-save");
    assert!(!reject(&mut engine, changed).is_empty());
    // A lost business reply can coexist with later raw input. The old business
    // retry reconstructs its exact historical draft, never the later generation.
    let mut later_values = edited.clone();
    later_values["description"] = raw("later unsubmitted raw input");
    let later = draft_save(
        &mut engine,
        "existing-card",
        "existing-draft",
        0,
        baseline["revision"].as_str().unwrap(),
        "3",
        "later-raw-generation",
        &later_values,
        selected,
    );
    assert_eq!(later["generation"], "4");
    assert_eq!(
        run(&mut engine, command.clone())["receipt_revision"],
        published["receipt_revision"]
    );
    run(
        &mut engine,
        json!({"action":"draft_discard","id":"existing-card","draft_id":"existing-draft","generation":"4","operation":"retire-existing-draft"}),
    );
    assert_eq!(
        run(&mut engine, command.clone())["receipt_revision"],
        published["receipt_revision"]
    );
    let mut new_operation = command.clone();
    new_operation["operation"] = json!("unproven-new-business");
    assert!(!reject(&mut engine, new_operation).is_empty());
    // Select an imported asset into a new card and retry create after commit.
    let gif = b"GIF89a native new-card payload";
    let new_import = import_file(
        &mut engine,
        root,
        import_wire(
            "new-card",
            "new-draft",
            "1",
            "new-import",
            "新卡.gif",
            "gif",
            gif,
        ),
        gif,
        "new-card.spool",
    );
    let new_pin = draft_save(
        &mut engine,
        "new-card",
        "new-draft",
        1,
        "0",
        "1",
        "new-journal-pins",
        &created_values,
        json!([selection(&new_import["asset_id"])]),
    );
    let create_command = publication(
        "create",
        "new-card",
        &json!(""),
        &new_pin,
        "new-business-publish",
        &created_values,
    );
    let created = run(&mut engine, create_command.clone());
    assert_eq!(card(&created, "new-card")["assets"][0]["kind"], "gif");
    assert_eq!(
        run(&mut engine, create_command.clone())["receipt_revision"],
        "1"
    );
    let mut new_later = created_values.clone();
    new_later["title"] = raw("later raw new card input");
    draft_save(
        &mut engine,
        "new-card",
        "new-draft",
        1,
        "0",
        "2",
        "new-later-raw",
        &new_later,
        json!([selection(&new_import["asset_id"])]),
    );
    assert_eq!(
        run(&mut engine, create_command.clone())["receipt_revision"],
        "1"
    );
    run(
        &mut engine,
        json!({"action":"draft_discard","id":"new-card","draft_id":"new-draft","generation":"3","operation":"retire-new-draft"}),
    );
    assert_eq!(
        run(&mut engine, create_command.clone())["receipt_revision"],
        "1"
    );
    let mut changed = create_command.clone();
    changed["title"] = json!("changed create retry");
    assert!(!reject(&mut engine, changed).is_empty());
    // Remove one selected reference while preserving the empty file, TaskIds
    // and all other business fields through the original V2 transformer.
    let inventory = published_card["assets"].as_array().unwrap();
    let all: Vec<Value> = inventory
        .iter()
        .map(|a| json!({"origin":0,"asset_id":a["id"],"aliases":[]}))
        .collect();
    draft_save(
        &mut engine,
        "existing-card",
        "removal-draft",
        0,
        published_card["revision"].as_str().unwrap(),
        "0",
        "removal-journal-first",
        &edited,
        json!(all),
    );
    let remaining = json!([{"origin":0,"asset_id":empty["asset_id"],"aliases":[]}]);
    let removed = draft_save(
        &mut engine,
        "existing-card",
        "removal-draft",
        0,
        published_card["revision"].as_str().unwrap(),
        "1",
        "removal-journal-selected",
        &edited,
        remaining,
    );
    let removed_card = card(
        &run(
            &mut engine,
            publication(
                "edit",
                "existing-card",
                &published_card["source"],
                &removed,
                "remove-large-reference",
                &edited,
            ),
        ),
        "existing-card",
    );
    assert_eq!(removed_card["assets"].as_array().unwrap().len(), 1);
    assert_eq!(removed_card["assets"][0]["id"], empty["asset_id"]);
    for field in [
        "title",
        "description",
        "hypothesis",
        "conclusion",
        "category",
        "stage",
        "favorite",
        "tasks",
    ] {
        assert_eq!(removed_card[field], published_card[field]);
    }
    assert!(engine.export_to(request(json!({"action":"attachment_export","id":"existing-card","source":removed_card["source"],"generation":removed_card["revision"],"attachment_id":imported["asset_id"]})),&mut Vec::new()).is_err());
    drop(engine);
    let mut engine = Engine::open(&root.join("hmos-development.sqlite")).unwrap();
    let final_cards = run(&mut engine, json!({"action":"list"}));
    let existing = card(&final_cards, "existing-card");
    let new = card(&final_cards, "new-card");
    export(
        &mut engine,
        json!({"action":"attachment_export","id":"existing-card","source":existing["source"],"generation":existing["revision"],"attachment_id":empty["asset_id"]}),
        &[],
    );
    export(
        &mut engine,
        json!({"action":"attachment_export","id":"new-card","source":new["source"],"generation":new["revision"],"attachment_id":new_import["asset_id"]}),
        gif,
    );
    json!({"round_trip":"PASS","cross_32k_bytes":bytes.len(),"empty_payload":"PASS","selected_pin_autosave_restart":"PASS", "existing_and_new_publication":"PASS",
        "business_retry_after_new_raw_generation_and_discard":"PASS","remove_reference_preserves_fields_and_taskids":"PASS","spool_disappearance_export":"PASS"})
}

struct BrokenReader {
    data: Cursor<Vec<u8>>,
    delivered: bool,
}
impl Read for BrokenReader {
    fn read(&mut self, output: &mut [u8]) -> std::io::Result<usize> {
        if self.delivered {
            return Err(std::io::Error::other("provider read failed"));
        }
        self.delivered = true;
        let limit = output.len().min(7);
        self.data.read(&mut output[..limit])
    }
}
struct BrokenWriter;
impl Write for BrokenWriter {
    fn write(&mut self, _bytes: &[u8]) -> std::io::Result<usize> {
        Err(std::io::Error::other("output write failed"))
    }
    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}
pub fn run_failed_streams(root: &Path) -> Value {
    let mut engine = fresh(root);
    let original = run(
        &mut engine,
        json!({"action":"create","id":"stream-source","operation":"stream-source-create","title":"Unchanged business",
        "description":"original body","category":"灵感","stage":"待整理"}),
    );
    let source = card(&original, "stream-source");
    let values = values("Unchanged business", "raw draft", "灵感", "待整理");
    let initial = draft_save(
        &mut engine,
        "stream-source",
        "stream-draft",
        0,
        "1",
        "0",
        "stream-owner",
        &values,
        json!([]),
    );
    let bytes = b"provider stream payload";
    let mut bad = import_wire(
        "stream-source",
        "stream-draft",
        "1",
        "bad-hash",
        "bad.bin",
        "file",
        bytes,
    );
    bad["import_request"]["sha256"] = json!("00".repeat(32));
    assert!(
        engine
            .import_from(request(bad), &mut Cursor::new(bytes))
            .is_err()
    );
    let request_value = import_wire(
        "stream-source",
        "stream-draft",
        "1",
        "broken-stream",
        "broken.bin",
        "file",
        bytes,
    );
    assert!(
        engine
            .import_from(
                request(request_value),
                &mut BrokenReader {
                    data: Cursor::new(bytes.to_vec()),
                    delivered: false
                }
            )
            .is_err()
    );
    let short = import_wire(
        "stream-source",
        "stream-draft",
        "1",
        "short-stream",
        "short.bin",
        "file",
        bytes,
    );
    assert!(
        engine
            .import_from(request(short), &mut Cursor::new(&bytes[..3]))
            .is_err()
    );
    let extra = import_wire(
        "stream-source",
        "stream-draft",
        "1",
        "extra-empty",
        "extra.bin",
        "file",
        &[],
    );
    assert!(
        engine
            .import_from(request(extra), &mut Cursor::new(b"unexpected"))
            .is_err()
    );
    let pending = run(
        &mut engine,
        json!({"action":"import_list","id":"stream-source","draft_id":"stream-draft"}),
    );
    assert_eq!(pending["imports"].as_array().unwrap().len(), 4);
    for record in pending["imports"].as_array().unwrap() {
        assert_eq!(record["phase"], "pending");
        assert_eq!(record["bytes_retained"], false);
    }
    let unchanged = run(
        &mut engine,
        json!({"action":"draft_read","id":"stream-source","draft_id":"stream-draft"}),
    );
    assert_eq!(unchanged["drafts"][0], initial);
    assert_eq!(
        run(&mut engine, json!({"action":"list"}))["cards"],
        original["cards"]
    );
    let valid = import_file(
        &mut engine,
        root,
        import_wire(
            "stream-source",
            "stream-draft",
            "1",
            "valid-after-failures",
            "valid.bin",
            "file",
            bytes,
        ),
        bytes,
        "valid.spool",
    );
    let confirmed = draft_save(
        &mut engine,
        "stream-source",
        "stream-draft",
        0,
        "1",
        "1",
        "stream-selected",
        &values,
        json!([selection(&valid["asset_id"])]),
    );
    let mut command = publication(
        "edit",
        "stream-source",
        &source["source"],
        &confirmed,
        "stream-business",
        &values,
    );
    command["title"] = json!("different from confirmed raw");
    assert!(reject(&mut engine, command).contains("Mismatch"));
    assert_eq!(
        run(&mut engine, json!({"action":"list"}))["cards"],
        original["cards"]
    );
    assert!(engine.export_to(request(json!({"action":"draft_asset_export","id":"stream-source","draft_id":"stream-draft","generation":"2","attachment_id":valid["asset_id"]})),&mut BrokenWriter).is_err());
    let published = run(
        &mut engine,
        publication(
            "edit",
            "stream-source",
            &source["source"],
            &confirmed,
            "stream-business",
            &values,
        ),
    );
    let current = card(&published, "stream-source");
    assert!(engine.export_to(request(json!({"action":"attachment_export","id":"stream-source","source":current["source"],"generation":current["revision"],"attachment_id":valid["asset_id"]})),&mut BrokenWriter).is_err());
    assert_eq!(
        run(&mut engine, json!({"action":"list"}))["cards"],
        published["cards"]
    );
    assert!(engine.export_to(request(json!({"action":"attachment_export","id":"stream-source","source":source["source"],"generation":source["revision"],"attachment_id":valid["asset_id"]})),&mut Vec::new()).is_err());
    json!({"invalid_hash_and_stream_faults":"PASS","pending_is_not_admitted_asset":"PASS","business_unchanged_on_failure":"PASS","writer_errors_and_stale_source_export":"PASS"})
}

pub fn run_capacity(root: &Path) -> Value {
    let mut engine = fresh(root);
    let values = values("Unsubmitted owner", "private", "灵感", "待整理");
    draft_save(
        &mut engine,
        "capacity-import-target",
        "capacity-draft",
        1,
        "0",
        "0",
        "capacity-journal",
        &values,
        json!([]),
    );
    let bytes = b"capacity private import";
    import_file(
        &mut engine,
        root,
        import_wire(
            "capacity-import-target",
            "capacity-draft",
            "1",
            "capacity-import",
            "capacity.bin",
            "file",
            bytes,
        ),
        bytes,
        "capacity.spool",
    );
    for index in 0..256 {
        run(
            &mut engine,
            json!({"action":"create","id":format!("capacity-card-{index:03}"),"operation":format!("capacity-create-{index}"),
            "title":format!("Card {index}"),"description":"","category":"灵感","stage":"待整理"}),
        );
    }
    let cards = run(&mut engine, json!({"action":"list"}));
    assert_eq!(cards["cards"].as_array().unwrap().len(), 256);
    let query = run(
        &mut engine,
        json!({"action":"query","section":"概览","filter":"全部","text":"","sort":"标题排序"}),
    );
    assert_eq!(query["ids"].as_array().unwrap().len(), 256);
    assert!(
        query["ids"]
            .as_array()
            .unwrap()
            .iter()
            .all(|id| id.as_str().unwrap().starts_with("capacity-card-"))
    );
    let overflow = reject(
        &mut engine,
        json!({"action":"create","id":"capacity-overflow","operation":"capacity-overflow","title":"Overflow","category":"灵感","stage":"待整理"}),
    );
    assert!(overflow.contains("DevelopmentCardLimit"));
    assert_eq!(
        run(&mut engine, json!({"action":"list"}))["cards"],
        cards["cards"]
    );
    let imports = run(
        &mut engine,
        json!({"action":"import_list","id":"capacity-import-target","draft_id":"capacity-draft"}),
    );
    assert_eq!(imports["imports"].as_array().unwrap().len(), 1);
    json!({"private_imports_excluded_from_query_and_256_limit":"PASS","business_cards":256,"overflow_rejected":"PASS"})
}

#[cfg(test)]
#[test]
fn actual_engine_existing_and_new_asset_journals_publication_history_restart_and_removal() {
    let temp = tempfile::tempdir().unwrap();
    run_round_trip(&temp.path().join("round-trip"));
}
#[cfg(test)]
#[test]
fn actual_engine_stream_failures_preserve_business_and_do_not_admit_pending_imports() {
    let temp = tempfile::tempdir().unwrap();
    run_failed_streams(&temp.path().join("stream-failures"));
}
#[cfg(test)]
#[test]
fn actual_engine_private_imports_do_not_count_toward_256_business_cards() {
    let temp = tempfile::tempdir().unwrap();
    run_capacity(&temp.path().join("capacity"));
}
