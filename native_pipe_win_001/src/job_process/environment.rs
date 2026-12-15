//! Validate the caller allowlist before preparing a one-shot child environment.

use super::input;
use std::{collections::BTreeMap, io};

pub(super) fn environment_block(
    environment: &BTreeMap<String, String>,
    trusted_host: bool,
) -> io::Result<Vec<u16>> {
    let mut entries = Vec::with_capacity(environment.len());
    for (key, value) in environment {
        if !matches!(key.as_str(), "SystemRoot" | "WINDIR" | "COMSPEC")
            && !(trusted_host && key == "LOCALAPPDATA")
        {
            return Err(input("environment key is outside the child allowlist"));
        }
        if key.is_empty() || key.contains(['=', '\0']) || value.contains('\0') {
            return Err(input("invalid environment key or value"));
        }
        entries.push((key.to_uppercase(), key, value));
    }
    entries.sort_by(|a, b| a.0.cmp(&b.0));
    if entries.windows(2).any(|pair| pair[0].0 == pair[1].0) {
        return Err(input("case-insensitive duplicate environment key"));
    }
    let mut block = Vec::new();
    for (_, key, value) in entries {
        block.extend(key.encode_utf16());
        block.push(b'=' as u16);
        block.extend(value.encode_utf16());
        block.push(0);
    }
    if block.is_empty() {
        block.push(0);
    }
    block.push(0);
    Ok(block)
}

// Shared current-primary-token candidate; namespace qualification remains OPEN.
// No caller environment value or fallback participates in this resolver.
pub(super) fn trusted_local_app_data() -> io::Result<String> {
    morrow_windows_user_directories::current_process_local_app_data()
}

/// An already encoded trusted-host environment. Private fields prevent caller
/// blocks/profile overrides/markers. Not Clone: moved into one spawn attempt.
pub struct PreparedTrustedHostEnvironment {
    encoded: Vec<u16>,
}
impl PreparedTrustedHostEnvironment {
    pub(super) fn into_block(self) -> Vec<u16> {
        self.encoded
    }
}

/// Prepare the current-process token-derived candidate before profile/Owner/lease/Job effects.
/// Namespace qualification remains OPEN; this one-shot prepared block grants no new authority.
pub fn prepare_trusted_host_environment(
    environment: &BTreeMap<String, String>,
) -> io::Result<PreparedTrustedHostEnvironment> {
    prepare_trusted_host_environment_with(environment, trusted_local_app_data)
}
pub(crate) fn prepare_trusted_host_environment_with(
    environment: &BTreeMap<String, String>,
    resolve: impl FnOnce() -> io::Result<String>,
) -> io::Result<PreparedTrustedHostEnvironment> {
    environment_block(environment, false)?;
    let mut trusted = environment.clone();
    trusted.insert("LOCALAPPDATA".into(), resolve()?);
    Ok(PreparedTrustedHostEnvironment {
        encoded: environment_block(&trusted, true)?,
    })
}

#[cfg(feature = "c28-product-session-qualification")]
pub fn prepare_qualified_host_environment(
    environment: &BTreeMap<String, String>,
    plan_digest: [u8; 32],
) -> io::Result<PreparedTrustedHostEnvironment> {
    prepare_qualified_host_environment_with(environment, &plan_digest, trusted_local_app_data)
}
#[cfg(feature = "c28-product-session-qualification")]
pub(super) fn prepare_qualified_host_environment_with(
    environment: &BTreeMap<String, String>,
    plan_digest: &[u8; 32],
    resolve: impl FnOnce() -> io::Result<String>,
) -> io::Result<PreparedTrustedHostEnvironment> {
    environment_block(environment, false)?;
    let native_folder = resolve()?;
    Ok(PreparedTrustedHostEnvironment {
        encoded: qualified_environment_block(environment, &native_folder, plan_digest)?,
    })
}

pub(super) fn child_environment(
    environment: &BTreeMap<String, String>,
    trusted_host: bool,
) -> io::Result<Vec<u16>> {
    // Validate the caller's same three-key allowlist before any augmentation.
    let ordinary = environment_block(environment, false)?;
    if !trusted_host {
        return Ok(ordinary);
    }
    Ok(prepare_trusted_host_environment(environment)?.into_block())
}

// Internal qualified-host injection; neither ordinary caller allowlist changes.
#[cfg(feature = "c28-product-session-qualification")]
const QUALIFICATION_ENV: &str = "MORROW_C28_SESSION_QUALIFICATION";

#[cfg(feature = "c28-product-session-qualification")]
pub(super) fn qualification_digest_hex(digest: &[u8; 32]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut value = String::with_capacity(64);
    for byte in digest {
        value.push(HEX[(byte >> 4) as usize] as char);
        value.push(HEX[(byte & 15) as usize] as char);
    }
    value
}

// Pure encoder; native_folder comes only from the current-process token-derived candidate.
#[cfg(feature = "c28-product-session-qualification")]
pub(super) fn qualified_environment_block(
    environment: &BTreeMap<String, String>,
    native_folder: &str,
    plan_digest: &[u8; 32],
) -> io::Result<Vec<u16>> {
    environment_block(environment, false)?;
    let mut trusted = environment.clone();
    trusted.insert("LOCALAPPDATA".into(), native_folder.into());
    environment_block(&trusted, true)?;
    trusted.insert(
        QUALIFICATION_ENV.into(),
        qualification_digest_hex(plan_digest),
    );
    let mut entries: Vec<_> = trusted
        .iter()
        .map(|(key, value)| (key.to_uppercase(), key, value))
        .collect();
    entries.sort_by(|a, b| a.0.cmp(&b.0));
    let mut block = Vec::new();
    for (_, key, value) in entries {
        block.extend(key.encode_utf16());
        block.push(b'=' as u16);
        block.extend(value.encode_utf16());
        block.push(0);
    }
    block.push(0);
    Ok(block)
}

#[cfg(feature = "c28-product-session-qualification")]
pub(super) fn qualified_child_environment(
    environment: &BTreeMap<String, String>,
    plan_digest: &[u8; 32],
) -> io::Result<Vec<u16>> {
    Ok(prepare_qualified_host_environment(environment, *plan_digest)?.into_block())
}

#[cfg(test)]
impl PreparedTrustedHostEnvironment {
    pub(crate) fn from_raw_block_for_test(encoded: Vec<u16>) -> Self {
        Self { encoded }
    }
}
