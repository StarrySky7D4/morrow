use morrow_core::plugin_package::{Package, catalog, proto::TransformHandler};
use serde_json::Value;

fn display_name(descriptor: &Value, id: &str) -> String {
    let zh = descriptor
        .get("name")
        .and_then(|v| v.get("zh"))
        .and_then(|v| v.as_str())
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let en = descriptor
        .get("name")
        .and_then(|v| v.get("en"))
        .and_then(|v| v.as_str())
        .map(str::trim)
        .filter(|s| !s.is_empty());
    match (zh, en) {
        (Some(z), Some(e)) => format!("{z} / {e}"),
        (Some(z), None) => z.to_string(),
        (None, Some(e)) => e.to_string(),
        (None, None) => descriptor
            .get("name")
            .and_then(|v| v.as_str())
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or(id)
            .to_string(),
    }
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args().skip(1);
    let kind = args.next().ok_or("Plugin kind (layout|effect) required")?;
    let wasm_path = args.next().ok_or("Wasm path required")?;
    let descriptor_path = args.next().ok_or("Descriptor JSON path required")?;
    let output = args.next().ok_or("Output .morrowplugin path required")?;

    let descriptor_bytes = std::fs::read(&descriptor_path)?;
    let descriptor: Value = serde_json::from_slice(&descriptor_bytes)?;
    let id = descriptor
        .get("id")
        .and_then(|v| v.as_str())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .ok_or("Descriptor JSON requires a non-empty string id")?;
    let version = descriptor
        .get("version")
        .and_then(|v| v.as_str())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .ok_or("Descriptor JSON requires a non-empty string version")?;

    let (handler, input_type, output_type) = match kind.as_str() {
        "layout" => (
            "layout.describe",
            "morrow.ui.layout.request.v1",
            "morrow.ui.layout.v1",
        ),
        "effect" => (
            "effect.describe",
            "morrow.ui.effect.request.v1",
            "morrow.ui.effect.v1",
        ),
        _ => return Err("Unsupported UI plugin kind; expected 'layout' or 'effect'".into()),
    };

    let module = std::fs::read(&wasm_path)?;
    let mut manifest = Package::manifest_for_transform(
        id,
        version,
        &module,
        vec![TransformHandler {
            handler: handler.into(),
            input_type: input_type.into(),
            output_type: output_type.into(),
            max_input_bytes: 1,
            max_output_bytes: 16384,
        }],
    );
    manifest.display_name = display_name(&descriptor, id);
    let package = Package::build(manifest, &module)?;

    let out_path = std::path::Path::new(&output);
    if out_path.exists() {
        let old = catalog::read_file(out_path)?;
        if old.manifest().package_version == package.manifest().package_version
            && old.digest() != package.digest()
        {
            return Err(
                "UI plugin bytes changed: bump version in descriptor JSON before replacing this .morrowplugin file"
                    .into(),
            );
        }
    }
    if let Some(parent) = out_path.parent()
        && !parent.as_os_str().is_empty()
    {
        std::fs::create_dir_all(parent)?;
    }
    std::fs::write(out_path, package.archive())?;
    let loaded = catalog::read_file(out_path)?;
    assert_eq!(loaded.digest(), package.digest());
    println!(
        "Packaged {id} v{version} -> {} ({} bytes)",
        out_path.display(),
        package.archive().len()
    );
    Ok(())
}
