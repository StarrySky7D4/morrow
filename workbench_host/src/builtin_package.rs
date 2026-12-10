use crate::Result;
use morrow_core::plugin_package::{
    Package,
    proto::{Capability, TransformHandler},
};

/// Describe the same built-in Wasm workbench on desktop and embedded hosts.
pub fn build(module: &[u8]) -> Result<Package> {
    let handlers = [
        (
            "workbench.query.v2",
            "morrow.workbench.query.request.v2",
            "morrow.workbench.query.response.v2",
        ),
        (
            "workbench.cards.v2",
            "morrow.workbench.cards.request.v2",
            "morrow.workbench.cards.response.v2",
        ),
        (
            "workbench.tasks.v2",
            "morrow.workbench.tasks.request.v2",
            "morrow.workbench.tasks.response.v2",
        ),
        ("ui.form", "text.utf8", "morrow.ui.document.v1"),
        ("ui.edit", "morrow.ui.event.v1", "morrow.ui.document.v1"),
        (
            "capture.convert",
            "morrow.capture.request.v1",
            "morrow.capture.response.v1",
        ),
        (
            "workbench.command",
            "morrow.workbench.request.v1",
            "morrow.workbench.response.v1",
        ),
        (
            crate::STUDIO_HANDLER,
            crate::STUDIO_INPUT,
            crate::STUDIO_OUTPUT,
        ),
        (
            "studio.preferences",
            "morrow.studio.preferences.v1",
            "morrow.studio.preferences.v1",
        ),
    ]
    .into_iter()
    .map(|(handler, input_type, output_type)| TransformHandler {
        handler: handler.into(),
        input_type: input_type.into(),
        output_type: output_type.into(),
        max_input_bytes: 65536,
        max_output_bytes: 65536,
    })
    .collect();
    let mut manifest = Package::manifest_for_transform(
        "org.morrow.workbench",
        morrow_workbench_plugin::PACKAGE_VERSION,
        module,
        handlers,
    );
    manifest.requested_capabilities = vec![
        Capability::CreateContent as i32,
        Capability::EditContent as i32,
        Capability::ReadContent as i32,
    ];
    Ok(Package::build(manifest, module)?)
}
