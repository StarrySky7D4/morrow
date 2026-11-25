//! Read-only compiled host profile discovery. This never opens an owner,
//! database or guest, and is neither an authorization nor a package preflight.
use morrow_core::{
    changes_metadata, channel, dependency_call, io, mutation, plugin_package, runtime, service,
    service_resources, task, ui,
};
use serde_json::{Value, json};

fn digest(bytes: [u8; 32]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

// Optional discovery metadata has its own version. The schema-1 base/channel
// profiles and legacy extension status remain unchanged for old consumers.
fn extension_profile(id: &str, contract: &str, version: u16, sha256: [u8; 32]) -> Value {
    let mut value = json!({
        "id": id,
        "status": "experimental",
        "guest_abi_version": 2,
        "package_schema_version": 1,
        "contracts": {
            "runtime": {"version": runtime::PROTOCOL_VERSION, "sha256": digest(runtime::runtime_digest())},
            "task": {"version": task::VERSION, "sha256": digest(task::schema_digest())}
        },
        "required_features": [],
        "optional_features": [],
        "declaration_versions": {},
        "hard_byte_limits": {},
        "count_limits": {},
        "duration_limits_ms": {},
        "implemented_operations": [],
        "unsupported_operations": [],
        "explicit_trusted_routes": [],
        "host_prerequisites": [],
        "production_public_binding_available": false,
        "qualification": "not_established_by_discovery",
        "combined_dependency_import": false,
        "combined_channel_import": false
    });
    value["contracts"][contract] = json!({"version": version, "sha256": digest(sha256)});
    value
}

fn operations(names: &[&str], route: &str, windows_only: bool) -> Vec<Value> {
    names.iter().map(|name| json!({
        "name": name,
        "route": route,
        "implementation_compiled": !cfg!(target_arch = "wasm32") && (!windows_only || cfg!(windows)),
        "platform_requirement": if windows_only { "windows" } else { "native" }
    })).collect()
}

fn io_profile() -> Value {
    use declaration::IoCapability;
    use plugin_package::io as declaration;
    let mut value = extension_profile("morrow.io.v1", "io", io::VERSION, io::schema_digest());
    value["required_features"] = json!([declaration::FEATURE]);
    value["declaration_versions"] = json!({"io": declaration::DECLARATION_VERSION});
    // Recognition of an enum declaration is deliberately separate from dispatch.
    value["declared_capabilities"] = json!(
        [
            ("FileRead", IoCapability::FileRead),
            ("FileList", IoCapability::FileList),
            ("FileCreate", IoCapability::FileCreate),
            ("FileReplace", IoCapability::FileReplace),
            ("FileDelete", IoCapability::FileDelete),
            ("HttpRequest", IoCapability::HttpRequest),
            ("HttpListen", IoCapability::HttpListen),
            ("HttpPublish", IoCapability::HttpPublish),
            ("CredentialUse", IoCapability::CredentialUse),
            ("WebSocketConnect", IoCapability::WebSocketConnect)
        ]
        .map(|(name, capability)| json!({"name": name, "number": capability.number()}))
    );
    value["hard_byte_limits"] = json!({
        "io_frame": io::MAX_FRAME_BYTES, "io_payload": io::MAX_PAYLOAD_BYTES,
        "method": io::MAX_METHOD_BYTES, "relative_target": io::MAX_TARGET_BYTES,
        "header_name": io::MAX_HEADER_NAME_BYTES, "header_value": io::MAX_HEADER_VALUE_BYTES,
        "headers": io::MAX_HEADER_BYTES, "credential_reference": io::MAX_CREDENTIAL_BYTES,
        "operation_id": io::MAX_OPERATION_BYTES, "operation_response": io::MAX_OPERATION_RESPONSE_BYTES,
        "endpoint_reference": io::MAX_ENDPOINT_BYTES,
        "declared_total": declaration::MAX_BYTES, "declared_job": declaration::MAX_JOB_BYTES
    });
    value["count_limits"] = json!({"headers": io::MAX_HEADERS, "declared_capabilities": declaration::MAX_CAPABILITIES,
        "declared_handlers": declaration::MAX_HANDLERS, "declared_resources": declaration::MAX_RESOURCES,
        "declared_concurrent_jobs": declaration::MAX_JOBS});
    value["duration_limits_ms"] = json!({"declared_io": declaration::MAX_DURATION_MS, "http_submission": io::MAX_SUBMIT_DEADLINE_MS});
    let mut implemented = operations(&["Read", "Finish", "Cancel"], "managed_file_broker", false);
    implemented.extend(operations(&["SubmitHttp"], "managed_http_broker", false));
    implemented.extend(operations(
        &["QueryOperation"],
        "managed_operation_history",
        false,
    ));
    value["implemented_operations"] = json!(implemented);
    value["unsupported_operations"] = json!([
        "SubmitFileRead",
        "SubmitFileList",
        "SubmitFileCreate",
        "SubmitFileReplace",
        "SubmitFileDelete",
        "SubmitHttpListen",
        "SubmitHttpPublish",
        "SubmitHttpUnpublish",
        "SubmitWebSocketConnect",
        "SubmitServiceAccept",
        "SubmitServiceReply",
        "Poll",
        "Write"
    ]);
    value["explicit_trusted_routes"] = json!([
        "FileBroker::grant_file/grant_open_file",
        "IoWorker::submit_brokered",
        "IoWorker::submit_operation_history",
        "Workbench::start_file/start_selected_file",
        "Workbench::start_http"
    ]);
    value["host_prerequisites"] = json!([
        "ABI2 IO package and separate IO handler; Runner::new_io_task; current managed instance and IoBinding",
        "File Read/Finish/Cancel need a host-selected immutable spool and exact live resource reference",
        "SubmitHttp needs approved endpoint/method/credential references and a trusted broker with durable dispatch",
        "Workbench routes require the original protected Storage owner; compiled native code alone is insufficient"
    ]);
    value["operation_history"] = json!({
        "capability": "HttpRequest", "single_exact_operation": true, "fresh_grant_required": true,
        "status_only": true, "body_available": false, "dispatch_authority": false,
        "automatic_replay": false, "general_recovery": false,
        "raw_or_brokered_query_route": false
    });
    value
}

fn service_profile() -> Value {
    use plugin_package::io as declaration;
    let mut value = extension_profile(
        "morrow.service.v1",
        "service",
        service::VERSION,
        service::schema_digest(),
    );
    value["contracts"]["io"] =
        json!({"version": io::VERSION, "sha256": digest(io::schema_digest())});
    value["required_features"] = json!([declaration::FEATURE]);
    value["optional_features"] = json!([
        declaration::SERVICE_RUN_FEATURE,
        declaration::SERVICE_RUN_BUDGET_FEATURE
    ]);
    value["declaration_versions"] = json!({"io": declaration::DECLARATION_VERSION,
        "service_run": declaration::SERVICE_RUN_VERSION, "service_run_budget": declaration::SERVICE_RUN_BUDGET_VERSION});
    value["hard_byte_limits"] = json!({"service_frame": service::MAX_FRAME_BYTES, "service_body": service::MAX_BODY_BYTES,
        "headers": service::MAX_HEADER_BYTES, "declared_job": declaration::MAX_JOB_BYTES, "declared_total": declaration::MAX_BYTES});
    value["count_limits"] = json!({"headers": service::MAX_HEADERS, "declared_concurrent_jobs": declaration::MAX_JOBS,
        "service_run_cumulative_jobs": declaration::MAX_SERVICE_RUN_JOBS});
    value["duration_limits_ms"] = json!({"request": declaration::MAX_DURATION_MS, "service_run": declaration::MAX_SERVICE_RUN_DURATION_MS});
    value["implemented_operations"] = json!(operations(
        &["Invocation", "Reply"],
        "managed_service_worker",
        false
    ));
    value["unsupported_operations"] = json!([
        "GuestListen",
        "GuestPublish",
        "UnlimitedServiceRun",
        "AsyncDependencyComposition"
    ]);
    value["explicit_trusted_routes"] = json!([
        "IoWorker::submit_service/submit_service_durable/submit_service_content",
        "Workbench::start_service"
    ]);
    value["host_prerequisites"] = json!([
        "IO declaration pins service digest and HttpPublish; finite service-run also requires HttpListen",
        "Independent ServiceGrant and ListenerGrant; trusted authentication and original managed IO owner",
        "Invocation/Reply are fixed service task frames, not IO SubmitServiceAccept/SubmitServiceReply",
        "Content commands require separately authorized ServiceContentPolicy; outbound IO requires separate endpoint grants",
        "Run lifetime and cumulative budget do not extend per-request IO deadlines; no unlimited daemon",
        "Workbench::start_service requires both service-run-v1 and service-run-budget-v1 via bind_budgeted_service_run",
        "Workbench requires protected Storage; protected TLS additionally requires its platform identity backend"
    ]);
    value
}

fn service_resources_profile() -> Value {
    let mut value = extension_profile(
        "morrow.service-resources.v1",
        "service_resources",
        service_resources::VERSION,
        service_resources::schema_digest(),
    );
    value["contracts"]["io"] =
        json!({"version": io::VERSION, "sha256": digest(io::schema_digest())});
    value["contracts"]["service"] =
        json!({"version": service::VERSION, "sha256": digest(service::schema_digest())});
    value["required_features"] = json!([plugin_package::io::FEATURE, service_resources::FEATURE]);
    value["hard_byte_limits"] = json!({"directory_frame": service_resources::MAX_FRAME_BYTES});
    value["count_limits"] = json!({"endpoints": service_resources::MAX_ENDPOINTS});
    value["implemented_operations"] = json!(operations(
        &["Directory"],
        "host_injected_service_header",
        false
    ));
    value["unsupported_operations"] = json!([
        "GuestEndpointDiscovery",
        "CredentialDisclosure",
        "GrantFromMetadata"
    ]);
    value["explicit_trusted_routes"] = json!([
        "SelectedService::resolve/approve/approve_windows",
        "PreparedService::attach",
        "ServiceHost::new_owned_with_resources",
        "Workbench::start_service_with_outbound"
    ]);
    value["header"] = json!(service_resources::HEADER);
    value["host_prerequisites"] = json!([
        "Explicit service-resources-v1 opt-in plus HttpRequest/HttpPublish declaration and exact service digest",
        "Host-selected endpoint directory is injected into the service invocation as a canonical lowercase-hex header",
        "Opaque endpoint/credential references and scope digest are metadata; original live broker reauthorizes every use",
        "No additional guest import; metadata never discovers or authorizes arbitrary endpoints"
    ]);
    value
}

fn mutation_profile() -> Value {
    let mut value = extension_profile(
        "morrow.mutation.v1",
        "mutation",
        mutation::VERSION,
        mutation::schema_digest(),
    );
    value["contracts"]["io"] =
        json!({"version": io::VERSION, "sha256": digest(io::schema_digest())});
    value["required_features"] = json!([
        plugin_package::io::FEATURE,
        plugin_package::MUTATION_FEATURE
    ]);
    value["optional_features"] = json!([plugin_package::MUTATION_BUDGET_FEATURE]);
    value["hard_byte_limits"] = json!({"mutation_frame": mutation::MAX_FRAME_BYTES, "chunk": mutation::MAX_CHUNK_BYTES,
        "content": mutation::MAX_CONTENT_BYTES, "operation_id": mutation::MAX_OPERATION_BYTES,
        "extended_job": plugin_package::MAX_MUTATION_JOB_BYTES, "extended_total": plugin_package::MAX_MUTATION_BYTES});
    value["duration_limits_ms"] = json!({"mutation_deadline": mutation::MAX_DEADLINE_MS});
    value["implemented_operations"] = json!(operations(
        &[
            "PrepareCreate",
            "PrepareDelete",
            "Chunk",
            "Commit",
            "Execute",
            "Query",
            "CancelPlan",
            "Release"
        ],
        "managed_mutation_worker",
        true
    ));
    value["unsupported_operations"] = json!([
        "ConditionalReplace",
        "GeneralFilesystem",
        "NonWindowsMutationWorker"
    ]);
    // Earlier SDK readers require the exact schema-1 operation and IO capability lists.
    value["selected_target_rename"] = json!({
        "operation": "PrepareRename",
        "required_io_capability": "file-rename",
        "capability_number": plugin_package::io::IoCapability::FileRename as i32,
        "wire_sha256": digest(mutation::rename_schema_digest()),
        "platform_requirement": "windows",
        "implementation_compiled": cfg!(windows),
        "same_directory_only": true,
        "replace_existing": false,
        "requires_execution_approval": true
    });
    value["selected_target_replacement"] = json!({
        "operation": "PrepareReplace",
        "required_io_capability": "file-replace",
        "platform_requirement": "windows",
        "implementation_compiled": cfg!(windows),
        "requires_native_transaction": true,
        "requires_execution_approval": true
    });
    value["explicit_trusted_routes"] = json!([
        "IoWorker::submit_mutation_guest_frame",
        "Workbench::start_selected_mutation",
        "Workbench::submit_mutation"
    ]);
    value["host_prerequisites"] = json!([
        "ABI2 IO declaration with the requested file capability, exact mutation digest and Runner::new_mutation_task",
        "Windows managed mutation owner, current IoBinding and opaque selected-target lease; no guest path authority",
        "Current reviewed plan/content and explicit execution approval; Query does not restore execution authority",
        "mutation-budget-v1 is opt-in and mutation-only; no service/dependency combination or implicit larger budget",
        "The schema-1 operation lists describe the original Create/Delete profile. For replacement of a selected file, consult selected_target_replacement and check the target filesystem."
    ]);
    value
}

// This independently versioned optional payload detail preserves the original
// channel envelope and the four existing extension-discovery records. It describes
// static package preparation and a native library adapter, never a product route.
fn channel_payload_discovery() -> Value {
    json!({
        "schema_version": 1,
        "status": "compiled_metadata_only",
        "authority": "none",
        "package_preflight_required": true,
        "profiles": [{
            "id": "morrow.changes-metadata.v1",
            "status": "experimental",
            "required_features": [channel::FEATURE, changes_metadata::FEATURE],
            "payload_contract": {
                "version": changes_metadata::VERSION,
                "sha256": digest(changes_metadata::profile_digest())
            },
            "wire_limits": {
                "header_bytes": changes_metadata::HEADER_BYTES,
                "payload_bytes": changes_metadata::MAX_PAYLOAD_BYTES,
                "card_id_bytes": 256, "operation_id_bytes": 256, "cursor_bytes": 32
            },
            "count_limits": {"cards": changes_metadata::MAX_CARDS},
            "channel_kind": "Events",
            "duplex": false,
            "finite_window": true,
            "metadata_only": true,
            "runtime_static_preparation_supported": true,
            "native_source_required": true,
            "native_source_adapter_compiled": cfg!(not(target_arch = "wasm32")),
            "native_prerequisites": ["managed_channel_broker", "fresh_receiver_specific_changes_approval", "exact_package_binding", "live_store_binding"],
            "workbench_routes": [],
            "production_public_binding_available": false,
            "automatic_run_available": false,
            "qualification": "not_established_by_discovery"
        }]
    })
}


// Separate opt-in metadata; the original four extension records remain unchanged.
fn directory_request_discovery() -> Value {
    use morrow_fs_directory_request_v1 as directory;
    let mut profile = extension_profile(
        "morrow.fs-directory-request.v1", "directory_request", directory::VERSION,
        directory::schema_digest(),
    );
    profile["contracts"]["io"] = json!({"version": io::VERSION, "sha256": digest(io::schema_digest())});
    profile["contracts"]["directory_page"] = json!({"version": 1, "sha256": digest(directory::page_schema_digest())});
    profile["required_features"] = json!([plugin_package::io::FEATURE, plugin_package::DIRECTORY_REQUEST_FEATURE]);
    profile["declaration_versions"] = json!({"io": plugin_package::io::DECLARATION_VERSION});
    profile["import"] = json!({"module": "morrow_fs_directory_v1", "name": "call", "parameters": ["i32", "i32", "i32", "i32"], "result": "i32"});
    profile["hard_byte_limits"] = json!({
        "request": directory::MAX_REQUEST_BYTES, "response": directory::MAX_RESPONSE_BYTES,
        "page": directory::MAX_PAGE_BYTES, "nomination_ref": 32, "nonce": 32,
        "selection_epoch": 32, "entry_id": 32,
    });
    profile["count_limits"] = json!({"resident_observations": 8});
    profile["implemented_operations"] = json!(operations(
        &["Open", "Next", "Finish", "Cancel"], "managed_directory_owner", true,
    ));
    profile["unsupported_operations"] = json!([
        "GuestCapture", "GuestPath", "ReadFileContents", "Watch", "Rename", "Delete",
        "ConditionalReplace", "DurableReopen", "NonWindowsDirectoryOwner",
    ]);
    profile["runtime_static_preparation_supported"] = json!(true);
    profile["native_source_adapter_compiled"] = json!(cfg!(windows));
    profile["workbench_routes"] = json!([]);
    profile["explicit_trusted_routes"] = json!(["IoWorker::submit_directory_guest_frame"]);
    profile["automatic_run_available"] = json!(false);
    profile["selection_scope"] = json!({
        "host_nominated_precaptured_selection": true, "live_file_list_binding_required": true,
        "guest_paths": false, "os_handles": false, "guest_capture": false,
        "directory_session_serial": false, "new_grants": false, "automatic_replay": false,
        "native_picker_attestation": false, "ancestors_above_anchor_attested": false,
        "atomic_filesystem_snapshot": false, "finish_cancel_proves_join": false,
    });
    profile["helper_profile"] = json!({
        "version": 1, "request_schema_sha256": digest(directory::schema_digest()),
        "response_original_request_sha256": true, "one_pending_call": true,
        "automatic_retry": false, "authority": "none",
        "input": "original_open_request_wire", "completion": "exact_last_directory_response_wire",
        "standard_typed_task_helpers": false, "task_read_input_capacity": morrow_plugin_runtime::MAX_TASK_BYTES,
    });
    profile["host_prerequisites"] = json!([
        "ABI2 package with io-v1 and fs-directory-request-v1; FileList-only declaration; one fixed directory import",
        "Original managed instance, owner, IoBinding and a live host-approved already captured selection; no guest path or capture",
        "Original clock, cumulative budget, cancellation, resource retirement and actual worker join; discovery creates no grant",
    ]);
    json!({"schema_version": 1, "status": "compiled_metadata_only", "authority": "none",
        "package_preflight_required": true, "profiles": [profile]})
}

// Optional agent metadata describes existing independent contracts and ceilings.
// It never constructs a host, opens an owner or enables a dispatch route.
fn agent_discovery() -> Value {
    json!({
        "schema_version": 1,
        "status": "compiled_metadata_only",
        "authority": "none",
        "package_preflight_required": true,
        "host_platform_requirement": "windows",
        "host_support_compiled": cfg!(target_os = "windows"),
        "policy": "Contract identity and ceilings only; base package preflight does not validate the agent wrapper. Original owner, exact wrapper review and current separate admissions remain required. Discovery grants nothing and establishes no frozen, platform or product qualification.",
        "profiles": agent_profiles()
    })
}

#[cfg(target_os = "windows")]
fn agent_profiles() -> Vec<Value> {
    use morrow_agent_process_control_v1 as process;
    use morrow_agent_session_exec_v1_r2 as session;
    use morrow_agent_session_process_v1_host as host;
    let mut session_profile = json!({
        "id": session::PROFILE,
        "status": "experimental",
        "contracts": {"session_exec": {
            "version": session::VERSION, "revision": session::REVISION,
            "sha256": digest(session::schema_digest())
        }},
        "import": {"module": "morrow_agent_session_exec_v1", "name": "call"},
        "hard_byte_limits": {"session_frame": session::MAX_FRAME_BYTES, "session_body": session::MAX_BODY_BYTES},
        "workbench_routes": [],
        "production_public_binding_available": false,
        "automatic_run_available": false,
        "frozen_original_profile": false,
        "qualification": "not_established_by_discovery"
    });
    // The combined host forwards these two contracts; it has no substitute schema.
    let mut process_profile = session_profile.clone();
    process_profile["id"] = json!("agent-session-process-v1");
    process_profile["host_crate"] = json!("morrow-agent-session-process-v1-host");
    process_profile["contracts"]["process_control"] = json!({
        "version": process::VERSION, "sha256": digest(process::schema_digest())
    });
    process_profile["import"] = json!({"module": "morrow_agent_session_process_v1", "name": "call"});
    process_profile["hard_byte_limits"]["process_frame"] = json!(process::MAX_FRAME_BYTES);
    process_profile["hard_byte_limits"]["process_body"] = json!(process::MAX_BODY_BYTES);
    for profile in [&mut session_profile, &mut process_profile] {
        profile["hard_byte_limits"]["wrapper_archive"] = json!(host::MAX_ARCHIVE_BYTES);
        profile["host_prerequisites"] = json!([
            "Original protected owner, registry-selected base and live Manager/Core connection",
            "Exact complete immutable wrapper review, finite session scope and execution domain",
            "Current independent session admission; process control additionally requires the original execution admission and provider binding",
            "Cancellation, revocation and Unknown receipts remain authoritative; discovery creates no approval or replay permission"
        ]);
    }
    vec![session_profile, process_profile]
}

#[cfg(not(target_os = "windows"))]
fn agent_profiles() -> Vec<Value> {
    Vec::new()
}

fn extension_discovery() -> Value {
    json!({
        "schema_version": 1,
        "status": "compiled_metadata_only",
        "authority": "none",
        "package_preflight_required": true,
        "current_host_requirements": {
            "protected_owner_backend_compiled": cfg!(windows),
            "stored_http_credentials_compiled": cfg!(windows),
            "protected_tls_identity_compiled": cfg!(windows)
        },
        "policy": "Exported ceilings and extension-specific features, not a complete Manifest recipe. Package/current grants may be stricter. Compiled routes are not live grants or platform/product qualification.",
        "profiles": [io_profile(), service_profile(), service_resources_profile(), mutation_profile()]
    })
}

// Optional metadata for independently versioned observation and upload profiles.
// These records do not widen the legacy extension list or grant a live operation.
fn observation_and_upload_discovery() -> Value {
    use morrow_blob_transfer_v1 as transfer;
    use morrow_blob_upload_proposal_v1 as proposal;
    use morrow_blob_upload_request_v1 as upload;
    use plugin_package::{blob_upload, blob_upload_proposal, fs_watch};

    let mut watch = extension_profile(
        "morrow.fs-watch.v1",
        "fs_watch",
        1,
        fs_watch::frame_schema_digest(),
    );
    watch["required_features"] = json!([plugin_package::io::FEATURE, fs_watch::FEATURE]);
    watch["declaration_versions"] =
        json!({"io": plugin_package::io::DECLARATION_VERSION, "fs_watch": 1});
    watch["contracts"]["io"] =
        json!({"version": io::VERSION, "sha256": digest(io::schema_digest())});
    watch["guest_imports"] = json!([
        {"module": "morrow_task_v1", "name": "read_input"},
        {"module": "morrow_task_v1", "name": "complete"},
    ]);
    watch["hard_byte_limits"] = json!({"declared_window_wire": fs_watch::MAX_WIRE_BYTES});
    watch["count_limits"] = json!({"declared_window_frames": fs_watch::MAX_FRAMES});
    watch["duration_limits_ms"] = json!({"declared_window": fs_watch::MAX_WINDOW_MS});
    watch["runtime_static_preparation_supported"] = json!(true);
    watch["native_source_adapter_compiled"] = json!(cfg!(windows));
    watch["explicit_trusted_routes"] = json!(["WatchWorker::spawn_owned"]);
    watch["private_workbench_routes"] = json!({
        "compiled": cfg!(windows), "actions": ["FsWatchStart", "FsWatchStatus", "FsWatchRead"],
    });
    watch["observation_scope"] = json!({
        "file_list_only_declaration": true, "fresh_original_window_approval_required": true,
        "host_nominated_directory": true, "native_confirmation_required": true,
        "guest_input": "original_capnp_observation_frame",
        "guest_completion": "exact_original_frame_echo_acknowledges_delivery_only",
        "guest_paths": false, "guest_core_or_io_imports": false,
        "automatic_replay": false, "ack_proves_native_retirement": false,
        "atomic_filesystem_snapshot": false,
    });
    watch["unsupported_operations"] = json!([
        "GuestCapture",
        "ReadFileContents",
        "RenameFiles",
        "WriteFiles",
        "DurableReopen",
        "NonWindowsNativeObservation",
    ]);
    watch["host_prerequisites"] = json!([
        "Exact enabled package, registry revision, original Manager and live IoBinding",
        "Separate watch approval and native directory confirmation; FileList permission alone is insufficient",
        "Finite cumulative budget, cancellation, native retirement and original worker join remain independent",
    ]);

    let mut request = extension_profile(
        upload::PROFILE,
        "blob_upload_request",
        upload::VERSION,
        upload::SCHEMA_DIGEST,
    );
    request["contracts"]["blob_transfer"] =
        json!({"version": transfer::VERSION, "sha256": digest(transfer::SCHEMA_DIGEST)});
    request["required_features"] = json!([
        plugin_package::TRANSFORM_HANDLERS_FEATURE,
        blob_upload::FEATURE
    ]);
    request["optional_features"] = json!([blob_upload_proposal::FEATURE]);
    request["declaration_versions"] = json!({"blob_upload": 1});
    request["import"] = json!({"module": "morrow_blob_upload_v1", "name": "call", "parameters": ["i32", "i32", "i32", "i32"], "result": "i32"});
    request["hard_byte_limits"] = json!({
        "request": upload::MAX_REQUEST_BYTES, "response": upload::MAX_RESPONSE_BYTES,
        "embedded_frame": upload::MAX_EMBEDDED_FRAME_BYTES,
        "embedded_receipt": upload::MAX_EMBEDDED_RECEIPT_BYTES,
        "object": blob_upload::MAX_OBJECT_BYTES, "declared_task_wire": blob_upload::MAX_WIRE_BYTES,
    });
    request["count_limits"] = json!({"declared_task_calls": blob_upload::MAX_CALLS});
    request["implemented_operations"] = json!(operations(
        &["Open", "Push", "Inspect", "Release"],
        "original_upload_worker",
        false,
    ));
    request["runtime_static_preparation_supported"] = json!(true);
    request["native_source_adapter_compiled"] = json!(true);
    request["explicit_trusted_routes"] = json!(["UploadWorker::spawn_owned"]);
    request["private_workbench_routes"] = json!({
        "compiled": true, "actions": ["BlobUploadStart", "BlobUploadStatus", "BlobUploadRead"],
    });
    request["operation_scope"] = json!({
        "same_original_store_and_receiver": true, "host_nomination_required": true,
        "fresh_exact_operation_approval_required": true, "cumulative_budgets": true,
        "chunk_receipt_proves_persistence": false, "receipt_proves_worker_join": false,
        "receipt_proves_business_commit": false, "automatic_replay": false,
    });
    request["unsupported_operations"] = json!([
        "GuestPath",
        "UnboundUpload",
        "CombinedIoImport",
        "CombinedChannelImport",
        "CombinedDependencyImport",
        "AutomaticRetry",
    ]);
    request["host_prerequisites"] = json!([
        "Exact original package, handler, Store and receiver with a live one-use upload approval",
        "Package ceilings intersect host fuel, call, wire, native-work and lifetime limits",
        "Chunk receipt, persistence, original worker join and business acknowledgement are separate evidence",
    ]);

    let mut plan = extension_profile(
        proposal::PROFILE,
        "blob_upload_proposal",
        proposal::VERSION,
        proposal::SCHEMA_DIGEST,
    );
    plan["contracts"]["blob_transfer"] = request["contracts"]["blob_transfer"].clone();
    plan["required_features"] = json!([
        plugin_package::TRANSFORM_HANDLERS_FEATURE,
        blob_upload::FEATURE,
        blob_upload_proposal::FEATURE,
    ]);
    plan["declaration_versions"] = json!({"blob_upload": 1, "blob_upload_proposal": 1});
    plan["hard_byte_limits"] = json!({
        "planner_input": proposal::MAX_PRODUCER_INPUT_BYTES, "proposal": proposal::MAX_PROPOSAL_BYTES,
        "bound_upload_input": proposal::MAX_BOUND_INPUT_BYTES, "label": proposal::MAX_LABEL_BYTES,
        "object": proposal::MAX_OBJECT_BYTES,
    });
    plan["type_ids"] = json!({"proposal_output": proposal::OUTPUT_TYPE, "upload_input": proposal::BOUND_INPUT_TYPE});
    plan["runtime_static_preparation_supported"] = json!(true);
    plan["planning_scope"] = json!({
        "same_package_handler_mapping_required": true, "pure_metadata": true,
        "untrusted_label": true, "proposal_grants_upload": false,
        "live_store_or_upload_approval_in_planner": false,
        "fresh_host_review_and_approval_before_upload": true, "automatic_replay": false,
    });
    plan["private_workbench_routes"] = json!({
        "compiled": true, "methods": ["start_blob_upload_plan", "read_blob_upload_plan", "approve_blob_upload_plan"],
    });
    plan["host_prerequisites"] = json!([
        "A declared proposal handler maps to one upload handler in the same exact package",
        "Pure planning executes without Store or live upload authority",
        "The original host retains the plan for a separate explicit review and one upload approval",
    ]);

    json!({
        "schema_version": 1, "status": "compiled_metadata_only", "authority": "none",
        "package_preflight_required": true, "profiles": [watch, request, plan],
    })
}

pub fn descriptor() -> Value {
    let defaults = morrow_plugin_runtime::Limits::default();
    json!({
        "schema_version": 1,
        "host_version": env!("CARGO_PKG_VERSION"),
        "platform": {"os": std::env::consts::OS, "arch": std::env::consts::ARCH},
        "backend": "wasmi",
        "authority": "none",
        "profiles": [{
            "id": "morrow.guest-task.v3",
            "status": "candidate",
            "guest_abi_version": 2,
            "package_schema_version": 1,
            "contracts": {
                "runtime": {"version": runtime::PROTOCOL_VERSION, "sha256": digest(runtime::runtime_digest())},
                "content": {"sha256": digest(runtime::content_digest())},
                "task": {"version": task::VERSION, "sha256": digest(task::schema_digest())},
                "ui": {"version": ui::VERSION, "sha256": digest(ui::schema_digest())},
                "dependency_call": {"version": dependency_call::VERSION, "sha256": digest(dependency_call::schema_digest())}
            },
            "runtime_task_modes": ["content", "transform"],
            "workbench_routes": if cfg!(windows) { json!(["external_transform", "external_ui", "external_content"]) } else { json!(["external_transform", "external_ui"]) },
            "workbench_constraints": {"content_task": cfg!(windows), "dependency_calls": false, "required_dependencies": false},
            "runtime_route_constraints": "Windows external content requires current catalog approval and a separate confirmation for each card and operation. Dependency calls require the managed dependency router.",
            "runtime_supported_required_features": [plugin_package::TRANSFORM_HANDLERS_FEATURE, plugin_package::DEPENDENCIES_FEATURE, plugin_package::DEPENDENCY_CALLS_FEATURE],
            "hard_byte_limits": {"module": morrow_plugin_runtime::MAX_MODULE_BYTES, "message": runtime::MAX_MESSAGE_BYTES, "task_frame": task::MAX_TASK_BYTES, "task_value": task::MAX_VALUE_BYTES, "failure_text": task::MAX_FAILURE_MESSAGE_BYTES, "ui_frame": ui::MAX_BYTES, "dependency_frame": dependency_call::MAX_FRAME_BYTES, "dependency_value": dependency_call::MAX_PAYLOAD_BYTES},
            "runtime_defaults": {"fuel": defaults.fuel, "memory_bytes": defaults.memory_bytes, "host_calls": defaults.host_calls},
            "policy": "Package budgets and current host grants may be stricter; discovery grants nothing.",
            "task_lifecycle": "one fixed input and one correlated completion; failure, cancellation and teardown do not prove rollback"
        }, {
            "id": "morrow.channel.v1",
            "status": "experimental",
            "guest_abi_version": 2,
            "package_schema_version": 1,
            "contracts": {
                "runtime": {"version": runtime::PROTOCOL_VERSION, "sha256": digest(runtime::runtime_digest())},
                "task": {"version": task::VERSION, "sha256": digest(task::schema_digest())},
                "channel": {"version": channel::VERSION, "sha256": digest(channel::schema_digest())}
            },
            "runtime_task_modes": ["transform"],
            "workbench_routes": [],
            "workbench_constraints": {"content_task": false, "dependency_calls": false, "required_dependencies": false, "channel_binding": false},
            "runtime_route_constraints": "Requires the managed channel broker and an explicit trusted host source; an unbound import or Workbench external task is refused. Local sources grant no network, file, credential or process authority.",
            "runtime_supported_required_features": [plugin_package::TRANSFORM_HANDLERS_FEATURE, channel::FEATURE],
            "hard_byte_limits": {"module": morrow_plugin_runtime::MAX_MODULE_BYTES, "task_frame": task::MAX_TASK_BYTES, "task_value": task::MAX_VALUE_BYTES, "channel_frame": channel::MAX_WIRE_BYTES, "channel_payload": channel::MAX_PAYLOAD_BYTES, "channel_cursor": channel::MAX_CURSOR_BYTES},
            "runtime_defaults": {"fuel": defaults.fuel, "memory_bytes": defaults.memory_bytes, "host_calls": defaults.host_calls},
            "channel_scope": {"trusted_local_sources": true, "managed_binding_required": true, "workbench_binding": false, "network_backend": false, "cloud_account": false, "automatic_replay": false},
            "native_binding_implementation": crate::channel_binding::implementation_descriptor(),
            "payload_discovery": channel_payload_discovery(),
            "reviewed_card_history": {
                "version": 1, "windows_workbench_compiled": cfg!(windows),
                "handler": "changes.metadata", "max_reviewed_cards": 32, "max_records_per_page": 64,
                "bookmark_bytes": 73, "receipt": "epoch_sequence_metadata_sha256",
                "retained_ack_epochs_per_selection": 2, "durable_compare_and_swap": true,
                "readonly_checkpoint_review": "original_ack_and_reviewed_card_availability",
                "finite_wait_for_one_page": "reviewed_cards_and_guest_share_original_deadline",
                "workbench_cursor_watch": "one_hour_readonly_on_original_selection",
                "fresh_approval_per_page": true, "grants_card_content": false
            },
            "policy": "Finite package ceilings intersect the current host grant and original instance control; discovery grants nothing.",
            "task_lifecycle": "Multiple bounded frames within one fixed task; ACK, send acceptance, terminal cause and actual producer join are distinct. Unknown is not replayed."
        }],
        "experimental_extensions": {"status": "recognized_experimental_not_fully_discovered", "feature_names": [plugin_package::io::FEATURE, plugin_package::io::SERVICE_RUN_FEATURE, plugin_package::io::SERVICE_RUN_BUDGET_FEATURE, morrow_core::service_resources::FEATURE, plugin_package::MUTATION_FEATURE, plugin_package::MUTATION_BUDGET_FEATURE], "discovery": extension_discovery(), "directory_request_discovery": directory_request_discovery(), "agent_discovery": agent_discovery(), "observation_and_upload_discovery": observation_and_upload_discovery()},
        "unsupported_requirements": ["workbench_public_channel_binding", "network_sse_websocket_backend", "cloud_account_change_subscription", "arbitrary_os_access", "untrusted_native_library", "multi_version_schema_fallback"],
        "legacy_abi1": {"runtime_route_exists": true, "frozen_original_profile": false},
        "reviewed_windows_accounts": if cfg!(windows) { Some(json!({
            "provider_registration": "trusted_host",
            "service_approval": "user_reviews_each_service_for_exact_plugin_in_library",
            "authorization_code_pkce": "S256", "browser": "external",
            "credential_storage": "windows_current_user_dpapi",
            "account_reference": "package_library_and_service_bound",
            "refresh": "single_claim_rotation", "guest_secret_access": false,
            "in_flight_sign_out": "reviewed_account_original_owner_receipt",
            "user_controls": ["choose_account", "sign_in", "refresh", "sign_out"]
        })) } else { None },
        "extension_policy": "New mandatory semantics require a new required feature, independent versioned contract and explicit decoder/Runner/host route. Unknown features or mismatched versions/digests are rejected; old contracts are not rewritten.",
        "diagnostic_capabilities": {"package_preflight": crate::sdk_preflight::advertisement()},
        "package_preflight_required": true
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use sha2::Digest;

    #[test]
    fn agent_metadata_preserves_legacy_profiles_and_grants_nothing() {
        let value = descriptor();
        let base = &value["profiles"][0];
        assert_eq!(base["workbench_constraints"]["content_task"], cfg!(windows));
        assert_eq!(base["workbench_routes"].as_array().unwrap().contains(&json!("external_content")), cfg!(windows));
        assert_eq!(value["schema_version"], 1);
        assert_eq!(value["profiles"].as_array().unwrap().len(), 2);
        assert_eq!(value["experimental_extensions"]["discovery"], extension_discovery());
        assert_eq!(value["experimental_extensions"]["directory_request_discovery"], directory_request_discovery());
        let detail = &value["experimental_extensions"]["agent_discovery"];
        assert_eq!(detail["schema_version"], 1);
        assert_eq!(detail["authority"], "none");
        assert_eq!(detail["package_preflight_required"], true);
        assert_eq!(detail["host_support_compiled"], cfg!(target_os = "windows"));
        assert_eq!(detail["profiles"].as_array().unwrap().len(), if cfg!(target_os = "windows") { 2 } else { 0 });
        for profile in detail["profiles"].as_array().unwrap() {
            assert_eq!(profile["status"], "experimental");
            assert_eq!(profile["workbench_routes"], json!([]));
            for key in ["production_public_binding_available", "automatic_run_available", "frozen_original_profile"] {
                assert_eq!(profile[key], false);
            }
            assert_eq!(profile["qualification"], "not_established_by_discovery");
        }
        assert!(serde_json::to_vec(&value).unwrap().len() < 65536);
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn agent_metadata_binds_raw_r2_and_process_schema_bytes_and_exported_limits() {
        use morrow_agent_process_control_v1 as process;
        use morrow_agent_session_exec_v1_r2 as session;
        use morrow_agent_session_process_v1_host as host;
        let profiles = agent_profiles();
        assert_eq!(profiles[0]["id"], session::PROFILE);
        assert_eq!(profiles[1]["id"], "agent-session-process-v1");
        assert_eq!(profiles[0]["import"]["module"], "morrow_agent_session_exec_v1");
        assert_eq!(profiles[1]["import"]["module"], "morrow_agent_session_process_v1");
        for profile in &profiles {
            let contract = &profile["contracts"]["session_exec"];
            assert_eq!(contract["version"], session::VERSION);
            assert_eq!(contract["revision"], 2);
            assert_eq!(contract["sha256"], format!("{:x}", sha2::Sha256::digest(session::SCHEMA)));
            assert_eq!(profile["hard_byte_limits"]["session_frame"], session::MAX_FRAME_BYTES);
            assert_eq!(profile["hard_byte_limits"]["session_body"], session::MAX_BODY_BYTES);
            assert_eq!(profile["hard_byte_limits"]["wrapper_archive"], host::MAX_ARCHIVE_BYTES);
        }
        let contract = &profiles[1]["contracts"]["process_control"];
        assert_eq!(contract["version"], process::VERSION);
        assert_eq!(contract["sha256"], format!("{:x}", sha2::Sha256::digest(process::SCHEMA)));
        assert_eq!(profiles[1]["hard_byte_limits"]["process_frame"], process::MAX_FRAME_BYTES);
        assert_eq!(profiles[1]["hard_byte_limits"]["process_body"], process::MAX_BODY_BYTES);
        assert!(profiles[0]["contracts"].get("process_control").is_none());
    }

    #[test]
    fn changes_payload_uses_exact_compiled_wire_identity_and_bounds() {
        let value = descriptor();
        let detail = &value["profiles"][1]["payload_discovery"];
        assert_eq!(detail["schema_version"], 1);
        assert_eq!(detail["profiles"].as_array().unwrap().len(), 1);
        let profile = &detail["profiles"][0];
        assert_eq!(
            profile["payload_contract"]["version"],
            changes_metadata::VERSION
        );
        assert_eq!(
            profile["payload_contract"]["sha256"],
            format!("{:x}", sha2::Sha256::digest(changes_metadata::WIRE_SPEC))
        );
        assert_eq!(
            profile["wire_limits"]["header_bytes"],
            changes_metadata::HEADER_BYTES
        );
        assert_eq!(
            profile["wire_limits"]["payload_bytes"],
            changes_metadata::MAX_PAYLOAD_BYTES
        );
        assert_eq!(profile["wire_limits"]["card_id_bytes"], 256);
        assert_eq!(profile["wire_limits"]["operation_id_bytes"], 256);
        assert_eq!(profile["wire_limits"]["cursor_bytes"], 32);
        assert_eq!(
            profile["count_limits"]["cards"],
            changes_metadata::MAX_CARDS
        );
        assert!(changes_metadata::MAX_PAYLOAD_BYTES <= channel::MAX_PAYLOAD_BYTES);
        assert_eq!(
            profile["required_features"],
            json!([channel::FEATURE, changes_metadata::FEATURE])
        );
        assert_eq!(
            value["profiles"][1]["runtime_supported_required_features"],
            json!([plugin_package::TRANSFORM_HANDLERS_FEATURE, channel::FEATURE])
        );
        assert_eq!(
            value["experimental_extensions"]["discovery"]["profiles"]
                .as_array()
                .unwrap()
                .len(),
            4
        );
        assert!(value.to_string().len() < 65536);
    }

    #[test]
    fn changes_payload_metadata_cannot_establish_owner_or_product_route() {
        let value = descriptor();
        let detail = &value["profiles"][1]["payload_discovery"];
        assert_eq!(detail["authority"], "none");
        assert_eq!(detail["package_preflight_required"], true);
        let profile = &detail["profiles"][0];
        for key in [
            "duplex",
            "production_public_binding_available",
            "automatic_run_available",
        ] {
            assert_eq!(profile[key], false);
        }
        for key in [
            "finite_window",
            "metadata_only",
            "runtime_static_preparation_supported",
            "native_source_required",
        ] {
            assert_eq!(profile[key], true);
        }
        assert_eq!(
            profile["native_source_adapter_compiled"],
            cfg!(not(target_arch = "wasm32"))
        );
        assert_eq!(
            profile["native_prerequisites"],
            json!([
                "managed_channel_broker",
                "fresh_receiver_specific_changes_approval",
                "exact_package_binding",
                "live_store_binding"
            ])
        );
        assert_eq!(profile["workbench_routes"], json!([]));
        assert_eq!(profile["channel_kind"], "Events");
        assert_eq!(
            value["profiles"][1]["channel_scope"]["workbench_binding"],
            false
        );
        assert_eq!(
            value["profiles"][1]["channel_scope"]["network_backend"],
            false
        );
    }

    #[test]
    fn optional_discovery_keeps_legacy_envelope_and_output_bound() {
        let value = descriptor();
        assert_eq!(value["schema_version"], 1);
        assert_eq!(value["profiles"].as_array().unwrap().len(), 2);
        assert_eq!(
            value["experimental_extensions"]["status"],
            "recognized_experimental_not_fully_discovered"
        );
        let discovery = &value["experimental_extensions"]["discovery"];
        assert_eq!(discovery["schema_version"], 1);
        assert_eq!(discovery["authority"], "none");
        assert_eq!(discovery["package_preflight_required"], true);
        assert_eq!(discovery["profiles"].as_array().unwrap().len(), 4);
        assert!(serde_json::to_vec(&value).unwrap().len() < 65536);
        assert_eq!(
            value["diagnostic_capabilities"]["package_preflight"],
            crate::sdk_preflight::advertisement()
        );
        for profile in discovery["profiles"].as_array().unwrap() {
            assert_eq!(profile["production_public_binding_available"], false);
            assert_eq!(profile["qualification"], "not_established_by_discovery");
            assert_eq!(profile["combined_dependency_import"], false);
            assert_eq!(profile["combined_channel_import"], false);
        }
    }

    #[test]
    fn extension_contracts_match_current_compiled_core() {
        let discovery = extension_discovery();
        for (index, name, version, sha256) in [
            (0, "io", io::VERSION, io::schema_digest()),
            (1, "service", service::VERSION, service::schema_digest()),
            (
                2,
                "service_resources",
                service_resources::VERSION,
                service_resources::schema_digest(),
            ),
            (3, "mutation", mutation::VERSION, mutation::schema_digest()),
        ] {
            let profile = &discovery["profiles"][index];
            assert_eq!(profile["contracts"][name]["version"], version);
            assert_eq!(profile["contracts"][name]["sha256"], digest(sha256));
            assert_eq!(
                profile["contracts"]["runtime"]["sha256"],
                digest(runtime::runtime_digest())
            );
            assert_eq!(profile["contracts"]["task"]["version"], task::VERSION);
        }
    }

    #[test]
    fn declared_io_capabilities_do_not_promote_unsupported_wire_operations() {
        let profile = io_profile();
        let capabilities = profile["declared_capabilities"].as_array().unwrap();
        // Rename is a separate mutation operation, discoverable by old readers as an optional field.
        let rename = &mutation_profile()["selected_target_rename"];
        assert_eq!(rename["capability_number"], plugin_package::io::IoCapability::FileRename.number());
        assert_eq!(rename["wire_sha256"], digest(mutation::rename_schema_digest()));
        assert!(capabilities.iter().all(|cap| cap["number"] != rename["capability_number"]));
        assert_eq!(capabilities.len() + 1, plugin_package::io::MAX_CAPABILITIES);
        for capability in capabilities {
            assert!(
                plugin_package::io::IoCapability::from_number(
                    capability["number"].as_i64().unwrap() as i32
                )
                .is_ok()
            );
        }
        let names: Vec<_> = profile["implemented_operations"]
            .as_array()
            .unwrap()
            .iter()
            .map(|op| op["name"].as_str().unwrap())
            .collect();
        assert_eq!(
            names,
            ["Read", "Finish", "Cancel", "SubmitHttp", "QueryOperation"]
        );
        let unsupported = profile["unsupported_operations"].as_array().unwrap();
        for name in [
            "SubmitFileRead",
            "SubmitFileList",
            "SubmitFileCreate",
            "SubmitFileReplace",
            "SubmitFileDelete",
            "SubmitWebSocketConnect",
            "SubmitServiceAccept",
            "SubmitServiceReply",
            "Poll",
            "Write",
        ] {
            assert!(unsupported.contains(&json!(name)));
        }
    }

    #[test]
    fn history_is_single_operation_http_status_not_general_recovery() {
        let profile = io_profile();
        let history = &profile["operation_history"];
        assert_eq!(history["capability"], "HttpRequest");
        for name in [
            "single_exact_operation",
            "fresh_grant_required",
            "status_only",
        ] {
            assert_eq!(history[name], true);
        }
        for name in [
            "body_available",
            "dispatch_authority",
            "automatic_replay",
            "general_recovery",
            "raw_or_brokered_query_route",
        ] {
            assert_eq!(history[name], false);
        }
    }

    #[test]
    fn extension_limits_keep_wire_and_optional_budgets_separate() {
        let io = io_profile();
        assert_eq!(io["hard_byte_limits"]["io_frame"], io::MAX_FRAME_BYTES);
        assert_eq!(io["hard_byte_limits"]["io_payload"], io::MAX_PAYLOAD_BYTES);
        assert_eq!(
            io["count_limits"]["declared_concurrent_jobs"],
            plugin_package::io::MAX_JOBS
        );
        let service = service_profile();
        assert_eq!(
            service["hard_byte_limits"]["service_body"],
            service::MAX_BODY_BYTES
        );
        assert_eq!(
            service["duration_limits_ms"]["request"],
            plugin_package::io::MAX_DURATION_MS
        );
        assert_eq!(
            service["duration_limits_ms"]["service_run"],
            plugin_package::io::MAX_SERVICE_RUN_DURATION_MS
        );
        assert_eq!(
            service["required_features"],
            json!([plugin_package::io::FEATURE])
        );
        assert_eq!(
            service["optional_features"],
            json!([
                plugin_package::io::SERVICE_RUN_FEATURE,
                plugin_package::io::SERVICE_RUN_BUDGET_FEATURE
            ])
        );
        let resources = service_resources_profile();
        assert_eq!(
            resources["hard_byte_limits"]["directory_frame"],
            service_resources::MAX_FRAME_BYTES
        );
        assert_eq!(
            resources["count_limits"]["endpoints"],
            service_resources::MAX_ENDPOINTS
        );
        assert_eq!(resources["header"], service_resources::HEADER);
        let mutation = mutation_profile();
        assert_eq!(
            mutation["hard_byte_limits"]["content"],
            mutation::MAX_CONTENT_BYTES
        );
        assert_eq!(
            mutation["hard_byte_limits"]["chunk"],
            mutation::MAX_CHUNK_BYTES
        );
        assert_eq!(
            mutation["hard_byte_limits"]["extended_job"],
            plugin_package::MAX_MUTATION_JOB_BYTES
        );
        assert_eq!(
            mutation["hard_byte_limits"]["extended_total"],
            plugin_package::MAX_MUTATION_BYTES
        );
        assert_eq!(
            mutation["duration_limits_ms"]["mutation_deadline"],
            mutation::MAX_DEADLINE_MS
        );
    }

    #[test]
    fn compiled_native_routes_do_not_imply_protected_owner_or_mutation_support() {
        let discovery = extension_discovery();
        for value in discovery["current_host_requirements"]
            .as_object()
            .unwrap()
            .values()
        {
            assert_eq!(value, &json!(cfg!(windows)));
        }
        for (index, profile) in discovery["profiles"].as_array().unwrap().iter().enumerate() {
            for operation in profile["implemented_operations"].as_array().unwrap() {
                assert_eq!(
                    operation["implementation_compiled"],
                    !cfg!(target_arch = "wasm32") && (index != 3 || cfg!(windows))
                );
                assert_eq!(
                    operation["platform_requirement"],
                    if index == 3 { "windows" } else { "native" }
                );
            }
        }
        assert!(
            discovery["profiles"][3]["unsupported_operations"]
                .as_array()
                .unwrap()
                .contains(&json!("ConditionalReplace"))
        );
    }

    #[test]
    fn discovery_reports_compiled_contracts_and_no_authority() {
        let value = descriptor();
        assert_eq!(value["schema_version"], 1);
        assert_eq!(value["authority"], "none");
        assert_eq!(value["package_preflight_required"], true);
        let profile = &value["profiles"][0];
        assert_eq!(profile["contracts"]["task"]["version"], task::VERSION);
        assert_eq!(
            profile["contracts"]["task"]["sha256"],
            digest(task::schema_digest())
        );
        assert_eq!(
            profile["contracts"]["runtime"]["sha256"],
            digest(runtime::runtime_digest())
        );
        assert_eq!(
            profile["hard_byte_limits"]["task_value"],
            task::MAX_VALUE_BYTES
        );
        assert!(
            value["unsupported_requirements"]
                .as_array()
                .unwrap()
                .contains(&json!("network_sse_websocket_backend"))
        );
        assert_eq!(profile["status"], "candidate");
        let channel_profile = &value["profiles"][1];
        assert_eq!(
            channel_profile["contracts"]["channel"]["sha256"],
            digest(channel::schema_digest())
        );
        assert_eq!(channel_profile["status"], "experimental");
        assert_eq!(channel_profile["workbench_routes"], json!([]));
        assert_eq!(
            channel_profile["channel_scope"]["managed_binding_required"],
            true
        );
        assert_eq!(channel_profile["channel_scope"]["network_backend"], false);
        assert_eq!(channel_profile["channel_scope"]["automatic_replay"], false);
        assert_eq!(channel_profile["channel_scope"]["workbench_binding"], false);
        assert_eq!(
            channel_profile["workbench_constraints"]["channel_binding"],
            false
        );
        assert_eq!(
            channel_profile["native_binding_implementation"]["production_public_binding_available"],
            false
        );
        assert_eq!(profile["workbench_constraints"]["dependency_calls"], false);
        assert_eq!(
            profile["workbench_constraints"]["required_dependencies"],
            false
        );
    }

    #[test]
    fn directory_request_metadata_preserves_original_records_and_declares_no_authority() {
        let value = descriptor();
        let existing = &value["experimental_extensions"]["discovery"];
        assert_eq!(existing["profiles"].as_array().unwrap().len(), 4);
        assert_eq!(existing["profiles"][0]["unsupported_operations"][1], "SubmitFileList");
        let detail = &value["experimental_extensions"]["directory_request_discovery"];
        assert_eq!(detail["authority"], "none");
        let profile = &detail["profiles"][0];
        assert_eq!(profile["contracts"]["directory_request"]["sha256"], digest(morrow_fs_directory_request_v1::schema_digest()));
        assert_eq!(profile["contracts"]["directory_page"]["sha256"], digest(morrow_fs_directory_request_v1::page_schema_digest()));
        assert_eq!(profile["required_features"], json!([plugin_package::io::FEATURE, plugin_package::DIRECTORY_REQUEST_FEATURE]));
        assert_eq!(profile["hard_byte_limits"]["response"], 65536);
        assert_eq!(profile["native_source_adapter_compiled"], cfg!(windows));
        assert_eq!(profile["production_public_binding_available"], false);
        assert_eq!(profile["selection_scope"]["guest_capture"], false);
        assert_eq!(profile["selection_scope"]["automatic_replay"], false);
        assert_eq!(profile["selection_scope"]["finish_cancel_proves_join"], false);
        assert_eq!(profile["workbench_routes"], json!([]));
    }
}
