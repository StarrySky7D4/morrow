//! Pure UTF-16/path-shape tests: no token/userenv/FS/worker/VM/body call.

use super::decode_token_local_app_data;
fn wide(value: &str) -> Vec<u16> {
    value.encode_utf16().chain(Some(0)).collect()
}
#[test]
fn rejects_empty_missing_nul_and_oversized_buffers() {
    assert!(decode_token_local_app_data(&[]).is_err());
    assert!(decode_token_local_app_data(&[0]).is_err());
    assert!(decode_token_local_app_data(&vec![b'x' as u16; 32768]).is_err());
    assert!(decode_token_local_app_data(&vec![0; 32769]).is_err());
}
#[test]
fn rejects_invalid_utf16_before_terminator() {
    assert!(decode_token_local_app_data(&[0xd800, 0]).is_err());
    assert!(decode_token_local_app_data(&[0xdc00, 0]).is_err());
}
#[test]
fn rejects_fixed_unresolved_placeholder_and_relative_paths() {
    for value in [
        "%LOCALAPPDATA%",
        "%localappdata%",
        "relative\\Local",
        "C:relative",
    ] {
        assert!(decode_token_local_app_data(&wide(value)).is_err());
    }
}
#[test]
fn accepts_absolute_literal_percent_and_unicode_without_filesystem_calls() {
    for value in [
        r"C:\Profiles\100%Ready\AppData\Local",
        r"C:\Profiles\%literal%\Local",
        r"C:\Profiles\研究\Local",
    ] {
        assert_eq!(decode_token_local_app_data(&wide(value)).unwrap(), value);
    }
}
#[test]
fn terminator_must_fit_inside_fixed_capacity() {
    let mut value = wide(r"C:\Local");
    value.resize(32768, 0);
    assert_eq!(decode_token_local_app_data(&value).unwrap(), r"C:\Local");
    let mut no_end = vec![b'x' as u16; 32768];
    no_end[..3].copy_from_slice(&[b'C' as u16, b':' as u16, b'\\' as u16]);
    assert!(decode_token_local_app_data(&no_end).is_err());
}
