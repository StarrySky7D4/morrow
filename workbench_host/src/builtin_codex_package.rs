//! The same first-party, pure Codex transforms are packaged on both platforms.
#[path = "../../plugins/codex_assist/src/contract.rs"]
mod contract;

use crate::Result;
use morrow_core::plugin_package::{Package, proto::TransformHandler};

pub fn build(module: &[u8]) -> Result<Package> {
    let handlers = contract::HANDLERS
        .iter()
        .map(
            |(name, input, output, max_input, max_output)| TransformHandler {
                handler: (*name).into(),
                input_type: (*input).into(),
                output_type: (*output).into(),
                max_input_bytes: *max_input,
                max_output_bytes: *max_output,
            },
        )
        .collect();
    let mut manifest =
        Package::manifest_for_transform(contract::ID, contract::VERSION, module, handlers);
    manifest.display_name = "Codex · Card assistance".into();
    Ok(Package::build(manifest, module)?)
}
