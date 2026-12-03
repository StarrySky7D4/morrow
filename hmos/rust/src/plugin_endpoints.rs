//! Host-owned approval records. Transport must resolve these records during live admission.
use std::{
    net::{IpAddr, Ipv4Addr, Ipv6Addr},
    time::{SystemTime, UNIX_EPOCH},
};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use morrow_core::{
    Error,
    dispatch::HostRuntime,
    outbound_authority::{
        MAX_CERTIFICATE_BYTES, Record,
        proto::{self, record::Kind},
    },
    plugin_package::{catalog::Catalog, io::IoCapability, registry::Registry},
    store::Store,
};
use rustls_pki_types::CertificateDer;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use url::{Host, Url};

use crate::{Result, draft_bridge::number, err, hex, unhex};

const PAGE_SIZE: u32 = 2;
pub(crate) const DAY_MS: u64 = 86_400_000;
const METHODS: &[&str] = &["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"];

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    reference: String,
    expected_revision: String,
    after: String,
    snapshot: String,
    lifetime_days: u32,
    policy: Option<Policy>,
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Policy {
    package_id: String,
    package_digest: String,
    origin: String,
    profile: i32,
    methods: Vec<String>,
    root_certificate: String,
    #[serde(default)]
    credential_reference: String,
    max_request_bytes: u64,
    max_response_bytes: u64,
    max_header_bytes: u64,
    max_concurrent: u32,
    timeout_ms: u64,
    max_frame_bytes: u64,
}

impl From<&proto::Endpoint> for Policy {
    fn from(value: &proto::Endpoint) -> Self {
        Self {
            package_id: value.package_id.clone(),
            package_digest: hex(&value.package_sha256),
            origin: value.origin.clone(),
            profile: value.profile,
            methods: value.methods.clone(),
            root_certificate: STANDARD.encode(&value.root_certificate),
            credential_reference: hex(&value.credential_reference),
            max_request_bytes: value.max_request_bytes,
            max_response_bytes: value.max_response_bytes,
            max_header_bytes: value.max_header_bytes,
            max_concurrent: value.max_concurrent,
            timeout_ms: value.timeout_ms,
            max_frame_bytes: value.max_frame_bytes,
        }
    }
}

pub(crate) fn fixed_digest(value: &str) -> Result<[u8; 32]> {
    if value.len() != 64 || value.bytes().any(|byte| !byte.is_ascii_hexdigit() || byte.is_ascii_uppercase()) {
        return Err("PluginEndpointIdentityInvalid".into());
    }
    let digest: [u8; 32] = unhex(value)?.try_into().map_err(|_| "PluginEndpointIdentityInvalid")?;
    if digest == [0; 32] { return Err("PluginEndpointIdentityInvalid".into()); }
    Ok(digest)
}

pub(crate) fn now_ms() -> Result<u64> {
    let duration = SystemTime::now().duration_since(UNIX_EPOCH).map_err(err)?;
    u64::try_from(duration.as_millis()).map_err(err)
}

// Same special-use exclusions as the desktop HTTP client.
fn public_v4(ip: Ipv4Addr) -> bool {
    let [a, b, c, _] = ip.octets();
    !(a == 0 || a == 10 || a == 127 || a >= 224
        || (a == 100 && (64..=127).contains(&b))
        || (a == 169 && b == 254)
        || (a == 172 && (16..=31).contains(&b))
        || (a == 192 && (b == 168 || (b == 0 && matches!(c, 0 | 2)) || (b == 88 && c == 99)))
        || (a == 198 && ((18..=19).contains(&b) || (b == 51 && c == 100)))
        || (a == 203 && b == 0 && c == 113))
}

fn public_v6(ip: Ipv6Addr) -> bool {
    let s = ip.segments();
    (s[0] & 0xe000) == 0x2000
        && !(s[0] == 0x2001 && (s[1] < 0x0200 || s[1] == 0x0db8))
        && s[0] != 0x2002 && !(s[0] == 0x3fff && s[1] < 0x1000)
}

pub(crate) fn public_ip(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(ip) => public_v4(ip),
        IpAddr::V6(ip) => public_v6(ip),
    }
}

pub(crate) fn canonical_origin(input: &str, profile: i32) -> Result<String> {
    let input = input.trim();
    let invalid = "PluginEndpointOriginInvalid";
    if input.len() > 2048 || input.chars().any(|character| character.is_control() || character.is_whitespace()) {
        return Err(invalid.into());
    }
    let (_, authority) = input.split_once("://").ok_or(invalid)?;
    let authority = authority.strip_suffix('/').unwrap_or(authority);
    if authority.is_empty() || authority.contains(['/', '?', '#', '@', '\\']) {
        return Err(invalid.into());
    }
    let url = Url::parse(input).map_err(|_| invalid)?;
    if url.port_or_known_default().is_none_or(|port| port == 0)
        || url.path() != "/" || url.query().is_some() || url.fragment().is_some()
    {
        return Err(invalid.into());
    }
    let (loopback, public) = match url.host().ok_or(invalid)? {
        Host::Domain(name) => (name == "localhost", name != "localhost"),
        Host::Ipv4(ip) => (ip.is_loopback(), public_v4(ip)),
        Host::Ipv6(ip) => (ip.is_loopback(), public_v6(ip)),
    };
    match (profile, url.scheme()) {
        (1, "https") if public => {}
        (2, "http") if loopback => {}
        (3, "https") if loopback => {}
        _ => return Err(invalid.into()),
    }
    Ok(url.origin().ascii_serialization())
}

fn policy(
    store: &Store, catalog: &Catalog, registry: &Registry, mut value: Policy, now: u64, expires: u64,
) -> Result<proto::Endpoint> {
    let digest = fixed_digest(&value.package_digest)?;
    let selection = registry.selection(&value.package_id).filter(|selection| selection.digest == digest)
        .ok_or("PluginSelectionChanged")?;
    let package = catalog.load(digest).map_err(err)?;
    if package.manifest().package_id != value.package_id
        || !package.io_capabilities().contains(&IoCapability::HttpRequest)
        || !selection.approved_io.contains(&IoCapability::HttpRequest)
    {
        return Err("PluginEndpointHttpApprovalRequired".into());
    }
    value.methods.sort();
    if value.methods.is_empty() || value.methods.iter().any(|method| !METHODS.contains(&method.as_str()))
        || value.methods.windows(2).any(|pair| pair[0] == pair[1])
    {
        return Err("PluginEndpointMethodsInvalid".into());
    }
    let origin = canonical_origin(&value.origin, value.profile)?;
    let mut credential_reference = Vec::new();
    if !value.credential_reference.is_empty() {
        if !package.io_capabilities().contains(&IoCapability::CredentialUse)
            || !selection.approved_io.contains(&IoCapability::CredentialUse)
        {
            return Err("PluginEndpointCredentialApprovalRequired".into());
        }
        let reference = fixed_digest(&value.credential_reference)?;
        let (credential, _) = crate::plugin_credentials::active_for_endpoint(store, selection, &origin, &reference, now)?;
        if expires > credential.value().expires_ms { return Err("PluginEndpointCredentialExpiry".into()); }
        credential_reference.extend(reference);
    }
    if value.root_certificate.len() > MAX_CERTIFICATE_BYTES.div_ceil(3) * 4 {
        return Err("PluginEndpointCertificateInvalid".into());
    }
    let root_certificate = STANDARD.decode(value.root_certificate).map_err(|_| "PluginEndpointCertificateInvalid")?;
    if !root_certificate.is_empty() {
        if value.profile == 2 || root_certificate.len() > MAX_CERTIFICATE_BYTES {
            return Err("PluginEndpointCertificateInvalid".into());
        }
        // The desktop rustls RootCertStore uses the same trust-anchor parser.
        webpki::anchor_from_trusted_cert(&CertificateDer::from(root_certificate.as_slice()))
            .map_err(|_| "PluginEndpointCertificateInvalid")?;
    }
    Ok(proto::Endpoint {
        package_id: value.package_id, package_sha256: digest.to_vec(), origin, profile: value.profile,
        methods: value.methods, credential_reference, root_certificate,
        max_request_bytes: value.max_request_bytes, max_response_bytes: value.max_response_bytes,
        max_header_bytes: value.max_header_bytes, max_concurrent: value.max_concurrent,
        timeout_ms: value.timeout_ms, max_frame_bytes: value.max_frame_bytes,
    })
}

fn record_json(store: &Store, registry: &Registry, record: &Record, now: u64) -> Result<Value> {
    let value = record.value();
    let Some(Kind::Endpoint(endpoint)) = value.kind.as_ref() else { return Err("PluginEndpointTypeInvalid".into()); };
    let credential_expires_ms = endpoint.credential_reference.as_slice().try_into().ok().and_then(|reference| {
        let selection = registry.selection(&endpoint.package_id).filter(|selection|
            selection.digest.as_slice() == endpoint.package_sha256 &&
            selection.approved_io.contains(&IoCapability::CredentialUse))?;
        let (_, until) = crate::plugin_credentials::active_for_endpoint(store, selection, &endpoint.origin, reference, now).ok()?;
        Some(until.to_string())
    });
    Ok(json!({
        "reference": hex(&record.reference()),
        "revision": value.revision.to_string(),
        "createdMs": value.created_ms.to_string(),
        "expiresMs": value.expires_ms.to_string(),
        "disabled": value.disabled,
        "expired": record.check_time(now).is_err() && !value.disabled,
        "usesCredential": !endpoint.credential_reference.is_empty(),
        "credentialExpiresMs": credential_expires_ms,
        "policy": Policy::from(endpoint),
    }))
}

fn list(store: &mut Store, registry: &Registry, request: &Request, revision: &str) -> Result<Value> {
    let after = (!request.after.is_empty()).then(|| fixed_digest(&request.after)).transpose()?;
    let snapshot = (!request.snapshot.is_empty()).then(|| fixed_digest(&request.snapshot)).transpose()?;
    if after.is_some() != snapshot.is_some() { return Err("PluginEndpointSnapshotChanged".into()); }
    let page = store.list_outbound_authorities_local(after, snapshot, PAGE_SIZE).map_err(|error| match error {
        Error::RevisionConflict => "PluginEndpointSnapshotChanged".into(),
        error => err(error),
    })?;
    let now = now_ms()?;
    let entries = page.records.iter().filter(|record| matches!(record.value().kind, Some(Kind::Endpoint(_))))
        .map(|record| record_json(store, registry, record, now)).collect::<Result<Vec<_>>>()?;
    Ok(json!({"revision": revision, "snapshot": hex(&page.snapshot), "after": page.next.map(|key| hex(&key)), "entries": entries}))
}

pub(crate) fn fresh_reference(store: &Store) -> Result<[u8; 32]> {
    for _ in 0..4 {
        let mut key = [0; 32];
        getrandom::fill(&mut key).map_err(|_| "PluginEndpointIdentityUnavailable")?;
        if key != [0; 32] && store.load_outbound_authority(&key).map_err(err)?.is_none() {
            return Ok(key);
        }
    }
    Err("PluginEndpointIdentityUnavailable".into())
}

pub(crate) fn load(store: &Store, key: &[u8; 32], expected: u64) -> Result<Record> {
    let record = store.load_outbound_authority(key).map_err(err)?.ok_or("PluginEndpointChanged")?;
    if record.value().revision != expected || !matches!(record.value().kind, Some(Kind::Endpoint(_))) {
        return Err("PluginEndpointChanged".into());
    }
    Ok(record)
}

fn write(store: &mut Store, record: &Record, expected: u64, effect: &mut &'static str) -> Result<Record> {
    match store.save_outbound_authority_local(record, expected) {
        Ok(()) => *effect = "committed",
        Err(Error::CommitUnknown) => {
            *effect = "unknown";
            return Err("PluginEndpointWriteUnknown".into());
        }
        Err(Error::RevisionConflict) => return Err("PluginEndpointChanged".into()),
        Err(error) => return Err(err(error)),
    }
    let saved = load(store, &record.reference(), record.value().revision)?;
    if saved.canonical_digest() != record.canonical_digest() { return Err("PluginEndpointWriteUnknown".into()); }
    Ok(saved)
}

pub(crate) fn execute(
    host: &mut HostRuntime, catalog: &Catalog, registry: &Registry, action: &str, expected_registry: &str,
    request: Request, effect: &mut &'static str,
) -> Result<Value> {
    let revision = registry.revision().to_string();
    let store = host.store_local_mut();
    if action == "plugin_endpoint_list" { return list(store, registry, &request, &revision); }
    let expected = number(&request.expected_revision)?;
    let now = now_ms()?;
    let saved = match action {
        "plugin_endpoint_save" => {
            if revision != expected_registry { return Err("PluginLibraryRevisionChanged".into()); }
            if !(1..=30).contains(&request.lifetime_days) { return Err("PluginEndpointLifetimeInvalid".into()); }
            let expires_ms = now.checked_add(u64::from(request.lifetime_days) * DAY_MS)
                .ok_or("PluginEndpointLifetimeInvalid")?;
            let endpoint = policy(store, catalog, registry, request.policy.ok_or("PluginEndpointPolicyRequired")?, now, expires_ms)?;
            let key = if request.reference.is_empty() {
                if expected != 0 { return Err("PluginEndpointChanged".into()); }
                fresh_reference(store)?
            } else {
                let key = fixed_digest(&request.reference)?;
                let old = load(store, &key, expected)?;
                let Some(Kind::Endpoint(previous)) = old.value().kind.as_ref() else { return Err("PluginEndpointChanged".into()); };
                if previous.package_id != endpoint.package_id { return Err("PluginEndpointChanged".into()); }
                key
            };
            let record = Record::encode(proto::Record {
                schema_version: 1, reference: key.to_vec(),
                revision: expected.checked_add(1).ok_or("PluginEndpointRevisionExhausted")?,
                created_ms: now, expires_ms,
                disabled: false, kind: Some(Kind::Endpoint(endpoint)),
            }).map_err(|error| match error {
                Error::Limit => "PluginEndpointLimitsInvalid".into(),
                error => err(error),
            })?;
            write(store, &record, expected, effect)?
        }
        "plugin_endpoint_disable" => {
            let key = fixed_digest(&request.reference)?;
            let mut value = load(store, &key, expected)?.value().clone();
            if value.disabled { return Err("PluginEndpointChanged".into()); }
            value.revision = expected.checked_add(1).ok_or("PluginEndpointRevisionExhausted")?;
            value.disabled = true;
            write(store, &Record::encode(value).map_err(err)?, expected, effect)?
        }
        _ => return Err("UnknownPluginAction".into()),
    };
    Ok(json!({"revision": revision, "record": record_json(store, registry, &saved, now)?}))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Engine;
    use morrow_core::plugin_package::{Package, io};

    fn plugin(engine: &mut Engine, action: &str, plugin: Value) -> Result<Value> {
        let request = serde_json::from_value(json!({"action": action, "plugin": plugin})).unwrap();
        engine.execute(request).map(|reply| reply.plugin.unwrap())
    }

    fn select(engine: &mut Engine, revision: &Value, package: &Package) -> Value {
        let request = json!({"action":"plugin_import","plugin":{"revision":revision,
            "id":package.manifest().package_id,"digest":hex(&package.digest())}});
        engine.import_from(serde_json::from_value(request).unwrap(), &mut package.archive())
            .unwrap().plugin.unwrap()
    }

    #[test]
    fn endpoint_approvals_follow_the_selected_package_and_persist_without_enabling_it() {
        let directory = tempfile::tempdir().unwrap();
        let path = directory.path().join("hmos-development.sqlite");
        let mut engine = Engine::open(&path).unwrap();
        let stock = Package::decode(include_bytes!("../tests/fixtures/card-tasks/rust-task.mplugin")).unwrap();
        let package_id = "fixture.http-approval";
        let mut manifest = Package::manifest_for_task(package_id, "1.0.0", stock.module(), vec![]);
        manifest.required_features.push(io::FEATURE.into());
        manifest.io_declaration = Some(io::declaration(vec![IoCapability::HttpRequest, IoCapability::CredentialUse],
            vec!["morrow.http.forward.v1".into()]));
        let package = Package::build(manifest.clone(), stock.module()).unwrap();
        let selected = select(&mut engine, &json!("0"), &package);
        let digest = hex(&package.digest());
        let list = plugin(&mut engine, "plugin_list", json!({})).unwrap();
        assert_eq!(list["entries"][0]["declaredIo"], json!(["http-request", "credential-use"]));
        assert_eq!(list["entries"][0]["approvedIo"], json!([]));
        assert_eq!(list["entries"][0]["runnable"], false);
        assert_eq!(plugin(&mut engine, "plugin_enable", json!({"id":package_id,"digest":digest,
            "revision":selected["revision"], "enabled":true})).unwrap_err(), "PluginHttpGuestInvalid");

        let mut policy = json!({"packageId":package_id, "packageDigest":digest, "origin":"https://Example.COM:443/",
            "methods":["POST","GET"], "profile":1, "rootCertificate":"", "maxRequestBytes":65536,
            "maxResponseBytes":65536, "maxHeaderBytes":16384, "maxConcurrent":1, "timeoutMs":10000, "maxFrameBytes":131072});
        let write = |registry: &Value, policy: &Value, reference: &str, expected: &str| json!({
            "revision":registry,"endpoint":{"lifetimeDays":7, "reference":reference, "expectedRevision":expected,
                "policy":policy}
        });
        let create = |registry: &Value, policy: &Value| write(registry, policy, "", "0");
        assert_eq!(plugin(&mut engine, "plugin_endpoint_save", create(&selected["revision"], &policy)).unwrap_err(),
            "PluginEndpointHttpApprovalRequired");
        let approval = |registry: &Value, digest: &str, permissions: Value| json!({
            "revision":registry,"id":package_id,"digest":digest,"approvedIo":permissions
        });
        assert_eq!(plugin(&mut engine, "plugin_io_approve", approval(&selected["revision"], &digest, json!(["file-delete"])))
            .unwrap_err(), "PluginIoApprovalInvalid");
        let approved = plugin(&mut engine, "plugin_io_approve",
            approval(&selected["revision"], &digest, json!(["http-request"]))).unwrap();
        let revision = &approved["revision"];
        assert_eq!(plugin(&mut engine, "plugin_endpoint_save", create(&selected["revision"], &policy)).unwrap_err(),
            "PluginLibraryRevisionChanged");

        for origin in ["https://127.0.0.1", "https://example.com/a/..", "https://example.com/?", "https://192.168.0.1"] {
            let mut invalid = policy.clone();
            invalid["origin"] = json!(origin);
            assert_eq!(plugin(&mut engine, "plugin_endpoint_save", create(revision, &invalid)).unwrap_err(), "PluginEndpointOriginInvalid");
        }
        let mut invalid = policy.clone();
        invalid["rootCertificate"] = json!("MAA=");
        assert_eq!(plugin(&mut engine, "plugin_endpoint_save", create(revision, &invalid)).unwrap_err(),
            "PluginEndpointCertificateInvalid");
        invalid = policy.clone();
        invalid["maxConcurrent"] = json!(129);
        assert_eq!(plugin(&mut engine, "plugin_endpoint_save", create(revision, &invalid)).unwrap_err(), "PluginEndpointLimitsInvalid");

        let saved = plugin(&mut engine, "plugin_endpoint_save", create(revision, &policy)).unwrap();
        assert_eq!(engine.effect, "committed");
        assert_eq!(saved["record"]["policy"]["origin"], "https://example.com");
        assert_eq!(saved["record"]["policy"]["methods"], json!(["GET", "POST"]));
        let reference = saved["record"]["reference"].as_str().unwrap();
        let another = |profile: i32, origin: &str| {
            let mut value = policy.clone();
            value["profile"] = json!(profile);
            value["origin"] = json!(origin);
            value
        };
        plugin(&mut engine, "plugin_endpoint_save", create(revision, &another(2, "http://127.0.0.1:8080"))).unwrap();
        plugin(&mut engine, "plugin_endpoint_save", create(revision, &another(3, "https://[::1]:8443"))).unwrap();
        let first_page = plugin(&mut engine, "plugin_endpoint_list", json!({"endpoint":{}})).unwrap();
        let next_page = json!({"endpoint": {"snapshot": first_page["snapshot"], "after":first_page["after"]}});
        assert_eq!(first_page["entries"].as_array().unwrap().len(), 2);
        let last = plugin(&mut engine, "plugin_endpoint_list", next_page.clone()).unwrap();
        assert_eq!(last["entries"].as_array().unwrap().len(), 1);
        assert!(last["after"].is_null());

        manifest.package_version = "2.0.0".into();
        let newer = Package::build(manifest, stock.module()).unwrap();
        let newer_digest = hex(&newer.digest());
        let newer_selection = select(&mut engine, revision, &newer);
        assert_eq!(plugin(&mut engine, "plugin_endpoint_save", write(&newer_selection["revision"], &policy, reference, "1"))
            .unwrap_err(), "PluginSelectionChanged");
        policy["packageDigest"] = json!(newer_digest);
        let approved = plugin(&mut engine, "plugin_io_approve",
            approval(&newer_selection["revision"], &newer_digest, json!(["http-request"]))).unwrap();
        let replaced = plugin(&mut engine, "plugin_endpoint_save", write(&approved["revision"], &policy, reference, "1")).unwrap();
        assert_eq!(replaced["record"]["revision"], "2");
        assert_eq!(replaced["record"]["reference"], reference);
        assert_eq!(replaced["record"]["policy"]["packageDigest"], newer_digest);
        assert_eq!(plugin(&mut engine, "plugin_endpoint_list", next_page).unwrap_err(), "PluginEndpointSnapshotChanged");

        let revoked = plugin(&mut engine, "plugin_io_approve", approval(&approved["revision"], &newer_digest, json!([]))).unwrap();
        assert_eq!(plugin(&mut engine, "plugin_endpoint_save", create(&revoked["revision"], &policy)).unwrap_err(),
            "PluginEndpointHttpApprovalRequired");
        let disable = |expected: &str| json!({"endpoint":{"reference":reference,"expectedRevision":expected}});
        assert_eq!(plugin(&mut engine, "plugin_endpoint_disable", disable("1")).unwrap_err(), "PluginEndpointChanged");
        let disabled = plugin(&mut engine, "plugin_endpoint_disable", disable("2")).unwrap();
        assert_eq!(disabled["record"]["revision"], "3");
        assert_eq!(disabled["record"]["disabled"], true);
        drop(engine);
        let mut engine = Engine::open(&path).unwrap();
        let first = plugin(&mut engine, "plugin_endpoint_list", json!({"endpoint": {}})).unwrap();
        let last = plugin(&mut engine, "plugin_endpoint_list", json!({"endpoint": {
            "snapshot": first["snapshot"], "after": first["after"],
        }})).unwrap();
        let persisted = first["entries"].as_array().unwrap().iter().chain(last["entries"].as_array().unwrap())
            .find(|entry| entry["reference"] == reference);
        assert_eq!(persisted, Some(&disabled["record"]));
        assert!(disabled["record"]["credentialExpiresMs"].is_null());
        let list = plugin(&mut engine, "plugin_list", json!({})).unwrap();
        assert_eq!(list["entries"][0]["approvedIo"], json!([]));
        assert_eq!(list["entries"][0]["enabled"], false);
    }
}
