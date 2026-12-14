//! Package approvals, plugin execution and inline UI responses.
use super::{Result, WorkbenchState, text, wire};

pub(super) fn handle(
    host: &mut WorkbenchState,
    action: wire::Action,
    id: &str,
    r: wire::request::Reader<'_>,
    mut out: wire::response::Builder<'_>,
) -> Result<()> {
    match action {
        wire::Action::PluginCatalog => {
            let expected = r.get_catalog_revision_bound().then_some(r.get_revision());
            plugin_catalog_reply(
                host.catalog_page(&text(r.get_cursor())?, expected)?,
                out.reborrow(),
            );
        }
        wire::Action::PluginInspect => {
            #[cfg(not(target_arch = "wasm32"))]
            let page = host.inspect_plugin(std::path::Path::new(&text(r.get_selected_path())?))?;
            #[cfg(target_arch = "wasm32")]
            let page = host.inspect_plugin_bytes(r.get_payload()?)?;
            plugin_catalog_reply(page, out.reborrow());
        }
        wire::Action::PluginImport => {
            #[cfg(target_arch = "wasm32")]
            host.import_plugin_bytes(r.get_payload()?, r.get_sha256()?, r.get_revision())?;
            #[cfg(not(target_arch = "wasm32"))]
            host.import_plugin(
                std::path::Path::new(&text(r.get_selected_path())?),
                r.get_sha256()?,
                r.get_revision(),
            )?;
        }
        wire::Action::PluginApprove => {
            if r.get_limit() > 1 {
                return Err("invalid enable decision".into());
            }
            let values = r.get_approved_capabilities()?;
            if values.len() > 7 {
                return Err("capability decision budget".into());
            }
            let approved = values.iter().map(text).collect::<Result<Vec<_>>>()?;
            host.configure_external(
                id,
                r.get_sha256()?,
                r.get_revision(),
                &approved,
                r.get_limit() == 1,
            )?;
        }
        wire::Action::PluginApproveFsWatch => {
            #[cfg(windows)]
            host.configure_external_fs_watch(
                id,
                r.get_sha256()?,
                r.get_revision(),
                r.get_fs_watch_approved(),
            )?;
            #[cfg(not(windows))]
            return Err("directory observation is unavailable on this platform".into());
        }
        wire::Action::PluginApproveBlobUpload => {
            host.configure_external_blob_upload(
                id,
                r.get_sha256()?,
                r.get_revision(),
                r.get_blob_upload_approved(),
            )?;
        }
        wire::Action::PluginApproveIo => {
            let values = r.get_approved_io_capabilities()?;
            if values.len() as usize > morrow_core::plugin_package::io::MAX_CAPABILITIES {
                return Err("IO capability decision budget".into());
            }
            let approved = values.iter().map(text).collect::<Result<Vec<_>>>()?;
            host.configure_external_io(id, r.get_sha256()?, r.get_revision(), &approved)?;
        }
        wire::Action::PluginRemove => {
            host.remove_external(id, r.get_sha256()?, r.get_revision())?;
        }
        wire::Action::PluginContentTask => {
            if !r.has_plugin_content_task() {
                return Err("missing reviewed card task".into());
            }
            crate::plugin_content::handle(
                host,
                id,
                r.get_sha256()?,
                r.get_revision(),
                r.get_plugin_content_task()?,
                out.reborrow().init_plugin_content_result(),
            )?;
        }
        wire::Action::PluginTransform => {
            out.set_payload(&host.run_external_transform(
                id,
                r.get_sha256()?,
                r.get_revision(),
                &text(r.get_handler())?,
                &text(r.get_input_type())?,
                &text(r.get_output_type())?,
                r.get_payload()?,
            )?);
        }
        wire::Action::ExternalUiOpen => {
            ui_reply(
                host.external_ui_open(id, r.get_sha256()?, r.get_revision(), &text(r.get_name())?)?,
                out.reborrow(),
            );
        }
        wire::Action::ExternalUiEvent => {
            ui_reply(
                host.external_ui_event(id, r.get_offset(), r.get_payload()?)?,
                out.reborrow(),
            );
        }
        wire::Action::ExternalUiClose => {
            host.external_ui_close(id, r.get_offset())?;
        }
        wire::Action::PluginState => {
            host.refresh_plugin_state()?;
            plugin_status(host, out.reborrow());
        }
        wire::Action::PluginConfigure => {
            if r.get_limit() > 1 {
                return Err("invalid enable decision".into());
            }
            host.configure_plugin(r.get_revision(), r.get_sha256()?, r.get_limit() == 1)?;
            plugin_status(host, out.reborrow());
        }
        wire::Action::UiOpen => {
            ui_reply(host.ui_open(&text(r.get_name())?)?, out.reborrow());
        }
        wire::Action::UiEvent => {
            ui_reply(
                host.ui_event(r.get_offset(), r.get_payload()?)?,
                out.reborrow(),
            );
        }
        wire::Action::UiClose => {
            host.ui_close(r.get_offset());
        }
        _ => return Err("unexpected plugins action".into()),
    }
    Ok(())
}

fn plugin_status(host: &WorkbenchState, mut out: wire::response::Builder<'_>) {
    let s = host.plugin_status();
    out.set_revision(s.revision);
    out.set_sha256(&s.digest);
    out.set_plugin_enabled(s.enabled);
    out.set_plugin_approved(s.approved);
    out.set_plugin_available(s.available);
}
fn ui_reply(reply: morrow_plugin_runtime::inline_ui::Reply, mut out: wire::response::Builder<'_>) {
    use morrow_plugin_runtime::inline_ui::Failure;
    out.set_ui_view(reply.view.as_str());
    out.set_ui_generation(reply.generation);
    out.set_revision(reply.revision);
    out.set_ui_serial(reply.serial);
    if let Some(document) = reply.document {
        out.set_payload(&document);
    }
    if let Some(failure) = reply.failure {
        let (code, message) = match failure {
            Failure::Plugin(f) => (2, f.message),
            Failure::Execution(_) => (3, "插件未能完成这次操作，当前内容已保留。".into()),
            Failure::InvalidDocument => (1, "表单操作或返回内容无效，请检查输入。".into()),
            Failure::Revoked => (4, "插件已停用，请重新打开表单。".into()),
        };
        out.set_ui_code(code);
        out.set_ui_failure(message.as_str());
    }
}

pub(super) fn plugin_catalog_reply(
    page: crate::plugin_catalog::PluginCatalogPage,
    mut out: wire::response::Builder<'_>,
) {
    out.set_revision(page.revision);
    out.set_cursor(page.cursor.as_str());
    let mut entries = out.init_plugins(page.entries.len() as u32);
    for (index, entry) in page.entries.into_iter().enumerate() {
        let mut row = entries.reborrow().get(index as u32);
        row.set_package_id(entry.id.as_str());
        row.set_name(entry.name.as_str());
        row.set_package_version(entry.version.as_str());
        row.set_digest(&entry.digest);
        row.set_enabled(entry.enabled);
        row.set_builtin(entry.builtin);
        row.set_available(entry.available);
        row.set_issue(entry.issue.as_str());
        row.set_mutation_supported(entry.mutation_supported);
        row.set_content_task_supported(entry.content_task_supported);
        row.set_changes_metadata_supported(entry.changes_metadata_supported);
        row.set_directory_supported(entry.directory_supported);
        row.set_fs_watch_supported(entry.fs_watch_supported);
        row.set_fs_watch_approved(entry.fs_watch_approved);
        row.set_fs_watch_max_frames(entry.fs_watch_max_frames);
        row.set_fs_watch_max_wire_bytes(entry.fs_watch_max_wire_bytes);
        row.set_fs_watch_max_window_ms(entry.fs_watch_max_window_ms);
        {
            let mut values = row
                .reborrow()
                .init_fs_watch_handlers(entry.fs_watch_handlers.len() as u32);
            for (i, handler) in entry.fs_watch_handlers.iter().enumerate() {
                values.set(i as u32, handler.as_str());
            }
        }
        row.set_blob_upload_supported(entry.blob_upload_supported);
        row.set_blob_upload_approved(entry.blob_upload_approved);
        row.set_blob_upload_max_bytes(entry.blob_upload_max_bytes);
        {
            let mut values = row
                .reborrow()
                .init_blob_planners(entry.blob_planners.len() as u32);
            for (i, (handler, upload_handler)) in entry.blob_planners.iter().enumerate() {
                let mut value = values.reborrow().get(i as u32);
                value.set_handler(handler.as_str());
                value.set_upload_handler(upload_handler.as_str());
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_blob_upload_handlers(entry.blob_upload_handlers.len() as u32);
            for (i, value) in entry.blob_upload_handlers.iter().enumerate() {
                values.set(i as u32, value);
            }
        }
        row.set_channel_supported(entry.channel_supported);
        {
            let mut values = row
                .reborrow()
                .init_channel_handlers(entry.channel_handlers.len() as u32);
            for (i, value) in entry.channel_handlers.iter().enumerate() {
                values.set(i as u32, value);
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_channel_kinds(entry.channel_kinds.len() as u32);
            for (i, value) in entry.channel_kinds.iter().enumerate() {
                values.set(i as u32, *value);
            }
        }
        if let Some(budget) = entry.channel_budget {
            let mut value = row.reborrow().init_channel_budget();
            value.set_max_channels(budget.max_channels);
            value.set_max_frame_bytes(budget.max_frame_bytes);
            value.set_max_bytes(budget.max_bytes);
            value.set_max_messages(budget.max_messages);
            value.set_max_requests(budget.max_requests);
            value.set_max_duration_ms(budget.max_duration_ms);
        }
        if let Some(budget) = entry.mutation_budget {
            let mut declared = row.reborrow().init_mutation_budget();
            declared.set_max_job_bytes(budget.max_job_bytes);
            declared.set_max_bytes(budget.max_bytes);
            declared.set_max_resources(budget.max_resources);
        }
        for (index, value) in entry.declared.iter().enumerate() {
            if index == 0 {
                row.reborrow().init_declared(entry.declared.len() as u32);
            }
            row.reborrow()
                .get_declared()
                .expect("initialized list")
                .set(index as u32, value.as_str());
        }
        for (index, value) in entry.approved.iter().enumerate() {
            if index == 0 {
                row.reborrow().init_approved(entry.approved.len() as u32);
            }
            row.reborrow()
                .get_approved()
                .expect("initialized list")
                .set(index as u32, value.as_str());
        }
        {
            let mut values = row
                .reborrow()
                .init_declared_io(entry.declared_io.len() as u32);
            for (index, value) in entry.declared_io.iter().enumerate() {
                values.set(index as u32, value.as_str());
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_approved_io(entry.approved_io.len() as u32);
            for (index, value) in entry.approved_io.iter().enumerate() {
                values.set(index as u32, value.as_str());
            }
        }
        {
            let mut values = row
                .reborrow()
                .init_io_handlers(entry.io_handlers.len() as u32);
            for (index, value) in entry.io_handlers.iter().enumerate() {
                values.set(index as u32, value.as_str());
            }
        }
        for (index, value) in entry.dependencies.iter().enumerate() {
            if index == 0 {
                row.reborrow()
                    .init_dependencies(entry.dependencies.len() as u32);
            }
            row.reborrow()
                .get_dependencies()
                .expect("initialized list")
                .set(index as u32, value.as_str());
        }
        let mut handlers = row.init_handlers(entry.handlers.len() as u32);
        for (index, value) in entry.handlers.into_iter().enumerate() {
            let mut handler = handlers.reborrow().get(index as u32);
            handler.set_name(value.name.as_str());
            handler.set_input_type(value.input_type.as_str());
            handler.set_output_type(value.output_type.as_str());
            handler.set_max_input_bytes(value.max_input_bytes);
            handler.set_max_output_bytes(value.max_output_bytes);
        }
    }
}
