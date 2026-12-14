use super::{
    Result, Workbench,
    frame::ResponseTarget,
    io::{http_outcome_reply, http_start_request},
    io_state_reply,
    plugins::plugin_catalog_reply,
    respond_target,
    routing::requires_writable_state,
    text, wire,
};

/// Android admits the device-local card and studio routes. Guest tasks run in
/// the isolated executor and the audited owner remains the only writer.
pub fn respond_android_preview(
    host: &mut Workbench,
    bytes: &[u8],
    draft_cache: &std::path::Path,
) -> Result<Vec<u8>> {
    struct AndroidPreview<'a>(&'a mut Workbench, &'a std::path::Path);
    impl ResponseTarget for AndroidPreview<'_> {
        fn response_budget(&self, action: wire::Action) -> usize {
            self.0.response_budget(action)
        }
        fn writable(&self) -> bool {
            self.0.writable()
        }
        fn warning(&self) -> Option<&str> {
            self.0.maintenance_warning()
        }
        fn dispatch(
            &mut self,
            request: wire::request::Reader<'_>,
            response: wire::response::Builder<'_>,
        ) -> Result<()> {
            let action = request.get_action()?;
            let selected = text(request.get_selected_path())?;
            if crate::editor_draft_api::is_action(action)
                || crate::editor_draft_staging_api::is_action(action)
            {
                android_draft_path(action, &selected, self.1)?;
                self.0.dispatch(request, response)?;
                if requires_writable_state(action) {
                    let _ = self.0.local_state_mut()?.host.flush_pending();
                }
                return Ok(());
            }
            if !selected.is_empty() {
                return Err("Android workbench only uses app-owned draft file paths".into());
            }
            match action {
                wire::Action::HttpStart
                | wire::Action::IoStatus
                | wire::Action::IoPoll
                | wire::Action::IoRead
                | wire::Action::IoCancel
                | wire::Action::IoAcknowledge => android_http_reply(self.0, request, response),
                wire::Action::PluginCatalog => {
                    let expected = request
                        .get_catalog_revision_bound()
                        .then_some(request.get_revision());
                    plugin_catalog_reply(
                        self.0
                            .android_codex_catalog(&text(request.get_cursor())?, expected)?,
                        response,
                    );
                    Ok(())
                }
                wire::Action::PluginTransform => {
                    let output = self.0.run_android_codex_transform(
                        &text(request.get_id())?,
                        request.get_sha256()?,
                        request.get_revision(),
                        morrow_core::task::Transform {
                            handler: text(request.get_handler())?,
                            input_type: text(request.get_input_type())?,
                            output_type: text(request.get_output_type())?,
                            input: request.get_payload()?.to_vec(),
                        },
                    )?;
                    let mut response = response;
                    response.set_payload(&output);
                    Ok(())
                }
                wire::Action::Read
                | wire::Action::PageVersioned
                | wire::Action::ReadVersioned
                | wire::Action::PlanTasksMigration
                | wire::Action::OpenCaptureScope
                | wire::Action::CloseCaptureScope
                | wire::Action::BeginCaptureUpload
                | wire::Action::AppendCaptureUpload
                | wire::Action::AbortCaptureUpload
                | wire::Action::FinishPaste
                | wire::Action::InspectEditorRecoveries
                | wire::Action::InspectEditorCommit
                | wire::Action::PluginState
                | wire::Action::ReadPreferences
                | wire::Action::PendingPreferences
                | wire::Action::ReadPreferencesPart
                | wire::Action::AbortPreferences
                | wire::Action::ReadUiLocale
                | wire::Action::ReadUiFont
                | wire::Action::CredentialPage
                | wire::Action::EndpointPage
                | wire::Action::Capture
                | wire::Action::Service => self.0.dispatch(request, response),
                wire::Action::Mutate
                | wire::Action::MigrateTasks
                | wire::Action::EditTasks
                | wire::Action::EditCard
                | wire::Action::FinishCapturedSave
                | wire::Action::FinishCapturedCard
                | wire::Action::CredentialSave
                | wire::Action::CredentialDisable
                | wire::Action::EndpointSave
                | wire::Action::EndpointDisable
                | wire::Action::ResumeEditorRecovery
                | wire::Action::AcknowledgeEditorRecovery
                | wire::Action::AbandonEditorRecovery => {
                    if matches!(
                        action,
                        wire::Action::EndpointSave
                            | wire::Action::EndpointDisable
                            | wire::Action::CredentialSave
                            | wire::Action::CredentialDisable
                    ) {
                        self.0.android_http.require_idle()?;
                    }
                    self.0.dispatch(request, response)?;
                    // A committed operation remains committed if sealing needs retry.
                    let _ = self.0.local_state_mut()?.host.flush_pending();
                    Ok(())
                }
                _ => Err("Android 工作台暂不支持此操作。".into()),
            }
        }
    }
    respond_target(&mut AndroidPreview(host, draft_cache), bytes)
}

fn android_http_reply(
    host: &mut Workbench,
    request: wire::request::Reader<'_>,
    mut out: wire::response::Builder<'_>,
) -> Result<()> {
    let action = request.get_action()?;
    match action {
        wire::Action::HttpStart => host.start_android_http(http_start_request(request)?)?,
        wire::Action::IoStatus => {}
        _ => {
            let key = crate::io_tasks::TaskKey::from_bytes(request.get_io_key()?)?;
            match action {
                wire::Action::IoPoll => {
                    let offset = (request.get_operation()?.to_str()? == "morrow.sse.preview.v1")
                        .then(|| request.get_offset().try_into())
                        .transpose()?;
                    let preview = host.android_http.poll(key, offset)?;
                    if !preview.is_empty() {
                        out.set_payload(&preview);
                    }
                }
                wire::Action::IoRead => {
                    if let Some((outcome, cancelled)) = host.android_http.read(key)? {
                        let mut result = out.reborrow().init_io_result();
                        result.set_present(true);
                        result.set_cancelled(cancelled);
                        result.set_unknown(outcome.is_none());
                        result.set_calls(1);
                        if let Some(outcome) = &outcome {
                            http_outcome_reply(outcome, result)?;
                        }
                    }
                }
                wire::Action::IoCancel => host.android_http.cancel(key)?,
                wire::Action::IoAcknowledge => host.android_http.acknowledge(key)?,
                _ => return Err("Android HTTP scheduler action unavailable".into()),
            }
        }
    }
    let (state, submission) = host.android_http.status();
    io_state_reply(&state, submission, out.init_io_state());
    Ok(())
}

fn android_draft_path(action: wire::Action, selected: &str, cache: &std::path::Path) -> Result<()> {
    use wire::Action;
    let input = matches!(
        action,
        Action::ImportEditorDraftAsset | Action::CompleteEditorDraftImport
    );
    let output = matches!(
        action,
        Action::ExportEditorDraftAsset
            | Action::ExportEditorDraftCapture
            | Action::ExportEditorDraftImport
            | Action::ExportEditorDraftHistory
    );
    // A repeated Complete may use the original confirmed import without a file.
    if selected.is_empty() && !output && action != Action::ImportEditorDraftAsset {
        return Ok(());
    }
    let path = std::path::Path::new(selected);
    if (!input && !output) || !path.is_absolute() || path.parent() != Some(cache) {
        return Err("Android draft file is outside its private cache".into());
    }
    if input && (path.canonicalize()? != path || !path.is_file()) {
        return Err("Android draft input is not a private cached file".into());
    }
    // Output routes create their target exclusively. A pre-existing file or
    // symlink cannot redirect or replace content.
    Ok(())
}
