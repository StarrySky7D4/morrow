#[path = "../../shared/plugins/codex_assist/src/contract.rs"]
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
        .map(|(name, input, output, max_input_bytes, max_output_bytes)| TransformHandler {
            handler: name.to_string(),
            input_type: input.to_string(),
            output_type: output.to_string(),
            max_input_bytes: *max_input_bytes,
            max_output_bytes: *max_output_bytes,
        })
        .collect();
    let mut manifest =
        Package::manifest_for_transform(contract::ID, contract::VERSION, &module, handlers);
    manifest.display_name = "Codex · Card assistance".into();
    let package = Package::build(manifest, &module)?;
    std::fs::write(destination, package.archive())?;
    Ok(())
}
