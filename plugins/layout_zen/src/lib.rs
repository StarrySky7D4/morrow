//! Pure layout provider. No content, network, filesystem or IO permissions.
use morrow_plugin_sdk::wasm;
const LAYOUT: &[u8] = include_bytes!("../layout.json");
#[unsafe(no_mangle)]
pub extern "C" fn morrow_run() -> i32 {
    let Ok(task) = wasm::read_task() else { return -1; };
    let Some(t) = task.transform() else { return -1; };
    let output = match (t.handler.as_str(), t.input_type.as_str(), t.output_type.as_str()) {
        ("layout.describe", "morrow.ui.layout.request.v1", "morrow.ui.layout.v1") if t.input.is_empty() => LAYOUT,
        _ => return -1,
    };
    if wasm::complete_output(&task, output).is_ok() { 0 } else { -1 }
}
