use morrow_core::plugin_package::catalog;
fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args().skip(1);
    let module = std::fs::read(args.next().ok_or("module")?)?;
    let destination = args.next().ok_or("archive")?;
    let package = morrow_workbench_host::builtin_package::build(&module)?;
    if std::path::Path::new(&destination).is_file() {
        let previous = catalog::read_file(std::path::Path::new(&destination))?;
        if previous.manifest().package_version == package.manifest().package_version
            && previous.digest() != package.digest()
        {
            return Err("Bundled guest bytes changed without a package version bump; update plugins/workbench/Cargo.toml before packaging".into());
        }
    }
    std::fs::write(&destination, package.archive())?;
    let loaded = catalog::read_file(std::path::Path::new(&destination))?;
    assert_eq!(loaded.digest(), package.digest());
    println!("Bundled immutable Rust workbench package verified");
    Ok(())
}
