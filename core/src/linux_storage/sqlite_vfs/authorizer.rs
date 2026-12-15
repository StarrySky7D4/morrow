//! Limit SQL statements to the active transaction or read scope.
use super::{State, callback};
use rusqlite::ffi;
use std::{
    ffi::{CStr, c_char, c_int, c_void},
    sync::atomic::Ordering,
};

pub(super) unsafe extern "C" fn authorizer(
    context: *mut c_void,
    action: c_int,
    first: *const c_char,
    second: *const c_char,
    _db: *const c_char,
    _trigger: *const c_char,
) -> c_int {
    callback(|| {
        let state = unsafe { &*context.cast::<State>() };
        if matches!(action, ffi::SQLITE_ATTACH | ffi::SQLITE_DETACH) {
            return ffi::SQLITE_DENY;
        }
        if matches!(action, ffi::SQLITE_TRANSACTION | ffi::SQLITE_SAVEPOINT) {
            if !state.internal_control.load(Ordering::Acquire) {
                return ffi::SQLITE_DENY;
            }
            #[cfg(test)]
            if action == ffi::SQLITE_TRANSACTION
                && unsafe { CStr::from_ptr(first) }
                    .to_bytes()
                    .eq_ignore_ascii_case(b"ROLLBACK")
                && state.fail_rollback.swap(false, Ordering::AcqRel)
            {
                return ffi::SQLITE_DENY;
            }
            return ffi::SQLITE_OK;
        }
        if state.store_read_only.load(Ordering::Acquire) {
            // This scope is private to borrowed Store reads. A cached DML
            // statement is invalidated on entry, so it cannot bypass this
            // authorizer by having been prepared in a previous write scope.
            return match action {
                ffi::SQLITE_READ
                | ffi::SQLITE_SELECT
                | ffi::SQLITE_FUNCTION
                | ffi::SQLITE_RECURSIVE => ffi::SQLITE_OK,
                ffi::SQLITE_PRAGMA if second.is_null() => {
                    let pragma = unsafe { CStr::from_ptr(first) }.to_bytes();
                    if [
                        b"application_id".as_slice(),
                        b"user_version",
                        b"integrity_check",
                        b"foreign_key_check",
                        b"page_count",
                        b"page_size",
                    ]
                    .iter()
                    .any(|name| pragma.eq_ignore_ascii_case(name))
                    {
                        ffi::SQLITE_OK
                    } else {
                        ffi::SQLITE_DENY
                    }
                }
                _ => ffi::SQLITE_DENY,
            };
        }
        if action == ffi::SQLITE_PRAGMA && !second.is_null() {
            let pragma = unsafe { CStr::from_ptr(first) }.to_bytes();
            // Schema identity metadata is allowed. All profile-changing PRAGMA
            // writes are rejected once the wrapper has fixed its profile.
            if !pragma.eq_ignore_ascii_case(b"application_id")
                && !pragma.eq_ignore_ascii_case(b"user_version")
            {
                // The fixed Store initializer executes this one statement
                // without a caller callback while this capability is held.
                if state.internal_store_init.load(Ordering::Acquire)
                    && pragma.eq_ignore_ascii_case(b"foreign_keys")
                    && unsafe { CStr::from_ptr(second) }
                        .to_bytes()
                        .eq_ignore_ascii_case(b"ON")
                {
                    return ffi::SQLITE_OK;
                }
                return ffi::SQLITE_DENY;
            }
        }
        ffi::SQLITE_OK
    })
}
