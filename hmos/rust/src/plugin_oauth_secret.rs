//! Host-only OAuth material using the Windows payload schema and the app HUKS key.
use crate::plugin_oauth_flow::{Error, Result};
use morrow_core::outbound_authority::{
    HMOS_OAUTH_PROVIDER, Record, oauth_secret_proto::Secret, proto::{self, record::Kind},
};
use prost::Message;
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

const MAGIC: &[u8; 5] = b"MOAH1";
const PREFIX: usize = 77;
const MAX_PLAINTEXT: usize = 9216;

pub struct Tokens {
    pub access: Zeroizing<String>,
    pub refresh: Zeroizing<String>,
    pub access_expires_ms: u64,
}

pub struct Account {
    pub binding: [u8; 32],
    pub resource_scope: [u8; 32],
    pub reference: [u8; 32],
    pub revision: u64,
    pub created_ms: u64,
    pub expires_ms: u64,
}

fn valid(account: &Account, tokens: &Tokens) -> bool {
    ![account.binding, account.resource_scope, account.reference].contains(&[0; 32])
        && account.revision > 0
        && account.created_ms > 0
        && account.created_ms < tokens.access_expires_ms
        && tokens.access_expires_ms <= account.expires_ms
        && [&tokens.access, &tokens.refresh].iter().all(|value| {
            (1..=4096).contains(&value.len()) && value.bytes().all(|b| (0x21..=0x7e).contains(&b))
        })
}

fn aad(library: &[u8; 32], value: &proto::Record, prefix: &[u8]) -> [u8; 32] {
    let mut hash = Sha256::new();
    hash.update(b"Morrow/HMOS/OAuth/AES-GCM/v1\0");
    hash.update(library);
    hash.update(prefix);
    hash.update(&value.reference);
    hash.update(value.revision.to_le_bytes());
    hash.update(value.created_ms.to_le_bytes());
    hash.update(value.expires_ms.to_le_bytes());
    hash.finalize().into()
}

pub fn resource_scope(library: &[u8; 32], package: &[u8; 32], origin: &str) -> [u8; 32] {
    let mut hash = Sha256::new();
    hash.update(b"Morrow/OAuth/resource/v1\0");
    hash.update(library);
    hash.update(package);
    hash.update(origin.as_bytes());
    hash.finalize().into()
}

pub fn seal(library: &[u8; 32], account: Account, tokens: &Tokens) -> Result<Record> {
    if !valid(&account, tokens) { return Err(Error::Invalid); }
    let secret = Secret {
        binding: account.binding.to_vec(),
        resource_scope: account.resource_scope.to_vec(),
        reference: account.reference.to_vec(),
        revision: account.revision,
        account_created_ms: account.created_ms,
        account_expires_ms: account.expires_ms,
        access_expires_ms: tokens.access_expires_ms,
        access_token: tokens.access.to_string(),
        refresh_token: tokens.refresh.to_string(),
    };
    let mut value = proto::Record {
        schema_version: 1,
        reference: account.reference.to_vec(),
        revision: account.revision,
        created_ms: account.created_ms,
        expires_ms: account.expires_ms,
        disabled: false,
        kind: None,
    };
    let mut ciphertext = [MAGIC.as_slice(), &account.resource_scope,
        &tokens.access_expires_ms.to_le_bytes(), &account.binding].concat();
    let raw = Zeroizing::new(secret.encode_to_vec());
    if raw.len() > MAX_PLAINTEXT { return Err(Error::Invalid); }
    let encrypted = protect::seal(&raw, &aad(library, &value, &ciphertext)).map_err(|_| Error::Storage)?;
    ciphertext.extend(encrypted);
    value.kind = Some(Kind::Credential(proto::Credential { provider: HMOS_OAUTH_PROVIDER.into(), ciphertext }));
    Record::encode(value).map_err(|_| Error::Storage)
}

pub fn protected(record: &Record) -> Option<&[u8]> {
    let Some(Kind::Credential(credential)) = &record.value().kind else { return None; };
    (credential.provider == HMOS_OAUTH_PROVIDER).then_some(credential.ciphertext.as_slice())
}

fn header(record: &Record) -> Result<(&[u8], [u8; 32], u64, [u8; 32])> {
    let value = record.value();
    let bytes = protected(record).filter(|bytes| !value.disabled && bytes.starts_with(MAGIC))
        .filter(|bytes| bytes.len() > PREFIX).ok_or(Error::NotApproved)?;
    let scope = bytes[5..37].try_into().map_err(|_| Error::Invalid)?;
    let expiry = u64::from_le_bytes(bytes[37..45].try_into().map_err(|_| Error::Invalid)?);
    let binding = bytes[45..PREFIX].try_into().map_err(|_| Error::Invalid)?;
    if scope == [0; 32] || binding == [0; 32] || expiry <= value.created_ms || expiry > value.expires_ms {
        return Err(Error::Invalid);
    }
    Ok((bytes, scope, expiry, binding))
}

pub fn access_policy(record: &Record) -> Result<([u8; 32], u64)> {
    let (_, scope, expiry, _) = header(record)?;
    Ok((scope, expiry))
}

pub fn binding_hint(record: &Record) -> Result<[u8; 32]> { Ok(header(record)?.3) }

fn material(library: &[u8; 32], record: &Record) -> Result<(Account, Tokens)> {
    let (bytes, resource_scope, expiry, binding) = header(record)?;
    let value = record.value();
    let raw = protect::unseal(&bytes[PREFIX..], &aad(library, value, &bytes[..PREFIX]), MAX_PLAINTEXT)
        .map_err(|_| Error::NotApproved)?;
    let mut secret = Secret::decode(raw.as_slice()).map_err(|_| Error::Invalid)?;
    if secret.binding != binding
        || secret.resource_scope != resource_scope
        || secret.access_expires_ms != expiry
        || secret.reference != value.reference
        || secret.revision != value.revision
        || secret.account_created_ms != value.created_ms
        || secret.account_expires_ms != value.expires_ms
    {
        return Err(Error::NotApproved);
    }
    let account = Account {
        binding, resource_scope, reference: record.reference(),
        revision: value.revision, created_ms: value.created_ms, expires_ms: value.expires_ms,
    };
    let tokens = Tokens {
        access: Zeroizing::new(std::mem::take(&mut secret.access_token)),
        refresh: Zeroizing::new(std::mem::take(&mut secret.refresh_token)),
        access_expires_ms: expiry,
    };
    if !valid(&account, &tokens) { return Err(Error::Invalid); }
    Ok((account, tokens))
}

pub fn open(library: &[u8; 32], binding: [u8; 32], record: &Record) -> Result<Tokens> {
    let (account, tokens) = material(library, record)?;
    if account.binding != binding { return Err(Error::NotApproved); }
    Ok(tokens)
}

pub fn bearer(library: &[u8; 32], scope: [u8; 32], record: &Record) -> Result<Zeroizing<String>> {
    let (account, tokens) = material(library, record)?;
    if account.resource_scope != scope { return Err(Error::NotApproved); }
    Ok(Zeroizing::new(format!("Bearer {}", tokens.access.as_str())))
}

#[cfg(not(all(test, not(target_env = "ohos"))))]
use crate::plugin_credentials as protect;

// Host-only AES tests exercise the same envelope/AAD without requiring a device key.
#[cfg(all(test, not(target_env = "ohos")))]
mod protect {
    use ring::aead::{AES_256_GCM, Aad, LessSafeKey, Nonce, UnboundKey};
    use zeroize::Zeroizing;

    const ERROR: &str = "OAuth test protection failed";

    fn key() -> LessSafeKey {
        LessSafeKey::new(UnboundKey::new(&AES_256_GCM, &[0x42; 32]).unwrap())
    }

    pub fn seal(raw: &[u8], aad: &[u8; 32]) -> crate::Result<Vec<u8>> {
        let mut nonce = [0; 12];
        getrandom::fill(&mut nonce).map_err(|_| ERROR)?;
        let mut bytes = Zeroizing::new(raw.to_vec());
        key().seal_in_place_append_tag(Nonce::assume_unique_for_key(nonce), Aad::from(aad), &mut *bytes)
            .map_err(|_| ERROR)?;
        Ok([nonce.as_slice(), bytes.as_slice()].concat())
    }

    pub fn unseal(bytes: &[u8], aad: &[u8; 32], limit: usize) -> crate::Result<Zeroizing<Vec<u8>>> {
        let (nonce, bytes) = bytes.split_at_checked(12).ok_or(ERROR)?;
        if !bytes.len().checked_sub(16).is_some_and(|size| (1..=limit).contains(&size)) {
            return Err(ERROR.into());
        }
        let mut bytes = Zeroizing::new(bytes.to_vec());
        let length = key().open_in_place(Nonce::try_assume_unique_for_key(nonce).map_err(|_| ERROR)?,
            Aad::from(aad), &mut bytes).map_err(|_| ERROR)?.len();
        bytes.truncate(length);
        Ok(bytes)
    }
}
