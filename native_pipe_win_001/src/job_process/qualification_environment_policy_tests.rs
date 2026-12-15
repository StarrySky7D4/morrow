//! Pure tests: no KnownFolder, FFI, process, profile, DB or VM call.

use super::*;
const MARKER: &str = "MORROW_C28_SESSION_QUALIFICATION";
fn caller(key: &str, value: &str) -> BTreeMap<String, String> {
    BTreeMap::from([(key.into(), value.into())])
}
#[test]
fn ordinary_paths_reject_marker_and_folder_overrides() {
    for key in [
        MARKER,
        "morrow_c28_session_qualification",
        "LOCALAPPDATA",
        "localappdata",
        "PATH",
        "SYSTEMROOT",
        "SystemRoot=bad",
    ] {
        let env = caller(key, "0");
        assert!(environment_block(&env, false).is_err());
        assert!(child_environment(&env, true).is_err()); // Before OS lookup.
    }
}
#[test]
fn ordinary_encoder_rejects_invalid_values_and_unknown_keys() {
    assert!(environment_block(&caller("SystemRoot", "bad\0value"), false).is_err());
    for key in ["", "OTHER", "SystemRoot\0", "SystemRoot="] {
        assert!(environment_block(&caller(key, "public"), false).is_err());
    }
    let valid = BTreeMap::from([
        ("SystemRoot".into(), "C:/Windows".into()),
        ("WINDIR".into(), "C:/Windows".into()),
        ("COMSPEC".into(), "C:/Windows/System32/cmd.exe".into()),
    ]);
    let text = String::from_utf16(&environment_block(&valid, false).unwrap()).unwrap();
    assert_eq!(
        text,
        "COMSPEC=C:/Windows/System32/cmd.exe\0SystemRoot=C:/Windows\0WINDIR=C:/Windows\0\0"
    );
}
#[cfg(not(feature = "c28-product-session-qualification"))]
#[test]
fn default_off_trusted_encoder_rejects_marker() {
    assert!(environment_block(&caller(MARKER, &"a".repeat(64)), true).is_err());
}
#[cfg(feature = "c28-product-session-qualification")]
#[test]
fn typed_digest_has_exact_fixed_width_lower_hex() {
    let mut digest = [0u8; 32];
    digest[0] = 0xab;
    digest[31] = 0xef;
    let value = qualification_digest_hex(&digest);
    assert_eq!(value.len(), 64);
    assert_eq!(value, format!("ab{}ef", "00".repeat(30)));
    assert!(
        value
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    );
}
#[cfg(feature = "c28-product-session-qualification")]
#[test]
fn qualified_encoder_injects_only_typed_digest_and_native_folder() {
    let raw = qualified_environment_block(
        &caller("SystemRoot", "C:/Windows"),
        "C:/native-known-folder",
        &[0xab; 32],
    )
    .unwrap();
    let text = String::from_utf16(&raw).unwrap();
    assert_eq!(
        text,
        format!(
            "LOCALAPPDATA=C:/native-known-folder\0{MARKER}={}\0SystemRoot=C:/Windows\0\0",
            "ab".repeat(32)
        )
    );
    assert!(environment_block(&caller(MARKER, &"ab".repeat(32)), true).is_err());
}
#[cfg(feature = "c28-product-session-qualification")]
#[test]
fn qualified_encoder_rejects_caller_marker_formats_and_overrides() {
    let values = [
        String::new(),
        "a".into(),
        "a".repeat(63),
        "a".repeat(65),
        "A".repeat(64),
        "g".repeat(64),
        "a".repeat(64),
    ];
    for value in &values {
        assert!(
            qualified_environment_block(&caller(MARKER, value), "C:/native", &[1; 32]).is_err()
        );
    }
    for key in [
        "LOCALAPPDATA",
        "localappdata",
        "PATH",
        "morrow_c28_session_qualification",
        "SYSTEMROOT",
    ] {
        assert!(
            qualified_environment_block(&caller(key, "public"), "C:/native", &[1; 32]).is_err()
        );
    }
    assert!(
        qualified_environment_block(&caller("SystemRoot", "bad\0value"), "C:/native", &[1; 32])
            .is_err()
    );
    assert!(qualified_environment_block(&BTreeMap::new(), "bad\0folder", &[1; 32]).is_err());
}
