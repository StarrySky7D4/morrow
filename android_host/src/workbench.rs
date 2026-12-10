use jni::{
    Env, EnvUnowned, JValue,
    errors::{Error, ThrowRuntimeExAndDefault},
    objects::{JByteArray, JObject, JString},
    strings::JNIString,
    sys::jboolean,
};
use morrow_core::audit::{android::AndroidAuditSession, sealing};
use morrow_workbench_host::{Workbench, protocol::respond_android_preview};
use std::{cell::RefCell, path::Path};
use zeroize::Zeroizing;

thread_local! {
    static OWNER: RefCell<Option<Workbench>> = const { RefCell::new(None) };
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_startHost<'local>(
    mut env: EnvUnowned<'local>,
    _receiver: JObject<'local>,
    directory: JString<'local>,
    seed: JByteArray<'local>,
    create: jboolean,
    qualify: jboolean,
) {
    env.with_env(|env| -> Result<(), Error> {
        let mut signed = Zeroizing::new([0i8; 32]);
        let result = if seed.len(env)? == 32 {
            seed.get_region(env, 0, &mut signed[..])?;
            let secret = Zeroizing::new(signed.map(|byte| byte as u8));
            open(Path::new(&directory.to_string()), &secret, create, qualify)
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

fn open(root: &Path, seed: &[u8; 32], create: bool, qualify: bool) -> sealing::Result<()> {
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
        }
        *owner = Some(Workbench::open_android_preview(session)?);
        Ok(())
    })
}

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidWorkbenchNative_exchangeHost<
    'local,
>(
    mut env: EnvUnowned<'local>,
    receiver: JObject<'local>,
    frame: JByteArray<'local>,
) -> JByteArray<'local> {
    env.with_env(|env| -> Result<JByteArray<'local>, Error> {
        let result = if frame.len(env)? <= 128 * 1024 {
            let bytes = env.convert_byte_array(&frame)?;
            OWNER.with(|owner| -> sealing::Result<Vec<u8>> {
                let mut owner = owner.borrow_mut();
                let host = owner.as_mut().ok_or("Android workbench is closed")?;
                respond_android_preview(host, &bytes, |task| run_studio_task(env, &receiver, task))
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

fn run_studio_task(
    env: &mut Env<'_>,
    receiver: &JObject<'_>,
    task: &[u8],
) -> sealing::Result<Vec<u8>> {
    let task = env.byte_array_from_slice(task)?;
    let digest = env.new_string(env!("MORROW_ANDROID_GUEST_SHA256"))?;
    let reply = env.call_method(
        receiver,
        jni::jni_str!("runStudioTask"),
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
    if reply.is_null() || !(1..=128 * 1024).contains(&reply.len(env)?) {
        return Err("Android 独立插件服务未返回有效结果。".into());
    }
    Ok(env.convert_byte_array(&reply)?)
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
    Ok(())
}
