//! One stop signal for the workbench's admitted Changes page.
use std::{
    ffi::{CStr, c_char},
    sync::{
        Arc, Mutex,
        atomic::{AtomicU8, Ordering},
    },
};

const STOPPED: u8 = 1;
const FINISHED: u8 = 2;
const STOP_ERROR: &str = "changes page stopped";

#[derive(Default)]
pub(crate) struct RunControl(AtomicU8);

impl RunControl {
    pub(crate) fn stop(&self) -> bool {
        self.0
            .fetch_update(Ordering::AcqRel, Ordering::Acquire, |state| {
                (state & FINISHED == 0).then_some(state | STOPPED)
            })
            .is_ok()
    }

    pub(crate) fn finish(&self) -> bool {
        self.0.fetch_or(FINISHED, Ordering::AcqRel) & STOPPED != 0
    }

    pub(super) fn guard(&self) -> morrow_core::Result<()> {
        if self.0.load(Ordering::Acquire) & STOPPED != 0 {
            return Err(morrow_core::Error::Invalid(STOP_ERROR));
        }
        Ok(())
    }
}

pub(super) fn run_error(error: morrow_core::Error) -> String {
    match error {
        morrow_core::Error::Invalid(STOP_ERROR) => "PluginChangesPageStopped".into(),
        error => crate::err(error),
    }
}

pub(super) fn valid_submission(key: &str) -> bool {
    key.len() == 32
        && key
            .bytes()
            .all(|b| b.is_ascii_hexdigit() && !b.is_ascii_uppercase())
        && key != "00000000000000000000000000000000"
}

static ACTIVE: Mutex<Option<(String, Arc<RunControl>)>> = Mutex::new(None);

pub(crate) fn control_for(key: &str) -> Option<Arc<RunControl>> {
    let active = ACTIVE.lock().ok()?;
    let (submission, control) = active.as_ref()?;
    (submission == key).then(|| control.clone())
}

fn register(key: &str) -> bool {
    if !valid_submission(key) {
        return false;
    }
    let Ok(mut active) = ACTIVE.lock() else {
        return false;
    };
    if active.is_some() {
        return false;
    }
    *active = Some((key.to_owned(), Arc::new(RunControl::default())));
    true
}

fn release(key: &str) {
    if let Ok(mut active) = ACTIVE.lock()
        && active
            .as_ref()
            .is_some_and(|(submission, _)| submission == key)
    {
        *active = None;
    }
}

/// The native owner supplies a live, NUL-terminated UTF-8 submission key.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_changes_begin(key: *const c_char) -> bool {
    !key.is_null() && unsafe { CStr::from_ptr(key) }.to_str().is_ok_and(register)
}

/// Signals only the matching registered run, independently of the Store lock.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_changes_stop(key: *const c_char) -> bool {
    !key.is_null()
        && unsafe { CStr::from_ptr(key) }
            .to_str()
            .ok()
            .and_then(control_for)
            .is_some_and(|control| control.stop())
}

/// Releases the slot after the owning native work has ended.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn morrow_hmos_changes_release(key: *const c_char) {
    if !key.is_null()
        && let Ok(key) = unsafe { CStr::from_ptr(key) }.to_str()
    {
        release(key);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bridge_stop_is_bound_to_the_registered_submission_and_rejects_late_stop() {
        let submission = c"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
        let unrelated = c"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
        let input = c"{\"action\":\"plugin_changes_wait_claim\",\"plugin\":{\"changesSubmission\":\"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\"}}";
        unsafe {
            assert!(!morrow_hmos_changes_begin(
                c"00000000000000000000000000000000".as_ptr()
            ));
            assert!(morrow_hmos_changes_begin(submission.as_ptr()));
            assert!(!morrow_hmos_changes_begin(unrelated.as_ptr()));
            assert!(!morrow_hmos_changes_stop(unrelated.as_ptr()));
            let raw = crate::morrow_hmos_changes_request(input.as_ptr(), submission.as_ptr());
            let reply: serde_json::Value =
                serde_json::from_slice(CStr::from_ptr(raw).to_bytes()).unwrap();
            crate::morrow_hmos_free(raw);
            assert_eq!(reply["error"], "PluginChangesSubmissionInvalid");
            assert_eq!(reply["effect"], "not_committed");
            assert!(!morrow_hmos_changes_stop(submission.as_ptr()));
            morrow_hmos_changes_release(submission.as_ptr());
            assert!(morrow_hmos_changes_begin(submission.as_ptr()));
            assert!(morrow_hmos_changes_stop(submission.as_ptr()));
            let control = control_for(submission.to_str().unwrap()).unwrap();
            assert!(control.guard().is_err());
            assert!(control.finish());
            assert!(!morrow_hmos_changes_stop(submission.as_ptr()));
            morrow_hmos_changes_release(submission.as_ptr());
            assert!(control_for(submission.to_str().unwrap()).is_none());
        }
    }
}
