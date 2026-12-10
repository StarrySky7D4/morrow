#![cfg(target_os = "android")]
#![deny(unsafe_code)]

use jni::{
    EnvUnowned,
    errors::{Error, ThrowRuntimeExAndDefault},
    objects::{JByteArray, JObject, JString},
    strings::JNIString,
};
use morrow_plugin_runtime::{Cancellation, Limits, MAX_TASK_BYTES, Runner};
use sha2::{Digest, Sha256};

static GUEST: &[u8] = include_bytes!(env!("MORROW_ANDROID_GUEST"));

#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "system" fn Java_dev_morrow_morrow_1studio_AndroidPluginService_executeTask<'local>(
    mut env: EnvUnowned<'local>,
    _service: JObject<'local>,
    expected_digest: JString<'local>,
    task: JByteArray<'local>,
) -> JByteArray<'local> {
    env.with_env(|env| -> Result<JByteArray<'local>, Error> {
        let digest = format!("{:x}", Sha256::digest(GUEST));
        let task_len = task.len(env)?;
        let result = if expected_digest.to_string() != digest {
            Err("Android guest digest mismatch")
        } else if !(1..=MAX_TASK_BYTES).contains(&task_len) {
            Err("Android isolated task exceeds its frame limit")
        } else {
            let input = env.convert_byte_array(&task)?;
            execute(&input)
        };
        match result {
            Ok(completion) => env.byte_array_from_slice(&completion),
            Err(error) => {
                env.throw_new(
                    jni::jni_str!("java/lang/IllegalStateException"),
                    JNIString::from(error),
                )?;
                Ok(JByteArray::null())
            }
        }
    })
    .resolve::<ThrowRuntimeExAndDefault>()
}

fn execute(input: &[u8]) -> Result<Vec<u8>, &'static str> {
    let runner = Runner::new_isolated_task(GUEST, Limits::default())
        .map_err(|_| "Android isolated guest could not be prepared")?;
    let task = runner.run_task(input, &mut |_| Err(()), Cancellation::default());
    if task.report.outcome != Ok(0) || task.report.host_calls != 0 {
        return Err("Android isolated guest failed");
    }
    let completion = task
        .completion
        .ok_or("Android isolated guest did not complete")?;
    let mut frame = Vec::with_capacity(8 + completion.len());
    frame.extend_from_slice(&task.report.fuel_remaining.to_le_bytes());
    frame.extend_from_slice(&completion);
    Ok(frame)
}
