use super::*;
use crate::{Engine, Reply, Request as Command};
use morrow_core::plugin_package::io;

const ID: &str = "org.example.morrow.service-admin-test";
const HANDLER: &str = "morrow.service.admin.test.v1";

fn request(action: &str, plugin: Value) -> Command {
    serde_json::from_value(json!({"action": action, "plugin": plugin})).unwrap()
}

fn service(engine: &mut Engine, action: &str, data: Value) -> Result<Reply> {
    engine.execute(request(
        &format!("plugin_service_{action}"),
        json!({"serviceAdmin": data}),
    ))
}

fn committed(engine: &mut Engine, action: &str, data: Value) -> Value {
    let reply = service(engine, action, data).unwrap();
    assert_eq!(reply.effect, "committed");
    reply.plugin.unwrap()
}

fn inert_service_guest() -> Package {
    // A Wasm module exporting a one-page memory and a morrow_run that returns zero.
    let wasm = b"\0asm\x01\0\0\0\x01\x05\x01\x60\0\x01\x7f\x03\x02\x01\0\x05\x03\x01\0\x01\x07\x17\x02\x06memory\x02\0\x0amorrow_run\0\0\x0a\x06\x01\x04\0\x41\0\x0b";
    let mut manifest = Package::manifest_for_task(ID, "1.0.0", wasm, vec![]);
    manifest.required_features.push(io::FEATURE.into());
    let mut declaration = io::declaration(SERVICE_CAPABILITIES.to_vec(), vec![HANDLER.into()]);
    declaration.service_schema_sha256 = morrow_core::service::schema_digest().to_vec();
    manifest.io_declaration = Some(declaration);
    Package::build(manifest, wasm).unwrap()
}

#[test]
fn service_admin_preserves_windows_records_and_requires_current_approvals() {
    let directory = tempfile::tempdir().unwrap();
    let database = directory.path().join("hmos-development.sqlite");
    let mut engine = Engine::open(&database).unwrap();
    let fixture = inert_service_guest();
    let digest = hex(&fixture.digest());
    let revision = engine
        .execute(request("plugin_list", json!({})))
        .unwrap()
        .plugin
        .unwrap()["revision"]
        .clone();
    let imported = engine
        .import_from(
            request(
                "plugin_import",
                json!({
                    "id": ID, "digest": digest, "revision": revision
                }),
            ),
            &mut fixture.archive(),
        )
        .unwrap()
        .plugin
        .unwrap();
    let import_revision = imported["revision"].clone();
    let list = engine
        .execute(request("plugin_list", json!({})))
        .unwrap()
        .plugin
        .unwrap();
    assert_eq!(list["entries"][0]["serviceHandlers"], json!([HANDLER]));

    let auth = committed(
        &mut engine,
        "issue_authentication",
        json!({
            "expectedRevision": "0", "principalId": "alice", "lifetimeDays": 1
        }),
    );
    let token = Zeroizing::new(auth["token"].as_str().unwrap().to_owned());
    let reference = auth["authority"]["reference"].clone();
    let auth_key = key(reference.as_str().unwrap()).unwrap();
    let stored = engine
        .host
        .store_local()
        .load_service_authority(&auth_key)
        .unwrap()
        .unwrap();
    let Some(Kind::Authentication(proof)) = &stored.value().kind else {
        panic!("expected verifier");
    };
    assert!(proof.token_sha256.as_slice() == &Sha256::digest(token.as_bytes())[..]);
    assert!(!auth["authority"].to_string().contains(token.as_str()));

    let mut form = json!({
        "expectedRevision": "0", "registryRevision": import_revision, "packageId": ID, "packageDigest": digest,
        "service": "service.fixture", "handler": HANDLER, "retentionMs": "86400000",
        "principals": [{"id": "alice", "authenticationReference": reference, "scopes": [
            {"kind": 4, "cardId": "card-1", "attachmentId": "image-1"},
            {"kind": 2, "cardId": "card-1", "attachmentId": ""}
        ]}]
    });
    assert!(service(&mut engine, "save_configuration", form.clone()).is_err());
    let approved = engine.execute(request("plugin_io_approve", json!({
        "id": ID, "digest": digest, "revision": import_revision, "approvedIo": ["http-listen","http-publish"]
    }))).unwrap().plugin.unwrap();
    assert!(service(&mut engine, "save_configuration", form.clone()).is_err());
    form["registryRevision"] = approved["revision"].clone();
    let config =
        committed(&mut engine, "save_configuration", form.clone())["configuration"].clone();
    assert_eq!(config["principals"][0]["scopes"][0]["kind"], 2);

    let mut publication = json!({
        "configId": config["id"], "configDigest": config["digest"], "configRevision": config["revision"],
        "reference": config["approvalReferences"][0], "expectedRevision": "0",
        "registryRevision": approved["revision"], "packageId": ID, "lifetimeDays": 7,
        "listenAddress": "0.0.0.0:8080", "tlsRequired": false, "method": "POST", "path": "/invoke", "queryPath": "/result"
    });
    assert!(service(&mut engine, "save_publication", publication.clone()).is_err());
    publication["listenAddress"] = json!("127.0.0.1:8080");
    let approval =
        committed(&mut engine, "save_publication", publication.clone())["authority"].clone();
    assert_eq!(approval["expiresMs"], auth["authority"]["expiresMs"]);
    assert_eq!(approval["publication"]["configDigest"], config["digest"]);
    assert!(service(&mut engine, "save_publication", publication.clone()).is_err());

    drop(engine);
    let mut engine = Engine::open(&database).unwrap();
    let readback = service(&mut engine, "configurations", json!({}))
        .unwrap()
        .plugin
        .unwrap();
    assert_eq!(readback["configurations"][0], config);
    let readback = service(&mut engine, "authorities", json!({}))
        .unwrap()
        .plugin
        .unwrap();
    assert!(!readback.to_string().contains(token.as_str()));
    assert!(
        readback["authorities"]
            .as_array()
            .unwrap()
            .contains(&approval)
    );

    let rotate = json!({
        "reference": reference, "expectedRevision": "1", "principalId": "alice", "lifetimeDays": 2
    });
    let rotated = committed(&mut engine, "issue_authentication", rotate.clone());
    assert_eq!(rotated["authority"]["reference"], reference);
    assert!(rotated["token"] != auth["token"]);
    assert!(service(&mut engine, "issue_authentication", rotate).is_err());

    form["configId"] = config["id"].clone();
    form["expectedRevision"] = config["revision"].clone();
    form["retentionMs"] = json!("120000");
    let changed = committed(&mut engine, "save_configuration", form)["configuration"].clone();
    assert_eq!(changed["namespace"], config["namespace"]);
    assert_eq!(changed["approvalReferences"], config["approvalReferences"]);
    assert!(changed["digest"] != config["digest"]);
    publication["expectedRevision"] = json!("1");
    assert!(service(&mut engine, "save_publication", publication.clone()).is_err());

    committed(
        &mut engine,
        "disable_authority",
        json!({"reference": reference, "expectedRevision": "2"}),
    );
    publication["configDigest"] = changed["digest"].clone();
    publication["configRevision"] = changed["revision"].clone();
    assert!(service(&mut engine, "save_publication", publication).is_err());
    let disabled = committed(
        &mut engine,
        "disable_configuration",
        json!({
            "configId": changed["id"], "expectedRevision": changed["revision"]
        }),
    );
    assert_eq!(disabled["configuration"]["disabled"], true);
}
