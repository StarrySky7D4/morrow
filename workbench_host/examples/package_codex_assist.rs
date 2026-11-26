//! Package the pure card and proposal handlers. Network access uses the existing managed transport.
#[path = "../../plugins/codex_assist/src/contract.rs"]
mod contract;
use morrow_core::plugin_package::{Package, proto::TransformHandler};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    let [module, destination] = args.as_slice() else {
        return Err("expected Wasm module and destination".into());
    };
    let module = std::fs::read(module)?;
    let handlers = contract::HANDLERS
        .iter()
        .map(|(name, i, o, mi, mo)| TransformHandler {
            handler: name.to_string(),
            input_type: i.to_string(),
            output_type: o.to_string(),
            max_input_bytes: *mi,
            max_output_bytes: *mo,
        })
        .collect();
    let mut manifest =
        Package::manifest_for_transform(contract::ID, contract::VERSION, &module, handlers);
    manifest.display_name = "Codex · Card assistance".into();
    let package = Package::build(manifest, &module)?;
    morrow_plugin_runtime::Runner::new_task(&module, morrow_plugin_runtime::Limits::default())
        .map_err(|error| format!("Invalid Codex card module: {error:?}"))?;
    std::fs::write(destination, package.archive())?;
    Ok(())
}
