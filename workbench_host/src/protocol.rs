//! Private binary UI transport. The child process and all paths are selected by
//! the trusted Flutter host; plugins receive only the registered business task.
use crate::{Result, Workbench, WorkbenchState, host_capnp as wire};

#[cfg(target_os = "android")]
mod android;
mod business;
mod cards;
mod devices;
mod editor;
#[cfg(not(target_arch = "wasm32"))]
mod endpoints;
mod frame;
#[cfg(not(target_arch = "wasm32"))]
mod io;
#[cfg(not(target_arch = "wasm32"))]
mod native;
mod plugins;
mod preferences;
mod routing;
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
mod startup_rpc_fixture;

#[cfg(not(target_arch = "wasm32"))]
#[path = "blob_history_delivery_protocol.rs"]
mod blob_history_delivery;
#[cfg(not(target_arch = "wasm32"))]
#[path = "blob_plan_protocol.rs"]
mod blob_plan;
#[cfg(not(target_arch = "wasm32"))]
#[path = "blob_upload_protocol.rs"]
mod blob_upload;
#[cfg(not(target_arch = "wasm32"))]
#[path = "channel_task_protocol.rs"]
mod channel_task;
#[cfg(windows)]
#[path = "directory_task_protocol.rs"]
mod directory_task;
#[path = "file_task_protocol.rs"]
#[cfg(not(target_arch = "wasm32"))]
mod file_task;
#[cfg(windows)]
#[path = "fs_watch_protocol.rs"]
mod fs_watch;
#[cfg(windows)]
#[path = "guest_mutation_protocol.rs"]
mod guest_mutation;
#[cfg(windows)]
#[path = "mutation_task_protocol.rs"]
mod mutation_task;
#[cfg(windows)]
#[path = "oauth_protocol.rs"]
mod oauth;
#[path = "service_run_protocol.rs"]
#[cfg(not(target_arch = "wasm32"))]
mod service_run;

#[cfg(target_os = "android")]
pub use android::respond_android_preview;
pub use devices::respond_theme_package;
#[cfg(target_arch = "wasm32")]
pub use devices::{DraftDevice, respond_draft_device};
#[cfg(all(windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
#[doc(hidden)]
pub use startup_rpc_fixture::{QualifiedStartupRpcFault, respond_qualified_startup_rpc_fixture};

use frame::respond_target;
#[cfg(not(target_arch = "wasm32"))]
use frame::validate_command_frame;
#[cfg(windows)]
use io::io_error;
#[cfg(not(target_arch = "wasm32"))]
use io::io_state_reply;
#[cfg(all(test, windows))]
use routing::is_scheduler_action;

pub fn digest() -> [u8; 32] {
    crate::host_protocol_digest()
}

fn text(v: capnp::Result<capnp::text::Reader<'_>>) -> Result<String> {
    Ok(v?.to_str()?.to_owned())
}

pub fn respond(host: &mut Workbench, bytes: &[u8]) -> Result<Vec<u8>> {
    #[cfg(not(target_arch = "wasm32"))]
    {
        if bytes.starts_with(crate::agent_task_discovery::MAGIC) {
            return crate::agent_task_discovery::respond(host, bytes);
        }
        if bytes.starts_with(crate::agent_product_control::MAGIC) {
            return crate::agent_product_control::respond(host, bytes);
        }
        if bytes.starts_with(morrow_agent_catalog_admin_v1::MAGIC) {
            return crate::agent_catalog::respond(host, bytes);
        }
        respond_target(host, bytes)
    }
    #[cfg(target_arch = "wasm32")]
    {
        respond_state(&mut host.state, bytes)
    }
}

/// The original owner executes business commands while a worker holds it.
/// Scheduler commands are unavailable here, including nested HttpStart.
pub(crate) fn respond_state(host: &mut WorkbenchState, bytes: &[u8]) -> Result<Vec<u8>> {
    #[cfg(not(target_arch = "wasm32"))]
    if bytes.starts_with(crate::agent_task_discovery::MAGIC) {
        return Err("private Agent observation requires the direct native UI lane".into());
    }
    if bytes.starts_with(crate::agent_product_control::MAGIC) {
        return Err("private product session control requires the direct native UI lane".into());
    }
    #[cfg(not(target_arch = "wasm32"))]
    if bytes.starts_with(morrow_agent_catalog_admin_v1::MAGIC) {
        // Agent administration is trusted UI only, never nested guest/service business.
        return Err("agent administration requires the direct native UI lane".into());
    }
    respond_target(host, bytes)
}

pub(crate) fn is_service_run_action(action: wire::Action) -> bool {
    matches!(
        action,
        wire::Action::ServiceRunStart
            | wire::Action::ServiceRunStatus
            | wire::Action::CommandSubmit
            | wire::Action::CommandStatus
            | wire::Action::CommandRead
            | wire::Action::CommandCancel
    )
}

pub(crate) fn is_service_admin_action(action: wire::Action) -> bool {
    matches!(
        action,
        wire::Action::ServiceConfigPage
            | wire::Action::ServiceConfigSave
            | wire::Action::ServiceConfigDisable
            | wire::Action::ServiceAuthorityPage
            | wire::Action::ServiceAuthenticationIssue
            | wire::Action::ServiceAuthorityDisable
            | wire::Action::ServicePublicationSave
            | wire::Action::ServiceTlsInspect
            | wire::Action::TlsIdentityPage
            | wire::Action::TlsIdentitySave
            | wire::Action::TlsIdentityDisable
    )
}

#[cfg(all(test, windows))]
#[path = "directory_picker_tests.rs"]
mod directory_picker_tests;

#[cfg(test)]
mod editor_draft_route_tests;
#[cfg(all(test, windows, feature = "c28-qualified-startup-rpc-fault-fixture"))]
mod startup_rpc_fixture_tests;
