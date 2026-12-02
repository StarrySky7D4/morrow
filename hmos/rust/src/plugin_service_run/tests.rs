use std::{io::Cursor, path::{Path, PathBuf}, time::{Duration, Instant}};

use morrow_core::plugin_package::Package;
use reqwest::{Client, StatusCode};
use serde_json::{Value, json};
use zeroize::Zeroizing;

use crate::{SESSION, dispatch, hex};

const LOOPBACK: &str = "127.0.0.1:0";

struct Library;
impl Drop for Library {
    fn drop(&mut self) { dispatch(r#"{"action":"close"}"#); }
}

fn call(wire: Value) -> Value { serde_json::from_str(&dispatch(&wire.to_string())).unwrap() }
fn checked(wire: Value) -> Value {
    let reply = call(wire);
    assert_eq!(reply["ok"], true, "{}", reply["error"]);
    reply["plugin"].clone()
}

fn file(action: &str, plugin: Value, bytes: &[u8]) -> Value {
    let command = serde_json::from_value(json!({"action":action, "plugin":plugin})).unwrap();
    SESSION.lock().unwrap().as_mut().unwrap().import_from(command, &mut Cursor::new(bytes))
        .unwrap().plugin.unwrap()
}

fn admin(action: &str, args: Value) -> Value {
    checked(json!({"action":format!("plugin_service_{action}"), "plugin":{"serviceAdmin":args}}))
}

fn run(action: &str, args: Value) -> Value {
    checked(json!({"action":format!("plugin_service_run_{action}"), "plugin":{"serviceRun":args}}))
}

fn wait(phase: &str, submission: &str) -> Value {
    let until = Instant::now() + Duration::from_secs(10);
    loop {
        let state = run("status", json!({"submission":submission}))["run"].clone();
        if state["phase"] == phase { return state; }
        assert!(Instant::now() < until, "listener status {state:?}");
        std::thread::sleep(Duration::from_millis(20));
    }
}

fn network_case(
    https: bool, workspace: &Path, client: &Client, package: &Package, registry: &Value, fixture_root: &Path,
) {
    let id = &package.manifest().package_id;
    let digest = hex(&package.digest());
    let auth = admin("issue_authentication", json!({
        "expectedRevision":"0", "principalId":"fixture", "lifetimeDays":1
    }));
    let token = Zeroizing::new(auth["token"].as_str().unwrap().to_owned());
    let config = admin("save_configuration", json!({
        "expectedRevision":"0", "registryRevision":registry, "packageId":id, "packageDigest":digest,
        "service":"fixture.echo", "handler":"morrow.service.echo", "retentionMs":"600000",
        "principals":[{"id":"fixture","authenticationReference":auth["authority"]["reference"],"scopes":[]}]
    }))["configuration"].clone();
    let publication = admin("save_publication", json!({
        "configId":config["id"], "configDigest":config["digest"], "configRevision":config["revision"],
        "reference":config["approvalReferences"][0], "expectedRevision":"0", "registryRevision":registry,
        "packageId":id, "lifetimeDays":1, "listenAddress":LOOPBACK, "tlsRequired":https,
        "method":"POST", "path":"/invoke", "queryPath":"/result"
    }))["authority"].clone();

    let tls = if https {
        let pem = std::fs::read(fixture_root.join("MorrowDev96Certificate.pem")).unwrap();
        let key = Zeroizing::new(std::fs::read(fixture_root.join("MorrowDev96Key.pem")).unwrap());
        let fingerprint = file("plugin_service_run_certificate", json!({"serviceRun":{}}), &pem)["certificate"].clone();
        file("plugin_service_run_private_key", json!({"serviceRun":{"tlsIdentity":fingerprint}}), &key)["tlsIdentity"].clone()
    } else { json!("") };
    let submission = if https { "96".repeat(32) } else { "95".repeat(32) };
    let mut options = json!({
        "submission":submission, "configId":config["id"], "configDigest":config["digest"],
        "configRevision":config["revision"], "publication":publication["reference"],
        "publicationRevision":publication["revision"], "packageId":id, "packageDigest":digest, "registryRevision":registry,
        "tlsIdentity":tls, "options":{"lifetimeMs":60000,"maxJobs":64,"maxBytes":4194304,"maxCalls":4,
        "maxJobBytes":1048576,"maxTotalBytes":4194304,"maxRequestBytes":65536,"maxResponseBytes":65536,
        "maxHeaderBytes":16384,"maxConcurrent":1,"timeoutMs":10000}
    });
    let started = run("start", options.clone());
    assert_eq!(started["run"]["submission"], submission);
    let duplicate = call(json!({"action":"plugin_service_run_start","plugin":{"serviceRun":options}}));
    assert_eq!(duplicate["ok"], false);
    let status = wait("running", &submission);
    let address = status["address"].as_str().unwrap();
    let scheme = if https { "https" } else { "http" };
    let url = format!("{scheme}://{address}");
    let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
    runtime.block_on(async {
        let invalid = client.post(format!("{url}/invoke")).header("Idempotency-Key", "sample").send().await.unwrap();
        assert_eq!(invalid.status(), StatusCode::UNAUTHORIZED);
        let post = |path: &str, body: &'static str| client.post(format!("{url}/{path}"))
            .header("Idempotency-Key", "sample").bearer_auth(token.as_str()).body(body);
        let absent = post("result", "payload").send().await.unwrap();
        assert_eq!(absent.status(), StatusCode::NOT_FOUND);
        assert_eq!(absent.headers()["morrow-service-state"], "missing");
        for path in ["invoke","invoke","result"] {
            let response = post(path,"payload").send().await.unwrap();
            assert_eq!(response.status(), StatusCode::OK);
            assert_eq!(response.text().await.unwrap(), "payload");
        }
        let changed = post("invoke","different").send().await.unwrap();
        assert_eq!(changed.status(), StatusCode::CONFLICT);
    });
    if https {
        admin("disable_authority", json!({"expectedRevision":auth["authority"]["revision"],
            "reference":auth["authority"]["reference"]}));
    } else {
        run("stop", json!({"submission":submission}));
    }
    wait("exited", &submission);
    assert!(std::net::TcpStream::connect(address).is_err());
    run("ack", json!({"submission":submission}));
    if https { return; }

    checked(json!({"action":"close"}));
    checked(json!({"action":"workspace_open","path":workspace}));
    assert!(run("status", json!({}))["run"].is_null());
    let next = "97".repeat(32);
    options["submission"] = json!(next);
    run("start", options);
    let next_state = wait("running", &next);
    let next_address = next_state["address"].as_str().unwrap();
    runtime.block_on(async {
        let response = client.post(format!("http://{next_address}/result")).header("Idempotency-Key","sample")
            .bearer_auth(token.as_str()).body("payload").send().await.unwrap();
        assert_eq!(response.status(), StatusCode::OK);
        assert_eq!(response.text().await.unwrap(), "payload");
    });
    run("stop", json!({"submission":next}));
    wait("exited", &next);
    run("ack", json!({"submission":next}));
}

#[test]
#[ignore = "requires the separately built Windows SDK echo package and a synthetic TLS pair"]
fn stock_service_guest_runs_with_durable_http_and_tls() {
    let fixture_root = PathBuf::from(std::env::var_os("MORROW_HMOS_SERVICE_TEST_ROOT").expect("test fixture directory"));
    let bytes = std::fs::read(fixture_root.join("MorrowDev96ServiceEcho.mplugin")).unwrap();
    let package = Package::decode(&bytes).unwrap();
    let workspace = tempfile::tempdir().unwrap();
    let database = workspace.path().join("hmos-development.sqlite");
    let _owner = Library;
    checked(json!({"action":"workspace_open","path":database}));
    let catalog = checked(json!({"action":"plugin_list","plugin":{}}));
    let id = &package.manifest().package_id;
    let digest = hex(&package.digest());
    let imported = file("plugin_import", json!({"id":id,"digest":digest,"revision":catalog["revision"]}), &bytes);
    let enabled = checked(json!({"action":"plugin_enable","plugin":{
        "id":id,"digest":digest,"revision":imported["revision"],"enabled":true
    }}));
    let approved = checked(json!({"action":"plugin_io_approve","plugin":{
        "id":id,"digest":digest,"revision":enabled["revision"],"approvedIo":["http-listen","http-publish"]
    }}));
    let pem = std::fs::read(fixture_root.join("MorrowDev96Certificate.pem")).unwrap();
    let client = Client::builder().no_proxy().timeout(Duration::from_secs(4))
        .add_root_certificate(reqwest::Certificate::from_pem(&pem).unwrap()).build().unwrap();
    for https in [false,true] {
        network_case(https, &database, &client, &package, &approved["revision"], &fixture_root);
    }
}
