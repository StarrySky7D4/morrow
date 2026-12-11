//! Package the real Rust HTTP-forward Wasm guest. This does not install or run it.
use morrow_core::plugin_package::MAX_MODULE_BYTES;
use morrow_workbench_host::builtin_http_forward_package::{HANDLER, PACKAGE_ID, build};
use std::{
    fs::{File, OpenOptions},
    io::{Read, Write},
};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    if args.len() != 2 {
        return Err("usage: package_http_forward RUST_GUEST_WASM NEW_OUTPUT.morrow-plugin".into());
    }
    let mut module = Vec::new();
    File::open(&args[0])?
        .take(MAX_MODULE_BYTES as u64 + 1)
        .read_to_end(&mut module)?;
    if module.len() > MAX_MODULE_BYTES {
        return Err("Wasm module exceeds package size limit".into());
    }
    let package = build(&module)?;
    // Never overwrite an existing package or a preserved compatibility artifact.
    let mut output = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&args[1])?;
    output.write_all(package.archive())?;
    output.sync_all()?;
    let digest = package
        .digest()
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect::<String>();
    println!("Created {PACKAGE_ID} ({HANDLER}); package SHA-256 {digest}");
    println!("Packaging only: no install, approval, credential read, or network request.");
    Ok(())
}
