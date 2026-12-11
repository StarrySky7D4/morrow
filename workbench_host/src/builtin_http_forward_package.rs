//! Build the first-party bounded HTTP-forward guest without granting live IO.
use crate::Result;
use morrow_core::plugin_package::{
    Package,
    io::{self, IoCapability},
};
use morrow_plugin_runtime::{Limits, Runner};

pub const PACKAGE_ID: &str = "org.example.morrow.http-forward";
pub const HANDLER: &str = "morrow.http.forward.v1";

pub fn build(module: &[u8]) -> Result<Package> {
    const MEMORY: u64 = 4 * 1024 * 1024;
    Runner::new_io_task(
        module,
        Limits {
            host_calls: 1,
            memory_bytes: MEMORY as usize,
            ..Limits::default()
        },
    )
    .map_err(|e| format!("unsupported HTTP-forward guest ABI: {e:?}"))?;
    let mut manifest = Package::manifest_for_task(PACKAGE_ID, "0.1.0", module, vec![]);
    manifest.display_name = "Experimental HTTP forward".into();
    let execution = manifest.budget.as_mut().ok_or("missing execution budget")?;
    execution.host_calls = 1;
    execution.memory_bytes = MEMORY;
    manifest.required_features.push(io::FEATURE.into());
    let mut declaration = io::declaration(
        vec![IoCapability::HttpRequest, IoCapability::CredentialUse],
        vec![HANDLER.into()],
    );
    let budget = declaration.budget.as_mut().ok_or("missing IO budget")?;
    budget.max_resources = 2;
    budget.max_jobs = 1;
    budget.max_job_bytes = 1024 * 1024;
    budget.max_bytes = 4 * 1024 * 1024;
    budget.max_duration_ms = 30_000;
    manifest.io_declaration = Some(declaration);
    Ok(Package::build(manifest, module)?)
}
