//! Pure injected-resolver tests: no KnownFolder, FFI, Job, profile or process.

use super::*;
use std::cell::Cell;
fn caller(key: &str, value: &str) -> BTreeMap<String, String> {
    BTreeMap::from([(key.into(), value.into())])
}
#[test]
fn resolver_failure_returns_once_without_prepared_value_or_fallback() {
    let calls = Cell::new(0);
    let result = prepare_trusted_host_environment_with(&BTreeMap::new(), || {
        calls.set(calls.get() + 1);
        Err(io::Error::new(
            io::ErrorKind::PermissionDenied,
            "injected resolver failure",
        ))
    });
    assert!(matches!(result, Err(ref error) if error.kind() == io::ErrorKind::PermissionDenied));
    assert_eq!(calls.get(), 1);
}
#[test]
fn caller_overrides_and_guest_keys_reject_before_resolver() {
    for key in [
        "LOCALAPPDATA",
        "localappdata",
        "MORROW_C28_SESSION_QUALIFICATION",
        "morrow_c28_session_qualification",
        "PATH",
        "SYSTEMROOT",
    ] {
        let calls = Cell::new(0);
        let env = caller(key, "public");
        assert!(environment_block(&env, false).is_err());
        assert!(
            prepare_trusted_host_environment_with(&env, || {
                calls.set(calls.get() + 1);
                Ok("C:/synthetic-only".into())
            })
            .is_err()
        );
        assert_eq!(calls.get(), 0);
    }
    assert_eq!(
        child_environment(&BTreeMap::new(), false).unwrap(),
        vec![0, 0]
    );
}
#[test]
fn owned_prepared_block_consumes_exact_bytes_without_second_lookup() {
    let calls = Cell::new(0);
    let mut env = caller("SystemRoot", "C:/Windows");
    let prepared = prepare_trusted_host_environment_with(&env, || {
        calls.set(calls.get() + 1);
        Ok("C:/synthetic-only".into())
    })
    .unwrap();
    env.insert("LOCALAPPDATA".into(), "C:/later-caller-override".into());
    let raw = prepared.into_block(); // Same consume as spawn_prepared_host; no resolver argument.
    assert_eq!(
        String::from_utf16(&raw).unwrap(),
        "LOCALAPPDATA=C:/synthetic-only\0SystemRoot=C:/Windows\0\0"
    );
    assert_eq!(calls.get(), 1);
}
#[test]
fn invalid_resolver_value_is_rejected_without_fallback() {
    let calls = Cell::new(0);
    assert!(
        prepare_trusted_host_environment_with(&BTreeMap::new(), || {
            calls.set(calls.get() + 1);
            Ok("bad\0folder".into())
        })
        .is_err()
    );
    assert_eq!(calls.get(), 1);
}
#[cfg(feature = "c28-product-session-qualification")]
#[test]
fn qualified_resolver_failure_returns_once_without_fallback() {
    let calls = Cell::new(0);
    let result = prepare_qualified_host_environment_with(&BTreeMap::new(), &[1; 32], || {
        calls.set(calls.get() + 1);
        Err(io::Error::new(
            io::ErrorKind::NotFound,
            "injected resolver failure",
        ))
    });
    assert!(matches!(result, Err(ref error) if error.kind() == io::ErrorKind::NotFound));
    assert_eq!(calls.get(), 1);
}
#[cfg(feature = "c28-product-session-qualification")]
#[test]
fn qualified_prepared_block_preserves_digest_and_caller_admission() {
    let calls = Cell::new(0);
    let env = caller("SystemRoot", "C:/Windows");
    let prepared = prepare_qualified_host_environment_with(&env, &[0xab; 32], || {
        calls.set(calls.get() + 1);
        Ok("C:/synthetic-only".into())
    })
    .unwrap();
    assert_eq!(
        String::from_utf16(&prepared.into_block()).unwrap(),
        format!(
            "LOCALAPPDATA=C:/synthetic-only\0MORROW_C28_SESSION_QUALIFICATION={}\0SystemRoot=C:/Windows\0\0",
            "ab".repeat(32)
        )
    );
    assert_eq!(calls.get(), 1);
    for key in ["LOCALAPPDATA", "MORROW_C28_SESSION_QUALIFICATION"] {
        assert!(
            prepare_qualified_host_environment_with(&caller(key, "public"), &[1; 32], || {
                panic!("rejected caller must not reach resolver")
            })
            .is_err()
        );
    }
}
