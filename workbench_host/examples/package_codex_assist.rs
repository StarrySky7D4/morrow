//! Package the pure card and proposal handlers. Network access uses the existing managed transport.
use morrow_workbench_host::builtin_codex_package;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    let [module, destination] = args.as_slice() else {
        return Err("expected Wasm module and destination".into());
    };
    let module = std::fs::read(module)?;
    let package = builtin_codex_package::build(&module)?;
    morrow_plugin_runtime::Runner::new_task(&module, morrow_plugin_runtime::Limits::default())
        .map_err(|error| format!("Invalid Codex card module: {error:?}"))?;
    std::fs::write(destination, package.archive())?;
    Ok(())
}
