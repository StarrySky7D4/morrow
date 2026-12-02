use std::{io::Cursor, path::{Path, PathBuf}, sync::Mutex, time::{Duration, Instant}};

use morrow_core::plugin_package::Package;
use reqwest::{Client, StatusCode};
use serde_json::{Value, json};
use zeroize::Zeroizing;

use crate::{SESSION, dispatch, hex};

const LOOPBACK: &str = "127.0.0.1:0";
static SERVICE_TEST_OWNER: Mutex<()> = Mutex::new(());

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

#[derive(Clone, Copy)]
enum ListenerTls { Plain, Files, Saved }

fn use_tls_files(root: &Path) -> Value {
    let pem = std::fs::read(root.join("MorrowDev96Certificate.pem")).unwrap();
    let key = Zeroizing::new(std::fs::read(root.join("MorrowDev96Key.pem")).unwrap());
    let fingerprint = file("plugin_service_run_certificate", json!({"serviceRun":{}}), &pem)["certificate"].clone();
    file("plugin_service_run_private_key", json!({"serviceRun":{"tlsIdentity":fingerprint}}), &key)["tlsIdentity"].clone()
}

fn saved_choice(record: &Value) -> Value {
    json!({"reference":record["reference"], "revision":record["revision"], "certificateSha256":record["certificateSha256"]})
}

fn network_case(
    mode: ListenerTls, workspace: &Path, client: &Client, package: &Package, registry: &Value, fixture_root: &Path,
) {
    let https = !matches!(mode, ListenerTls::Plain);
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

    let mut tls = if https { use_tls_files(fixture_root) } else { json!("") };
    let protected = if matches!(mode, ListenerTls::Saved) {
        let reference = "99".repeat(32);
        let saved = run("tls_save", json!({"tlsIdentity":tls, "tlsAdmin": {"reference":reference, "expectedRevision":"0"}}));
        assert_eq!(saved, json!({"reference":reference, "revision":"1", "certificateSha256":tls, "disabled":false, "available":true}));
        checked(json!({"action":"close"}));
        checked(json!({"action":"workspace_open","path":workspace}));
        assert!(run("status", json!({}))["certificate"].is_null());
        let page = run("tls_list", json!({"tlsAdmin":{}}));
        assert_eq!(page["entries"], json!([saved]));
        tls = json!("");
        Some(saved)
    } else { None };
    let submission = match mode { ListenerTls::Plain => "95", ListenerTls::Files => "96", ListenerTls::Saved => "99" }.repeat(32);
    let mut options = json!({
        "submission":submission, "configId":config["id"], "configDigest":config["digest"],
        "configRevision":config["revision"], "publication":publication["reference"],
        "publicationRevision":publication["revision"], "packageId":id, "packageDigest":digest, "registryRevision":registry,
        "tlsIdentity":tls, "options":{"lifetimeMs":60000,"maxJobs":64,"maxBytes":4194304,"maxCalls":4,
        "maxJobBytes":1048576,"maxTotalBytes":4194304,"maxRequestBytes":65536,"maxResponseBytes":65536,
        "maxHeaderBytes":16384,"maxConcurrent":1,"timeoutMs":10000}
    });
    if let Some(saved) = &protected { options["protectedTls"] = saved_choice(saved); }
    let started = run("start", options.clone());
    assert_eq!(started["run"]["submission"], submission);
    let duplicate = call(json!({"action":"plugin_service_run_start","plugin":{"serviceRun":options}}));
    assert_eq!(duplicate["ok"], false);
    let status = wait("running", &submission);
    if let Some(saved) = &protected { assert_eq!(&status["protectedTls"], saved); }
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
    if let Some(saved) = &protected {
        let disabled = run("tls_disable", json!({"tlsAdmin":{
            "reference":saved["reference"], "expectedRevision":"1", "certificateSha256":saved["certificateSha256"]
        }}));
        assert_eq!(disabled["revision"], "2");
        assert_eq!(disabled["disabled"], true);
    } else if https {
        admin("disable_authority", json!({"expectedRevision":auth["authority"]["revision"],
            "reference":auth["authority"]["reference"]}));
    } else {
        run("stop", json!({"submission":submission}));
    }
    wait("exited", &submission);
    assert!(std::net::TcpStream::connect(address).is_err());
    run("ack", json!({"submission":submission}));
    if let Some(saved) = &protected {
        let next = "9a".repeat(32);
        options["submission"] = json!(next);
        let stale = call(json!({"action":"plugin_service_run_start","plugin":{"serviceRun":options}}));
        assert_eq!(stale["ok"], false);
        assert_eq!(stale["error"], "PluginServiceSavedTlsChanged");
        let replacement = run("tls_save", json!({"tlsIdentity":use_tls_files(fixture_root),"tlsAdmin":{
            "reference":saved["reference"], "expectedRevision":"2", "certificateSha256":saved["certificateSha256"]
        }}));
        assert_eq!(replacement["revision"], "3");
        assert_eq!(replacement["disabled"], false);
        options["protectedTls"] = saved_choice(&replacement);
        run("start", options);
        let listening = wait("running", &next);
        assert_eq!(listening["protectedTls"], replacement);
        let address = listening["address"].as_str().unwrap();
        runtime.block_on(async {
            let replay = client.post(format!("https://{address}/result")).header("Idempotency-Key","sample")
                .bearer_auth(token.as_str()).body("payload").send().await.unwrap();
            assert_eq!(replay.status(), StatusCode::OK);
            assert_eq!(replay.text().await.unwrap(), "payload");
        });
        run("stop", json!({"submission":next}));
        wait("exited", &next);
        run("ack", json!({"submission":next}));
        return;
    }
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
    let _serial = SERVICE_TEST_OWNER.lock().unwrap_or_else(|error| error.into_inner());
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
    for mode in [ListenerTls::Plain, ListenerTls::Files, ListenerTls::Saved] {
        network_case(mode, &database, &client, &package, &approved["revision"], &fixture_root);
    }
}

#[test]
#[ignore = "requires the separately built Windows service resources package and its caller frames"]
fn stock_outbound_guest_routes_exact_selection_and_interrupts_held_requests() {
    use morrow_core::{io, io_intent::Phase};
    use tokio::{io::{AsyncReadExt, AsyncWriteExt}, net::TcpListener, time::timeout};

    let _serial = SERVICE_TEST_OWNER.lock().unwrap_or_else(|error| error.into_inner());
    let root = PathBuf::from(std::env::var_os("MORROW_HMOS_SERVICE_OUTBOUND_TEST_ROOT").expect("test fixture directory"));
    let bytes = std::fs::read(root.join("MorrowDev98ServiceOutbound.mplugin")).unwrap();
    let package = Package::decode(&bytes).unwrap();
    let once = std::fs::read(root.join("MorrowDev98ServiceInput.bin")).unwrap();
    let held = std::fs::read(root.join("MorrowDev98ServiceInput.bin.wait")).unwrap();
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
    let registry = checked(json!({"action":"plugin_io_approve","plugin":{
        "id":id,"digest":digest,"revision":enabled["revision"],"approvedIo":["http-listen","http-publish","http-request"]
    }}))["revision"].clone();
    let auth = admin("issue_authentication", json!({"expectedRevision":"0", "principalId":"fixture", "lifetimeDays":1}));
    let token = Zeroizing::new(auth["token"].as_str().unwrap().to_owned());
    let config = admin("save_configuration", json!({
        "expectedRevision":"0", "registryRevision":registry, "packageId":id, "packageDigest":digest,
        "service":"fixture.outbound", "handler":"application.serve", "retentionMs":"600000",
        "principals":[{"id":"fixture","authenticationReference":auth["authority"]["reference"],"scopes":[]}]
    }))["configuration"].clone();
    let publication = admin("save_publication", json!({
        "configId":config["id"], "configDigest":config["digest"], "configRevision":config["revision"],
        "reference":config["approvalReferences"][0], "expectedRevision":"0", "registryRevision":registry,
        "packageId":id, "lifetimeDays":1, "listenAddress":LOOPBACK, "tlsRequired":false,
        "method":"POST", "path":"/invoke", "queryPath":"/result"
    }))["authority"].clone();

    let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
    runtime.block_on(async {
        let upstream = TcpListener::bind(LOOPBACK).await.unwrap();
        let origin = format!("http://{}", upstream.local_addr().unwrap());
        let endpoint = checked(json!({"action":"plugin_endpoint_save","plugin":{
            "revision":registry,"endpoint":{"expectedRevision":"0","lifetimeDays":1,"policy":{
                "packageId":id,"packageDigest":digest,"origin":origin,"profile":2,"methods":["GET"],
                "rootCertificate":"","credentialReference":"","maxRequestBytes":65536,"maxResponseBytes":65536,
                "maxHeaderBytes":16384,"maxConcurrent":1,"timeoutMs":10000,"maxFrameBytes":131072
            }}
        }}))["record"].clone();
        let reference = endpoint["reference"].as_str().unwrap();
        let mut options = json!({
            "submission":"98".repeat(32), "configId":config["id"], "configDigest":config["digest"],
            "configRevision":config["revision"], "publication":publication["reference"],
            "publicationRevision":publication["revision"], "packageId":id, "packageDigest":digest,
            "registryRevision":registry,"outbound":[{"reference":reference,"revision":"9"}],
            "options":{"lifetimeMs":60000,"maxJobs":64,"maxBytes":4194304,"maxCalls":4,
                "maxJobBytes":1048576,"maxTotalBytes":4194304,"maxRequestBytes":65536,"maxResponseBytes":65536,
                "maxHeaderBytes":16384,"maxConcurrent":1,"timeoutMs":10000}
        });
        let stale = call(json!({"action":"plugin_service_run_start","plugin":{"serviceRun":options}}));
        assert_eq!(stale["ok"], false);
        options["outbound"][0]["revision"] = endpoint["revision"].clone();
        let client = Client::builder().no_proxy().timeout(Duration::from_secs(12)).build().unwrap();

        for (index, stop) in [true, false].into_iter().enumerate() {
            let submission = if stop { "98".repeat(32) } else { "99".repeat(32) };
            options["submission"] = json!(submission);
            run("start", options.clone());
            let listening = wait("running", &submission);
            assert_eq!(listening["outbound"][0]["reference"], reference);
            let address = listening["address"].as_str().unwrap();
            let post = |path: &str, key: &str, body: Vec<u8>| client.post(format!("http://{address}/{path}"))
                .header("Idempotency-Key", key).header("Morrow-Service-Resources-V1", "ignored-untrusted-input")
                .header("Morrow-Outbound-Scope", "ignored-untrusted-scope").bearer_auth(token.as_str()).body(body);

            if index == 0 {
                let response = tokio::spawn(post("invoke", "selected-resource", once.clone()).send());
                let (mut downstream, _) = timeout(Duration::from_secs(4), upstream.accept()).await.unwrap().unwrap();
                assert_get_value(&mut downstream).await;
                downstream.write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 11\r\nConnection: close\r\n\r\nupstream-ok").await.unwrap();
                let response = response.await.unwrap().unwrap();
                assert_eq!(response.status(), StatusCode::ACCEPTED);
                let body = response.bytes().await.unwrap();
                let original = io::Request::decode(&once).unwrap();
                let io::Action::SubmitHttp(mut selected) = original.action().clone() else { panic!("HTTP fixture required"); };
                selected.endpoint = reference.as_bytes().to_vec();
                selected.credential.clear();
                let bound = io::Request::encode_http_submit(original.call_id(), &selected).unwrap();
                let actual = io::Response::decode_http(&bound, &body).unwrap();
                assert_eq!(actual.http_status, 200);
                assert_eq!(actual.body, b"upstream-ok");
                for path in ["invoke", "result"] {
                    let replay = post(path, "selected-resource", once.clone()).send().await.unwrap();
                    assert_eq!(replay.status(), StatusCode::ACCEPTED);
                    assert_eq!(replay.bytes().await.unwrap(), body);
                }
                let duplicate = post("invoke", "new-inbound-same-outbound-operation", once.clone()).send().await.unwrap();
                assert!(!duplicate.status().is_success());
                assert!(timeout(Duration::from_millis(120), upstream.accept()).await.is_err());
            }

            let source = io::Request::decode(&held).unwrap();
            let io::Action::SubmitHttp(mut pending) = source.action().clone() else { panic!("HTTP fixture required"); };
            let operation = format!("outbound-held-{index}");
            pending.operation_id = operation.as_bytes().to_vec();
            let frame = io::Request::encode_http_submit(source.call_id(), &pending).unwrap().bytes().to_vec();
            let waiting = tokio::spawn(post("invoke", &operation, frame).send());
            let (mut downstream, _) = timeout(Duration::from_secs(4), upstream.accept()).await.unwrap().unwrap();
            assert_get_value(&mut downstream).await;
            let request = if stop {
                json!({"action":"plugin_service_run_stop","plugin":{"serviceRun":{"submission":submission}}})
            } else {
                json!({"action":"plugin_endpoint_disable","plugin":{"endpoint":{"reference":reference,"expectedRevision":endpoint["revision"]}}})
            };
            timeout(Duration::from_secs(3), tokio::task::spawn_blocking(move || checked(request))).await.unwrap().unwrap();
            let received = timeout(Duration::from_secs(3), waiting).await.unwrap().unwrap();
            assert!(!received.is_ok_and(|response| response.status().is_success()));
            wait("exited", &submission);
            assert!(std::net::TcpStream::connect(address).is_err());
            run("ack", json!({"submission":submission}));
            let slot = SESSION.lock().unwrap();
            let record = slot.as_ref().unwrap().host.store_local().lookup_io_intent(id, &operation).unwrap().unwrap();
            assert_eq!(record.phase(), Phase::OutcomeUnknown);
        }
    });

    async fn assert_get_value(stream: &mut tokio::net::TcpStream) {
        let mut received = Vec::new();
        let mut chunk = [0; 1024];
        while !received.windows(4).any(|bytes| bytes == b"\r\n\r\n") {
            let count = tokio::time::timeout(Duration::from_secs(3), stream.read(&mut chunk)).await.unwrap().unwrap();
            assert!(count > 0 && received.len() + count <= 4096);
            received.extend_from_slice(&chunk[..count]);
        }
        assert!(received.starts_with(b"GET /value HTTP/1.1\r\n"));
    }
}
