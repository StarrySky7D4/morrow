//! Host-local TLS identity records. Only metadata leaves the original owner.
use morrow_core::{
    Error, store::Store,
    tls_identity::{HMOS_PROVIDER, MAX_PEM_BYTES, Record, proto},
};
use morrow_network_listener::server::TlsIdentity;
use ring::aead::{AES_256_GCM, Aad, LessSafeKey, Nonce, UnboundKey};
use serde::Deserialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

use crate::{Result, draft_bridge::number, err, hex, plugin_endpoints::{fixed_digest, now_ms}};
use super::tls_validity::TlsValidity;

const KEY_BYTES: usize = 32;
const NONCE_BYTES: usize = 12;
const TAG_BYTES: usize = 16;
const WRAPPED_KEY_BYTES: usize = KEY_BYTES + TAG_BYTES;
const PREFIX_BYTES: usize = NONCE_BYTES + WRAPPED_KEY_BYTES + NONCE_BYTES;
const INVALID: &str = "PluginServiceProtectedTlsInvalid";
const UNAVAILABLE: &str = "PluginServiceTlsProtectionUnavailable";

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub(super) struct Choice {
    reference: String,
    revision: String,
    certificate_sha256: String,
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(super) struct Admin {
    after: String,
    snapshot: String,
    reference: String,
    expected_revision: String,
    certificate_sha256: String,
}

pub(super) struct Opened {
    pub(super) identity: TlsIdentity,
    pub(super) validity: TlsValidity,
    pub(super) reference: [u8; 32],
    pub(super) metadata: Value,
}

fn metadata(record: &Record) -> Value {
    let value = record.value();
    json!({
        "reference": hex(&value.reference), "revision": value.revision.to_string(),
        "certificateSha256": hex(&value.certificate_sha256), "disabled": value.disabled,
        "available": value.provider == HMOS_PROVIDER,
    })
}

pub(super) fn page(store: &mut Store, args: Admin) -> Result<Value> {
    let after = (!args.after.is_empty()).then(|| fixed_digest(&args.after)).transpose()?;
    let expected = (!args.snapshot.is_empty()).then(|| fixed_digest(&args.snapshot)).transpose()?;
    let page = store.list_tls_identities_local(after, expected, 16).map_err(err)?;
    Ok(json!({
        "entries": page.records.iter().map(metadata).collect::<Vec<_>>(),
        "snapshot": hex(&page.snapshot), "next": page.next.map(|reference| hex(&reference)),
    }))
}

fn next_revision(expected: u64) -> Result<u64> {
    expected.checked_add(1).filter(|revision| *revision <= i64::MAX as u64)
        .ok_or_else(|| "PluginServiceTlsRevisionExhausted".into())
}

fn previous(store: &Store, reference: &[u8; 32], expected: u64, certificate: [u8; 32]) -> Result<Record> {
    let record = store.load_tls_identity(reference).map_err(err)?.ok_or("PluginServiceSavedTlsChanged")?;
    if record.value().provider != HMOS_PROVIDER { return Err(UNAVAILABLE.into()); }
    if record.value().revision != expected || record.value().certificate_sha256 != certificate {
        return Err("PluginServiceSavedTlsChanged".into());
    }
    Ok(record)
}

fn time_valid(validity: TlsValidity) -> Result<()> {
    let (before, after) = validity.authority_window()?;
    if !(before..after).contains(&now_ms()?) { return Err("PluginServiceTlsExpired".into()); }
    Ok(())
}

pub(super) fn save(
    store: &mut Store, args: Admin, cert: &[u8], key: &[u8], validity: TlsValidity, effect: &mut &'static str,
) -> Result<Value> {
    time_valid(validity)?;
    let reference = fixed_digest(&args.reference)?;
    let expected = number(&args.expected_revision)?;
    if expected == 0 {
        if !args.certificate_sha256.is_empty() || store.load_tls_identity(&reference).map_err(err)?.is_some() {
            return Err("PluginServiceSavedTlsChanged".into());
        }
    } else {
        previous(store, &reference, expected, fixed_digest(&args.certificate_sha256)?)?;
    }
    let record = protect(store.tls_store_identity().map_err(err)?, reference, next_revision(expected)?, cert, key)?;
    persist(store, &record, expected, effect)
}

pub(super) fn disable(store: &mut Store, args: Admin, effect: &mut &'static str) -> Result<Value> {
    let reference = fixed_digest(&args.reference)?;
    let expected = number(&args.expected_revision)?;
    let record = previous(store, &reference, expected, fixed_digest(&args.certificate_sha256)?)?;
    if record.value().disabled { return Ok(metadata(&record)); }
    let mut value = record.value().clone();
    value.disabled = true;
    value.revision = next_revision(expected)?;
    persist(store, &Record::encode(value).map_err(err)?, expected, effect)
}

fn persist(store: &mut Store, record: &Record, expected: u64, effect: &mut &'static str) -> Result<Value> {
    match store.save_tls_identity_local(record, expected) {
        Ok(()) => { *effect = "committed"; Ok(metadata(record)) }
        Err(Error::CommitUnknown) => { *effect = "unknown"; Err("PluginServiceTlsWriteUnknown".into()) }
        Err(error) => Err(err(error)),
    }
}

pub(super) fn open(store: &Store, choice: &Choice) -> Result<Opened> {
    let reference = fixed_digest(&choice.reference)?;
    let revision = number(&choice.revision)?;
    let certificate = fixed_digest(&choice.certificate_sha256)?;
    let record = previous(store, &reference, revision, certificate)?;
    let (identity, validity) = unprotect(&record)?;
    Ok(Opened { identity, validity, reference, metadata: metadata(&record) })
}

fn associated_data(record: &proto::Record) -> [u8; 32] {
    let mut hash = Sha256::new();
    hash.update(b"Morrow/HMOS/tls-identity/aesgcm/v1\0");
    hash.update(record.schema_version.to_le_bytes());
    hash.update(&record.store_id);
    hash.update(&record.reference);
    hash.update(record.revision.to_le_bytes());
    hash.update([u8::from(record.disabled)]);
    hash.update(&record.certificate_sha256);
    hash.update(record.provider.as_bytes());
    hash.finalize().into()
}

fn cipher(key: &[u8]) -> Result<LessSafeKey> {
    Ok(LessSafeKey::new(UnboundKey::new(&AES_256_GCM, key).map_err(|_| INVALID)?))
}

fn protect(store_id: [u8; 32], reference: [u8; 32], revision: u64, cert: &[u8], key: &[u8]) -> Result<Record> {
    if !(1..=MAX_PEM_BYTES).contains(&cert.len()) || !(1..=MAX_PEM_BYTES).contains(&key.len()) { return Err(INVALID.into()); }
    let mut record = proto::Record {
        schema_version: 1, store_id: store_id.to_vec(), reference: reference.to_vec(), revision,
        disabled: false, certificate_sha256: Sha256::digest(cert).to_vec(), provider: HMOS_PROVIDER.into(),
        ciphertext: Vec::new(),
    };
    let aad = associated_data(&record);
    let mut data_key = Zeroizing::new([0; KEY_BYTES]);
    let mut key_nonce = [0; NONCE_BYTES];
    let mut payload_nonce = [0; NONCE_BYTES];
    getrandom::fill(&mut *data_key).map_err(err)?;
    getrandom::fill(&mut key_nonce).map_err(err)?;
    getrandom::fill(&mut payload_nonce).map_err(err)?;
    let mut wrapped_key = [0; WRAPPED_KEY_BYTES];
    huks_crypt(true, &key_nonce, &aad, &*data_key, &mut wrapped_key)?;

    // Reserve the final length before appending secrets so an allocation never copies plaintext.
    let mut payload = Zeroizing::new(Vec::with_capacity(4 + cert.len() + key.len() + TAG_BYTES));
    payload.extend_from_slice(&(cert.len() as u32).to_le_bytes());
    payload.extend_from_slice(cert);
    payload.extend_from_slice(key);
    cipher(&*data_key)?.seal_in_place_append_tag(Nonce::assume_unique_for_key(payload_nonce), Aad::from(aad), &mut *payload)
        .map_err(|_| INVALID)?;
    record.ciphertext = Vec::with_capacity(PREFIX_BYTES + payload.len());
    record.ciphertext.extend_from_slice(&key_nonce);
    record.ciphertext.extend_from_slice(&wrapped_key);
    record.ciphertext.extend_from_slice(&payload_nonce);
    record.ciphertext.extend_from_slice(&payload);
    Record::encode(record).map_err(err)
}

fn unprotect(record: &Record) -> Result<(TlsIdentity, TlsValidity)> {
    let value = record.value();
    if value.disabled || value.provider != HMOS_PROVIDER { return Err("PluginServiceSavedTlsChanged".into()); }
    let (prefix, ciphertext) = value.ciphertext.split_at_checked(PREFIX_BYTES).ok_or(INVALID)?;
    if !(4 + 2 + TAG_BYTES..=4 + 2 * MAX_PEM_BYTES + TAG_BYTES).contains(&ciphertext.len()) { return Err(INVALID.into()); }
    let (key_nonce, wrapped) = prefix.split_at(NONCE_BYTES);
    let (wrapped, payload_nonce) = wrapped.split_at(WRAPPED_KEY_BYTES);
    let aad = associated_data(value);
    let mut data_key = Zeroizing::new([0; KEY_BYTES]);
    huks_crypt(false, key_nonce.try_into().map_err(|_| INVALID)?, &aad, wrapped, &mut *data_key)?;
    let mut payload = Zeroizing::new(ciphertext.to_vec());
    let raw = cipher(&*data_key)?.open_in_place(Nonce::try_assume_unique_for_key(payload_nonce).map_err(|_| INVALID)?,
        Aad::from(aad), &mut payload).map_err(|_| INVALID)?;
    let (len, files) = raw.split_at_checked(4).ok_or(INVALID)?;
    let len = u32::from_le_bytes(len.try_into().map_err(|_| INVALID)?) as usize;
    let (cert, key) = files.split_at_checked(len).ok_or(INVALID)?;
    if !(1..=MAX_PEM_BYTES).contains(&cert.len()) || !(1..=MAX_PEM_BYTES).contains(&key.len())
        || value.certificate_sha256.as_slice() != &Sha256::digest(cert)[..]
    {
        return Err(INVALID.into());
    }
    let validity = TlsValidity::from_pem(cert)?;
    let identity = TlsIdentity::from_pem(cert, key).map_err(|_| INVALID)?;
    Ok((identity, validity))
}

#[cfg(target_env = "ohos")]
unsafe extern "C" {
    fn morrow_huks_tls_key(
        encrypt: i32, nonce: *const u8, aad: *const u8, input: *const u8,
        input_size: u32, output: *mut u8, output_size: u32,
    ) -> i32;
}

#[cfg(target_env = "ohos")]
fn huks_crypt(encrypt: bool, nonce: &[u8; NONCE_BYTES], aad: &[u8; 32], input: &[u8], output: &mut [u8]) -> Result<()> {
    // The alias and the full fixed-size key buffers are validated by the native wrapper.
    let ok = unsafe { morrow_huks_tls_key(i32::from(encrypt), nonce.as_ptr(), aad.as_ptr(), input.as_ptr(),
        input.len() as u32, output.as_mut_ptr(), output.len() as u32) };
    if ok == 1 { Ok(()) } else { Err(UNAVAILABLE.into()) }
}

#[cfg(not(any(test, target_env = "ohos")))]
fn huks_crypt(_: bool, _: &[u8; NONCE_BYTES], _: &[u8; 32], _: &[u8], _: &mut [u8]) -> Result<()> {
    Err(UNAVAILABLE.into())
}

// Host tests cover the vault format and original Store. Only an OHOS run verifies HUKS.
#[cfg(all(test, not(target_env = "ohos")))]
fn huks_crypt(encrypt: bool, nonce: &[u8; NONCE_BYTES], aad: &[u8; 32], input: &[u8], output: &mut [u8]) -> Result<()> {
    let cipher = cipher(&[0x4d; KEY_BYTES])?;
    let nonce = Nonce::assume_unique_for_key(*nonce);
    if encrypt {
        let (data, tag) = output.split_at_mut(KEY_BYTES);
        data.copy_from_slice(input);
        tag.copy_from_slice(cipher.seal_in_place_separate_tag(nonce, Aad::from(aad), data).map_err(|_| INVALID)?.as_ref());
    } else {
        let mut encrypted = Zeroizing::new(input.to_vec());
        let value = cipher.open_in_place(nonce, Aad::from(aad), &mut encrypted).map_err(|_| INVALID)?;
        output.copy_from_slice(value);
    }
    Ok(())
}

#[cfg(all(test, not(target_env = "ohos")))]
mod tests {
    use super::*;

    #[test]
    #[ignore = "requires the synthetic certificate and private key used by the service integration"]
    fn envelope_accepts_bounded_pem_and_rejects_ciphertext_or_metadata_changes() {
        let root = std::path::PathBuf::from(std::env::var_os("MORROW_HMOS_SERVICE_TEST_ROOT").expect("fixture directory"));
        let mut certificate = std::fs::read(root.join("MorrowDev96Certificate.pem")).unwrap();
        let mut key = Zeroizing::new(std::fs::read(root.join("MorrowDev96Key.pem")).unwrap());
        certificate.resize(MAX_PEM_BYTES, b'\n');
        key.resize(MAX_PEM_BYTES, b'\n');
        let record = protect([1; 32], [2; 32], 1, &certificate, &key).unwrap();
        assert!(record.value().ciphertext.len() <= morrow_core::tls_identity::MAX_CIPHERTEXT_BYTES);
        assert!(unprotect(&record).is_ok());
        for case in 0..9 {
            let mut changed = record.value().clone();
            match case {
                0 => changed.store_id[0] ^= 4,
                1 => changed.reference[0] ^= 4,
                2 => changed.revision += 1,
                3 => changed.disabled = true,
                4 => changed.certificate_sha256[0] ^= 4,
                5 => changed.ciphertext[0] ^= 4,
                6 => changed.ciphertext[NONCE_BYTES] ^= 4,
                7 => changed.ciphertext[NONCE_BYTES + WRAPPED_KEY_BYTES] ^= 4,
                8 => *changed.ciphertext.last_mut().unwrap() ^= 4,
                _ => unreachable!(),
            }
            assert!(unprotect(&Record::encode(changed).unwrap()).is_err(), "unauthenticated case {case}");
        }
    }
}
