//! Local HTTP header credentials, protected with the application HUKS key.
use morrow_core::{
    Error, io,
    outbound_authority::{HMOS_HUKS_PROVIDER, Record, VERSION, proto::{self, record::Kind}},
    plugin_package::registry::Selection,
    store::Store,
};
use reqwest::header::{HeaderName, HeaderValue};
use serde::Deserialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

use crate::{Result, draft_bridge::number, err, hex, plugin_endpoints::{DAY_MS, fixed_digest, fresh_reference, now_ms}};

const PAGE_SIZE: u32 = 16;
const NONCE_SIZE: usize = 12;
const TAG_SIZE: usize = 16;
const MAX_PLAINTEXT: usize = 1 + io::MAX_HEADER_NAME_BYTES + io::MAX_HEADER_VALUE_BYTES;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    after: String,
    snapshot: String,
    reference: String,
    expected_revision: String,
    header_name: String,
    header_value: Zeroizing<String>,
    lifetime_days: u32,
}

pub(crate) fn active_for_endpoint(
    store: &Store, selection: &Selection, origin: &str, reference: &[u8; 32], now: u64,
) -> Result<(Record, u64)> {
    let record = store.load_outbound_authority(reference).map_err(err)?
        .ok_or("PluginCredentialChanged")?;
    record.check_time(now).map_err(|_| "PluginCredentialInactive")?;
    let expires = if protected(&record).is_some() { record.value().expires_ms }
        else { crate::plugin_oauth::check_credential(store, selection, &record, origin, now)? };
    Ok((record, expires))
}

fn protected(record: &Record) -> Option<&[u8]> {
    let Some(Kind::Credential(value)) = &record.value().kind else { return None; };
    (value.provider == HMOS_HUKS_PROVIDER).then_some(value.ciphertext.as_slice())
}

fn load(store: &Store, reference: &[u8; 32]) -> Result<Record> {
    store.load_outbound_authority(reference).map_err(err)?
        .filter(|record| protected(record).is_some()).ok_or_else(|| "PluginCredentialChanged".into())
}

fn metadata(record: &Record, now: u64) -> Value {
    let value = record.value();
    json!({
        "reference": hex(&record.reference()),
        "revision": value.revision.to_string(),
        "createdMs": value.created_ms.to_string(),
        "expiresMs": value.expires_ms.to_string(),
        "disabled": value.disabled,
        "expired": !value.disabled && record.check_time(now).is_err(),
    })
}

fn read_page(store: &mut Store, request: &Request) -> Result<Value> {
    let after = (!request.after.is_empty()).then(|| fixed_digest(&request.after)).transpose()?;
    let snapshot = (!request.snapshot.is_empty()).then(|| fixed_digest(&request.snapshot)).transpose()?;
    if after.is_some() != snapshot.is_some() { return Err("PluginCredentialSnapshotChanged".into()); }
    let page = store.list_outbound_authorities_local(after, snapshot, PAGE_SIZE).map_err(|error| match error {
        Error::RevisionConflict => "PluginCredentialSnapshotChanged".into(),
        error => err(error),
    })?;
    let now = now_ms()?;
    let entries: Vec<Value> = page.records.iter().filter(|record| protected(record).is_some())
        .map(|record| metadata(record, now)).collect();
    Ok(json!({
        "available": cfg!(target_env = "ohos"),
        "snapshot": hex(&page.snapshot),
        "after": page.next.map(|key| hex(&key)),
        "entries": entries,
    }))
}

pub(crate) fn execute(store: &mut Store, action: &str, request: Request, effect: &mut &'static str) -> Result<Value> {
    if action == "plugin_credential_list" { return read_page(store, &request); }
    let expected = number(&request.expected_revision)?;
    let now = now_ms()?;
    let previous = if request.reference.is_empty() {
        if expected != 0 || action != "plugin_credential_save" { return Err("PluginCredentialChanged".into()); }
        None
    } else {
        let record = load(store, &fixed_digest(&request.reference)?)?;
        if record.value().revision != expected { return Err("PluginCredentialChanged".into()); }
        Some(record)
    };
    let revision = expected.checked_add(1).filter(|value| *value <= i64::MAX as u64)
        .ok_or("PluginCredentialRevisionExhausted")?;
    let candidate = match action {
        "plugin_credential_save" => {
            if !(1..=30).contains(&request.lifetime_days) { return Err("PluginCredentialLifetimeInvalid".into()); }
            let plaintext = encode_header(&request.header_name, &request.header_value)?;
            drop(request.header_value);
            let reference = match previous {
                Some(record) => record.reference(),
                None => fresh_reference(store)?,
            };
            let mut value = proto::Record {
                schema_version: VERSION, reference: reference.to_vec(), revision, created_ms: now,
                expires_ms: now.checked_add(u64::from(request.lifetime_days) * DAY_MS)
                    .ok_or("PluginCredentialLifetimeInvalid")?,
                disabled: false, kind: None,
            };
            let aad = associated_data(&store.tls_store_identity().map_err(err)?, &value);
            value.kind = Some(Kind::Credential(proto::Credential {
                provider: HMOS_HUKS_PROVIDER.into(), ciphertext: seal(&plaintext, &aad)?,
            }));
            value
        }
        "plugin_credential_disable" => {
            let mut value = previous.ok_or("PluginCredentialChanged")?.value().clone();
            if value.disabled { return Err("PluginCredentialChanged".into()); }
            value.disabled = true;
            value.revision = revision;
            value
        }
        _ => return Err("UnknownPluginAction".into()),
    };
    let record = Record::encode(candidate).map_err(err)?;
    match store.save_outbound_authority_local(&record, expected) {
        Ok(()) => *effect = "committed",
        Err(Error::CommitUnknown) => {
            *effect = "unknown";
            return Err("PluginCredentialWriteUnknown".into());
        }
        Err(Error::RevisionConflict) => return Err("PluginCredentialChanged".into()),
        Err(error) => return Err(err(error)),
    }
    let saved = load(store, &record.reference()).map_err(|_| "PluginCredentialWriteUnknown")?;
    if saved.canonical_digest() != record.canonical_digest() { return Err("PluginCredentialWriteUnknown".into()); }
    Ok(json!({"record": metadata(&saved, now)}))
}

fn validate_header(name: &[u8], value: &[u8]) -> Result<HeaderName> {
    if name.is_empty() || name.len() > io::MAX_HEADER_NAME_BYTES
        || value.is_empty() || value.len() > io::MAX_HEADER_VALUE_BYTES
        || !value.iter().all(|byte| (0x20..=0x7e).contains(byte))
    {
        return Err("PluginCredentialHeaderInvalid".into());
    }
    let name = HeaderName::from_bytes(name).map_err(|_| "PluginCredentialHeaderInvalid")?;
    if matches!(name.as_str(),
        "host" | "content-length" | "transfer-encoding" | "connection" | "keep-alive"
            | "upgrade" | "te" | "trailer" | "expect"
    ) || name.as_str().starts_with("proxy-") {
        return Err("PluginCredentialHeaderInvalid".into());
    }
    Ok(name)
}

fn encode_header(name: &str, value: &str) -> Result<Zeroizing<Vec<u8>>> {
    let name = validate_header(name.as_bytes(), value.as_bytes())?;
    let name = name.as_str().as_bytes();
    let mut raw = Zeroizing::new(Vec::with_capacity(1 + name.len() + value.len()));
    raw.push(name.len() as u8);
    raw.extend(name);
    raw.extend(value.as_bytes());
    Ok(raw)
}

fn associated_data(library: &[u8; 32], record: &proto::Record) -> [u8; 32] {
    let mut hash = Sha256::new();
    hash.update(b"Morrow/HMOS/HTTP/credential/AES-GCM/v1\0");
    hash.update(library);
    hash.update(&record.reference);
    hash.update(record.revision.to_le_bytes());
    hash.update(record.created_ms.to_le_bytes());
    hash.update(record.expires_ms.to_le_bytes());
    hash.finalize().into()
}

pub(crate) fn open_header(library: &[u8; 32], record: &Record) -> Result<(HeaderName, HeaderValue)> {
    let sealed = protected(record).filter(|_| !record.value().disabled).ok_or("PluginCredentialInactive")?;
    let plain = unseal(sealed, &associated_data(library, record.value()), MAX_PLAINTEXT)?;
    let (length, bytes) = plain.split_first().ok_or("PluginCredentialProtectionFailed")?;
    let (name, value) = bytes.split_at_checked(*length as usize).ok_or("PluginCredentialProtectionFailed")?;
    let name = validate_header(name, value)?;
    let mut value = HeaderValue::from_bytes(value).map_err(|_| "PluginCredentialHeaderInvalid")?;
    value.set_sensitive(true);
    Ok((name, value))
}

pub(crate) fn open_for_endpoint(
    library: &[u8; 32], record: &Record, package: &[u8; 32], origin: &str,
) -> Result<(HeaderName, HeaderValue)> {
    if crate::plugin_oauth_secret::protected(record).is_none() {
        return open_header(library, record);
    }
    let scope = crate::plugin_oauth_secret::resource_scope(library, package, origin);
    let bearer = crate::plugin_oauth_secret::bearer(library, scope, record).map_err(err)?;
    let mut value = HeaderValue::from_str(&bearer).map_err(|_| "PluginCredentialHeaderInvalid")?;
    value.set_sensitive(true);
    Ok((reqwest::header::AUTHORIZATION, value))
}

pub(crate) fn seal(plain: &[u8], aad: &[u8; 32]) -> Result<Vec<u8>> {
    let mut nonce = [0; NONCE_SIZE];
    getrandom::fill(&mut nonce).map_err(|_| "PluginCredentialProtectionFailed")?;
    let mut sealed = vec![0; NONCE_SIZE + plain.len() + TAG_SIZE];
    sealed[..NONCE_SIZE].copy_from_slice(&nonce);
    crypt(true, &nonce, aad, plain, &mut sealed[NONCE_SIZE..])?;
    Ok(sealed)
}

pub(crate) fn unseal(sealed: &[u8], aad: &[u8; 32], limit: usize) -> Result<Zeroizing<Vec<u8>>> {
    let (nonce, sealed) = sealed.split_at_checked(NONCE_SIZE).ok_or("PluginCredentialProtectionFailed")?;
    let size = sealed.len().checked_sub(TAG_SIZE).filter(|size| (1..=limit).contains(size))
        .ok_or("PluginCredentialProtectionFailed")?;
    let mut plain = Zeroizing::new(vec![0; size]);
    let nonce: &[u8; NONCE_SIZE] = nonce.try_into().map_err(|_| "PluginCredentialProtectionFailed")?;
    crypt(false, nonce, aad, sealed, &mut plain)?;
    Ok(plain)
}

#[cfg(target_env = "ohos")]
unsafe extern "C" {
    fn morrow_huks_http_credential(
        encrypt: i32, nonce: *const u8, aad: *const u8,
        input: *const u8, input_size: u32, output: *mut u8, output_size: u32,
    ) -> i32;
}

#[cfg(target_env = "ohos")]
fn crypt(encrypt: bool, nonce: &[u8; NONCE_SIZE], aad: &[u8; 32], input: &[u8], output: &mut [u8]) -> Result<()> {
    // Fixed-size nonce/AAD and separate bounded input/output buffers stay valid for the call.
    let written = unsafe {
        morrow_huks_http_credential(i32::from(encrypt), nonce.as_ptr(), aad.as_ptr(),
            input.as_ptr(), input.len() as u32, output.as_mut_ptr(), output.len() as u32)
    };
    if written == 1 { Ok(()) } else { Err("PluginCredentialProtectionFailed".into()) }
}

#[cfg(not(target_env = "ohos"))]
fn crypt(_: bool, _: &[u8; NONCE_SIZE], _: &[u8; 32], _: &[u8], _: &mut [u8]) -> Result<()> {
    Err("PluginCredentialUnavailable".into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn protected_header_validates_names_and_never_accepts_framing_or_controls() {
        assert_eq!(encode_header("Authorization", "Bearer sample").unwrap().as_slice(),
            b"\x0dauthorizationBearer sample");
        for name in ["proxy-authorization", "connection", "content-length", "bad name", "host"] {
            assert!(encode_header(name, "sample").is_err());
        }
        for value in ["", "value\nmore", "value\rmore", "value\tmore", "中文"] {
            assert!(encode_header("x-api-key", value).is_err());
        }
        assert!(encode_header("x-api-key", &"a".repeat(io::MAX_HEADER_VALUE_BYTES)).is_ok());
        assert!(encode_header("x-api-key", &"a".repeat(io::MAX_HEADER_VALUE_BYTES + 1)).is_err());
    }

    #[test]
    fn associated_data_binds_library_and_each_approval_field() {
        let mut record = proto::Record {
            reference: vec![1; 32], revision: 1, created_ms: 10, expires_ms: 20, ..Default::default()
        };
        let library = [2; 32];
        let original = associated_data(&library, &record);
        assert_ne!(original, associated_data(&[3; 32], &record));
        record.revision += 1;
        assert_ne!(original, associated_data(&library, &record));
        record.revision -= 1;
        record.reference[0] += 1;
        assert_ne!(original, associated_data(&library, &record));
        record.reference[0] -= 1;
        record.expires_ms += 1;
        assert_ne!(original, associated_data(&library, &record));
        record.expires_ms -= 1;
        record.created_ms += 1;
        assert_ne!(original, associated_data(&library, &record));
    }
}
