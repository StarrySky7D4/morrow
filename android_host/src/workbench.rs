use jni::{
    Env, EnvUnowned, JValue,
    errors::{Error, ThrowRuntimeExAndDefault},
    objects::{JByteArray, JObject, JString},
    strings::JNIString,
    sys::jboolean,
};
use morrow_core::audit::{android::AndroidAuditSession, sealing};
use morrow_workbench_host::{Workbench, protocol::respond_android_preview};
use std::{cell::RefCell, fs, path::Path};
use zeroize::Zeroizing;

thread_local! {
    static OWNER: RefCell<Option<Workbench>> = const { RefCell::new(None) };
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_startHost<'local>(
    mut env: EnvUnowned<'local>,
    receiver: JObject<'local>,
    directory: JString<'local>,
    seed: JByteArray<'local>,
    create: jboolean,
    qualify: jboolean,
    can_run_guest: jboolean,
) {
    env.with_env(|env| -> Result<(), Error> {
        let mut signed = Zeroizing::new([0i8; 32]);
        let result = if seed.len(env)? == 32 {
            seed.get_region(env, 0, &mut signed[..])?;
            let secret = Zeroizing::new(signed.map(|byte| byte as u8));
            let vm = env.get_java_vm()?;
            let owner = env.new_global_ref(&receiver)?;
            let transport = move |task: &[u8], digest: &[u8]| {
                vm.attach_current_thread(|env| run_workbench_task(env, owner.as_obj(), task, digest))
            };
            let credential_vm = env.get_java_vm()?;
            let credential_owner = env.new_global_ref(&receiver)?;
            let credentials = move |input: &[u8], decrypt: bool| {
                credential_vm.attach_current_thread(|env| {
                    crypt_workbench_credential(env, credential_owner.as_obj(), input, decrypt, qualify)
                })
            };
            open(
                Path::new(&directory.to_string()),
                &secret,
                create,
                qualify,
                can_run_guest,
                transport,
                credentials,
            )
        } else {
            Err("Android seed length is invalid".into())
        };
        if let Err(error) = result {
            env.throw_new(
                jni::jni_str!("java/lang/IllegalStateException"),
                JNIString::from(error.to_string()),
            )?;
        }
        Ok(())
    })
    .resolve::<ThrowRuntimeExAndDefault>();
}

fn open(
    root: &Path,
    seed: &[u8; 32],
    create: bool,
    qualify: bool,
    can_run_guest: bool,
    transport: impl FnMut(&[u8], &[u8]) -> sealing::Result<Vec<u8>> + Send + 'static,
    credentials: impl Fn(&[u8], bool) -> sealing::Result<Zeroizing<Vec<u8>>> + Send + 'static,
) -> sealing::Result<()> {
    if qualify && !cfg!(feature = "audit-qualification") {
        return Err("Android workbench qualification is disabled".into());
    }
    OWNER.with(|owner| {
        let mut owner = owner.borrow_mut();
        if owner.is_some() {
            return Err("Android workbench is already open".into());
        }
        #[allow(unused_mut)]
        let mut session = AndroidAuditSession::open(root, seed, create)?;
        #[cfg(feature = "audit-qualification")]
        if qualify {
            verify_fixture(&mut session, create)?;
            verify_credential_fixture(&mut session, |sealed| credentials(sealed, true))?;
        }
        let package = can_run_guest
            .then(|| {
                morrow_workbench_host::builtin_package::build(include_bytes!(env!(
                    "MORROW_ANDROID_GUEST"
                )))
            })
            .transpose()?;
        let codex = can_run_guest
            .then(|| {
                morrow_workbench_host::builtin_codex_package::build(include_bytes!(env!(
                    "MORROW_ANDROID_CODEX_GUEST"
                )))
            })
            .transpose()?;
        let http_forward = can_run_guest
            .then(|| {
                morrow_workbench_host::builtin_http_forward_package::build(include_bytes!(env!(
                    "MORROW_ANDROID_HTTP_FORWARD"
                )))
            })
            .transpose()?;
        *owner = Some(Workbench::open_android_preview(
            session,
            package,
            codex,
            http_forward,
            transport,
            Box::new(move |packed| credentials(packed, false).map(|sealed| sealed.to_vec())),
        )?);
        Ok(())
    })
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_exchangeHost<
    'local,
>(
    mut env: EnvUnowned<'local>,
    _receiver: JObject<'local>,
    frame: JByteArray<'local>,
    draft_cache: JString<'local>,
) -> JByteArray<'local> {
    env.with_env(|env| -> Result<JByteArray<'local>, Error> {
        let result = if frame.len(env)? <= 128 * 1024 {
            let bytes = Zeroizing::new(env.convert_byte_array(&frame)?);
            OWNER.with(|owner| -> sealing::Result<Vec<u8>> {
                let mut owner = owner.borrow_mut();
                let host = owner.as_mut().ok_or("Android workbench is closed")?;
                respond_android_preview(host, &bytes, Path::new(&draft_cache.to_string()))
            })
        } else {
            Err("Android workbench request exceeds its size limit".into())
        };
        match result {
            Ok(bytes) => env.byte_array_from_slice(&bytes),
            Err(error) => {
                env.throw_new(
                    jni::jni_str!("java/lang/IllegalStateException"),
                    JNIString::from(error.to_string()),
                )?;
                Ok(JByteArray::null())
            }
        }
    })
    .resolve::<ThrowRuntimeExAndDefault>()
}

fn run_workbench_task(
    env: &mut Env<'_>,
    receiver: &JObject<'_>,
    task: &[u8],
    digest: &[u8],
) -> sealing::Result<Vec<u8>> {
    let task = env.byte_array_from_slice(task)?;
    let digest = digest.iter().map(|byte| format!("{byte:02x}")).collect::<String>();
    let digest = env.new_string(digest)?;
    let reply = env.call_method(
        receiver,
        jni::jni_str!("runWorkbenchTask"),
        jni::jni_sig!("([BLjava/lang/String;)[B"),
        &[JValue::Object(&task), JValue::Object(&digest)],
    );
    let reply = match reply {
        Ok(value) => value.l()?,
        Err(Error::JavaException) => {
            env.exception_clear();
            return Err("Android 独立插件服务不可用。".into());
        }
        Err(error) => return Err(error.into()),
    };
    let reply = JByteArray::cast_local(env, reply)?;
    if reply.is_null() || !(9..=128 * 1024 + 8).contains(&reply.len(env)?) {
        return Err("Android 独立插件服务未返回有效结果。".into());
    }
    Ok(env.convert_byte_array(&reply)?)
}

fn crypt_workbench_credential(
    env: &mut Env<'_>,
    receiver: &JObject<'_>,
    bytes: &[u8],
    decrypt: bool,
    qualify: bool,
) -> sealing::Result<Zeroizing<Vec<u8>>> {
    let input = env.byte_array_from_slice(bytes)?;
    let reply = env.call_method(
        receiver,
        jni::jni_str!("cryptWorkbenchCredential"),
        jni::jni_sig!("([BZZ)[B"),
        &[JValue::Object(&input), JValue::Bool(decrypt), JValue::Bool(qualify)],
    );
    let reply = match reply {
        Ok(value) => value.l()?,
        Err(Error::JavaException) => {
            env.exception_clear();
            return Err("Android credential protection failed".into());
        }
        Err(error) => return Err(error.into()),
    };
    let reply = JByteArray::cast_local(env, reply)?;
    let size = reply.len(env)?;
    if !(1..=10 * 1024 + 28).contains(&size) {
        return Err("Android credential protection returned an invalid size".into());
    }
    let bytes = env.convert_byte_array(&reply).map(Zeroizing::new);
    if decrypt {
        reply.set_region(env, 0, &vec![0; size])?;
    }
    Ok(bytes?)
}

#[cfg(feature = "audit-qualification")]
fn verify_credential_fixture(
    session: &mut AndroidAuditSession,
    decrypt: impl Fn(&[u8]) -> sealing::Result<Zeroizing<Vec<u8>>>,
) -> sealing::Result<()> {
    use morrow_audit::credentials::{Error, open_android};
    use morrow_core::outbound_authority::{Record, proto::record::Kind};

    let page = session
        .runtime()
        .store_local_mut()
        .list_outbound_authorities_local(None, None, 16)?;
    let Some(record) = page
        .records
        .iter()
        .find(|item| {
            matches!(item.value().kind, Some(Kind::Credential(_)))
                && !item.value().disabled
                && item.value().revision == 2
        })
    else {
        return Ok(());
    };
    let open = |record: &Record| {
        open_android(record, |sealed| decrypt(sealed).map_err(|_| Error::Protection))
    };
    let reopened = open(record)?;
    if reopened.header_name() != "authorization"
        || reopened.value() != "Bearer morrow-android-credential-qualification-replaced"
    {
        return Err("Android credential qualification did not reopen the replaced secret".into());
    }
    let mut changed = record.value().clone();
    changed.revision += 1;
    if open(&Record::encode(changed)?).is_ok() {
        return Err("Android credential accepted changed revision metadata".into());
    }
    let mut changed = record.value().clone();
    let Some(Kind::Credential(value)) = changed.kind.as_mut() else {
        return Err("Android credential qualification record kind is invalid".into());
    };
    value.ciphertext[0] ^= 1;
    if open(&Record::encode(changed)?).is_ok() {
        return Err("Android credential accepted changed ciphertext".into());
    }
    if page
        .records
        .iter()
        .any(|item| item.value().disabled && open(item).is_ok())
    {
        return Err("Android credential accepted a disabled record".into());
    }
    Ok(())
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_legacyCardStatus<'local>(
    mut env: EnvUnowned<'local>,
    _receiver: JObject<'local>,
    card: JString<'local>,
    operation: JString<'local>,
) -> JString<'local> {
    env.with_env(|env| -> Result<JString<'local>, Error> {
        let result = OWNER.with(|owner| -> sealing::Result<_> {
            let owner = owner.borrow();
            let host = owner.as_ref().ok_or("Android workbench is closed")?;
            host.android_legacy_card_status(&card.to_string(), &operation.to_string())
        });
        match result {
            Ok(status) => env.new_string(status),
            Err(error) => {
                env.throw_new(
                    jni::jni_str!("java/lang/IllegalStateException"),
                    JNIString::from(error.to_string()),
                )?;
                Ok(JString::null())
            }
        }
    })
    .resolve::<ThrowRuntimeExAndDefault>()
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_stageFile<'local>(
    mut env: EnvUnowned<'local>,
    _receiver: JObject<'local>,
    card: JString<'local>,
    name: JString<'local>,
    kind: JString<'local>,
    path: JString<'local>,
    size: i64,
) -> JString<'local> {
    env.with_env(|env| -> Result<JString<'local>, Error> {
        let result = OWNER.with(|owner| -> sealing::Result<String> {
            let mut owner = owner.borrow_mut();
            let host = owner.as_mut().ok_or("Android workbench is closed")?;
            let mut file = fs::File::open(path.to_string())?;
            let meta = file.metadata()?;
            let size = u64::try_from(size)?;
            if !meta.is_file() || meta.len() != size {
                return Err("Android selected attachment changed before staging".into());
            }
            let asset = host.import(
                &card.to_string(),
                &name.to_string(),
                &kind.to_string(),
                &mut file,
                size,
            )?;
            Ok(asset.id)
        });
        match result {
            Ok(id) => env.new_string(id),
            Err(error) => {
                env.throw_new(
                    jni::jni_str!("java/lang/IllegalStateException"),
                    JNIString::from(error.to_string()),
                )?;
                Ok(JString::null())
            }
        }
    })
    .resolve::<ThrowRuntimeExAndDefault>()
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_exportFile<'local>(
    mut env: EnvUnowned<'local>,
    _receiver: JObject<'local>,
    card: JString<'local>,
    attachment: JString<'local>,
    path: JString<'local>,
) -> JByteArray<'local> {
    env.with_env(|env| -> Result<JByteArray<'local>, Error> {
        let result = OWNER.with(|owner| -> sealing::Result<_> {
            let owner = owner.borrow();
            let host = owner.as_ref().ok_or("Android workbench is closed")?;
            let path = path.to_string();
            let mut file = fs::OpenOptions::new()
                .create_new(true)
                .write(true)
                .open(&path)?;
            let result = host
                .export_android_attachment(&card.to_string(), &attachment.to_string(), &mut file)
                .and_then(|info| {
                    file.sync_all()?;
                    Ok(info)
                });
            drop(file);
            if result.is_err() {
                let _ = fs::remove_file(path);
            }
            result
        });
        match result {
            Ok(info) => {
                let mut receipt = [0u8; 40];
                receipt[..8].copy_from_slice(&info.byte_length.to_le_bytes());
                receipt[8..].copy_from_slice(&info.sha256);
                env.byte_array_from_slice(&receipt)
            }
            Err(error) => {
                env.throw_new(
                    jni::jni_str!("java/lang/IllegalStateException"),
                    JNIString::from(error.to_string()),
                )?;
                Ok(JByteArray::null())
            }
        }
    })
    .resolve::<ThrowRuntimeExAndDefault>()
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_finishHost<'local>(
    mut env: EnvUnowned<'local>,
    _receiver: JObject<'local>,
) {
    env.with_env(|env| -> Result<(), Error> {
        let result = OWNER.with(|owner| {
            if let Some(mut host) = owner.borrow_mut().take() {
                host.finish()?;
            }
            Ok::<(), Box<dyn std::error::Error>>(())
        });
        if let Err(error) = result {
            env.throw_new(
                jni::jni_str!("java/lang/IllegalStateException"),
                JNIString::from(error.to_string()),
            )?;
        }
        Ok(())
    })
    .resolve::<ThrowRuntimeExAndDefault>();
}

#[cfg(feature = "audit-qualification")]
fn verify_fixture(session: &mut AndroidAuditSession, create: bool) -> sealing::Result<()> {
    use morrow_core::{content::CardRecord, transaction::Lookup};
    use morrow_workbench_plugin::{Idea, persistence};

    const ID: &str = "android-workbench-fixture";
    const OPERATION: &str = "android-workbench-fixture-create";
    let idea = Idea {
        id: ID.into(),
        title: "Android 工作台协议验证".into(),
        description: "模拟器审计资料库中的合成卡片".into(),
        category: "灵感".into(),
        stage: "待整理".into(),
        ..Idea::default()
    };
    let expected = CardRecord::new(
        ID,
        "org.morrow.idea",
        1,
        &idea.title,
        persistence::encode(&idea, None)?,
    )?;
    if create {
        let receipt = session
            .runtime()
            .store_local_mut()
            .create_local(OPERATION, &expected)?;
        let progress = session.flush(16)?;
        if receipt.revision != 1
            || receipt.card_id != ID
            || progress.events != 1
            || progress.segments != 1
            || progress.more_pending
        {
            return Err(
                "Android workbench qualification seal did not confirm the synthetic card".into(),
            );
        }
    } else if session.flush(16)?.more_pending {
        return Err("Android qualification audit still has pending work".into());
    }
    let store = session.runtime_ref().store_local();
    store.integrity_check()?;
    if store
        .card(ID)?
        .is_none_or(|card| card.encode() != expected.encode())
        || !matches!(store.lookup_for_card(ID, OPERATION)?, Lookup::Committed(_))
        || store.last_sealed_segment()?.is_none()
        || store.pending_usage()? != (0, 0)
    {
        return Err("Android workbench qualification evidence does not match".into());
    }
    const WRITE_ID: &str = "android-workbench-write-v1";
    if let Some(card) = store.card(WRITE_ID)? {
        let current_revision = card.summary().revision;
        let operations = [
            "android-workbench-write-v1-create",
            "android-workbench-write-v1-edit",
        ];
        if !(1..=operations.len() as u64).contains(&current_revision) {
            return Err("Android qualification card has an unexpected revision".into());
        }
        for (index, operation) in operations
            .into_iter()
            .take(current_revision as usize)
            .enumerate()
        {
            let (commit, receipt) = store
                .operation_commit(WRITE_ID, operation)?
                .ok_or("missing Android card commit")?;
            let evidence = store.operation_evidence(WRITE_ID, operation)?;
            let [evidence] = evidence.as_slice() else {
                return Err(
                    "Android card commit did not retain one guest observation batch".into(),
                );
            };
            let projected = morrow_workbench_host::projection::verify_commit(&commit, evidence)?;
            if receipt.revision != index as u64 + 1
                || (receipt.revision == current_revision
                    && projected.card.encode() != card.encode())
            {
                return Err("Android card commit and persisted card disagree".into());
            }
        }
    }
    Ok(())
}
