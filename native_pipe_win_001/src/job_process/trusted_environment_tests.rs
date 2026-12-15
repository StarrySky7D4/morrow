use super::*;
#[test]
fn guest_allowlist_stays_closed_and_host_folder_is_kernel_selected() {
    let empty = BTreeMap::new();
    let guest = child_environment(&empty, false).unwrap();
    assert_eq!(guest, vec![0, 0]);
    let host = child_environment(&empty, true).unwrap();
    let text = String::from_utf16_lossy(&host);
    assert!(text.starts_with("LOCALAPPDATA="));
    assert!(text.ends_with("\0\0"));
    let mut override_env = BTreeMap::new();
    override_env.insert("LOCALAPPDATA".into(), "C:\\untrusted-namespace".into());
    assert!(child_environment(&override_env, false).is_err());
    assert!(child_environment(&override_env, true).is_err());
    assert!(std::path::Path::new(&trusted_local_app_data().unwrap()).is_dir());
}
