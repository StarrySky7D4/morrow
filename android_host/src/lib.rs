#![cfg(target_os = "android")]
#![deny(unsafe_code)]

#[cfg(feature = "embedded-workbench")]
mod workbench;

use jni::{
    EnvUnowned,
    errors::{Error, ThrowRuntimeExAndDefault},
    objects::{JByteArray, JObject, JString},
    strings::JNIString,
    sys::{jboolean, jint},
};
use morrow_core::audit::{android::AndroidAuditSession, sealing};
use std::path::Path;
use zeroize::Zeroizing;

// This export is called only by the trusted Android bootstrap worker. Its
// borrowed arrays remain JVM-owned; the signing seed is copied and zeroized here.
#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidAuditNative_openLibrary<'local>(
    mut env: EnvUnowned<'local>,
    _receiver: JObject<'local>,
    directory: JString<'local>,
    seed: JByteArray<'local>,
    create: jboolean,
    qualify: jboolean,
) -> jint {
    env.with_env(|env| -> Result<jint, Error> {
        if seed.len(env)? != 32 {
            return Ok(-1);
        }
        let mut signed = Zeroizing::new([0i8; 32]);
        seed.get_region(env, 0, &mut signed[..])?;
        let secret = Zeroizing::new(signed.map(|byte| byte as u8));
        let directory = directory.to_string();
        match check(Path::new(&directory), &secret, create, qualify) {
            Ok(status) => Ok(status),
            Err(error) => {
                env.throw_new(
                    jni::jni_str!("java/lang/IllegalStateException"),
                    JNIString::from(error.to_string()),
                )?;
                Ok(-1)
            }
        }
    })
    .resolve::<ThrowRuntimeExAndDefault>()
}

fn check(root: &Path, seed: &[u8; 32], create: bool, qualify: bool) -> sealing::Result<jint> {
    if qualify && !cfg!(feature = "audit-qualification") {
        return Err("Android audit qualification is disabled".into());
    }
    let mut session = AndroidAuditSession::open(root, seed, create)?;
    #[cfg(feature = "audit-qualification")]
    if qualify {
        return verify_fixture(&mut session, create);
    }
    let progress = session.flush(16)?;
    if progress.more_pending {
        return Err("Android audit maintenance remains pending".into());
    }
    session.runtime_ref().store_local().integrity_check()?;
    Ok(1)
}

#[cfg(feature = "audit-qualification")]
fn verify_fixture(session: &mut AndroidAuditSession, create: bool) -> sealing::Result<jint> {
    use morrow_core::{content::CardRecord, transaction::Lookup};

    const ID: &str = "android-audit-synthetic-card";
    const OPERATION: &str = "android-audit-synthetic-create";
    let expected = CardRecord::new(
        ID,
        "morrow.text",
        1,
        "Android 审计验证",
        b"synthetic".to_vec(),
    )?;
    if create {
        let receipt = session
            .runtime()
            .store_local_mut()
            .create_local(OPERATION, &expected)?;
        if receipt.revision != 1 || receipt.card_id != ID {
            return Err("Android qualification commit receipt mismatch".into());
        }
        let progress = session.flush(16)?;
        if progress.events != 1 || progress.segments != 1 || progress.more_pending {
            return Err("Android qualification seal did not confirm the synthetic commit".into());
        }
    }

    let store = session.runtime_ref().store_local();
    store.integrity_check()?;
    let card = store
        .card(ID)?
        .ok_or("Android qualification card is missing")?;
    if card.encode() != expected.encode()
        || !matches!(store.lookup_for_card(ID, OPERATION)?, Lookup::Committed(_))
        || store.last_sealed_segment()?.is_none()
        || store.pending_usage()? != (0, 0)
    {
        return Err("Android qualification persisted evidence does not match".into());
    }
    Ok(if create { 2 } else { 3 })
}
