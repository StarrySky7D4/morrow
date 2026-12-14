//! Editor capture uploads, commit proofs and recovery.
use super::{Result, WorkbenchState, text, wire};
use capnp::{message::ReaderOptions, serialize};
use morrow_workbench_plugin::{Action, Response, codec};

pub(super) fn handle(
    host: &mut WorkbenchState,
    action: wire::Action,
    id: &str,
    r: wire::request::Reader<'_>,
    mut out: wire::response::Builder<'_>,
) -> Result<()> {
    match action {
        wire::Action::OpenCaptureScope => {
            let scope = host.open_capture_scope(id, r.get_revision())?;
            out.set_capture_scope(&scope);
        }
        wire::Action::CloseCaptureScope => {
            host.close_capture_scope(&text(r.get_capture_scope())?);
        }
        wire::Action::BeginCaptureUpload => {
            host.prepare_write()?;
            let token = host.capture_transfers.begin(
                text(r.get_operation())?,
                r.get_total_length(),
                r.get_sha256()?,
                crate::now(host.start),
            )?;
            out.set_transfer(&token);
        }
        wire::Action::AppendCaptureUpload => {
            let token = text(r.get_transfer())?;
            let offset = host.capture_transfers.append(
                &token,
                r.get_offset(),
                r.get_payload()?,
                crate::now(host.start),
            )?;
            out.set_transfer(&token);
            out.set_offset(offset as u64);
        }
        wire::Action::AbortCaptureUpload => {
            host.capture_transfers.abort(&text(r.get_transfer())?);
        }
        wire::Action::FinishPaste => {
            let (operation, bytes) = host
                .capture_transfers
                .finish(&text(r.get_transfer())?, crate::now(host.start))?;
            let message = editor_message(&bytes)?;
            let upload = message.get_root::<wire::paste_upload::Reader>()?;
            let event = paste_event(upload.get_event()?)?;
            if event.id != operation {
                return Err("paste upload identity mismatch".into());
            }
            host.record_paste(&text(upload.get_scope())?, event)?;
        }
        wire::Action::InspectEditorCommit => {
            let operation = text(r.get_operation())?;
            if r.get_revision() != 0
                || !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || !text(r.get_name())?.is_empty()
                || !text(r.get_kind())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
                || !text(r.get_attachment())?.is_empty()
                || !text(r.get_transfer())?.is_empty()
                || r.get_offset() != 0
                || r.get_total_length() != 0
                || !r.get_sha256()?.is_empty()
                || !text(r.get_capture_scope())?.is_empty()
                || !text(r.get_capture_parent())?.is_empty()
                || !r.get_approved_capabilities()?.is_empty()
                || !text(r.get_handler())?.is_empty()
                || !text(r.get_input_type())?.is_empty()
                || !text(r.get_output_type())?.is_empty()
                || r.get_catalog_revision_bound()
                || !r.get_approved_io_capabilities()?.is_empty()
                || !r.get_credential_reference()?.is_empty()
                || !r.get_credential_snapshot()?.is_empty()
                || !r.get_credential_cursor()?.is_empty()
                || !text(r.get_credential_header())?.is_empty()
                || !text(r.get_credential_secret())?.is_empty()
                || r.get_credential_days() != 0
                || !r.get_endpoint_cursor()?.is_empty()
                || !r.get_endpoint_snapshot()?.is_empty()
                || !r.get_endpoint_reference()?.is_empty()
                || r.get_endpoint_registry_revision() != 0
                || r.get_endpoint_days() != 0
                || r.has_endpoint_policy()
                || r.has_http_start()
                || r.has_file_start()
                || !r.get_io_key()?.is_empty()
                || r.has_service_config()
                || r.has_service_publication()
                || !r.get_service_reference()?.is_empty()
                || !r.get_service_snapshot()?.is_empty()
                || !r.get_service_cursor()?.is_empty()
                || !text(r.get_principal_id())?.is_empty()
                || r.get_service_days() != 0
                || r.has_service_run()
                || !r.get_command_key()?.is_empty()
                || !r.get_command_submission()?.is_empty()
                || r.has_service_tls()
                || r.has_ui_font()
            {
                return Err("editor commit inspect accepts only id and operation".into());
            }
            let proof = host.inspect_editor_commit(id, &operation)?;
            out.set_revision(proof.committed_revision);
            let mut value = out.reborrow().init_editor_commit_proof();
            value.set_id(&proof.id);
            value.set_operation(&proof.operation);
            value.set_digest(&proof.digest);
            value.set_source_revision(proof.source_revision);
            value.set_committed_revision(proof.committed_revision);
        }
        wire::Action::InspectEditorRecoveries => {
            let entries = if id.is_empty() {
                host.list_editor_recoveries()?
            } else {
                host.editor_recovery(id)?
                    .filter(|v| v.active)
                    .into_iter()
                    .collect()
            };
            let mut list = out
                .reborrow()
                .init_editor_recoveries(entries.len().try_into()?);
            for (index, value) in entries.iter().enumerate() {
                let mut row = list.reborrow().get(index as u32);
                row.set_id(&value.card_id);
                row.set_operation(&value.operation_id);
                row.set_digest(&value.evidence_digest);
                row.set_source_revision(value.source_revision);
                row.set_current_revision(value.current_revision);
                row.set_title(value.title.chars().take(256).collect::<String>());
                row.set_status(match value.status {
                    crate::editor_recovery::EditorRecoveryStatus::Pending => 0,
                    crate::editor_recovery::EditorRecoveryStatus::Committed => 1,
                    crate::editor_recovery::EditorRecoveryStatus::Conflict => 2,
                });
            }
        }
        wire::Action::ResumeEditorRecovery => {
            let operation = text(r.get_operation())?;
            let observed = host.editor_recovery(id)?.ok_or("editor recovery absent")?;
            if observed.source_revision != r.get_revision() {
                return Err("editor recovery source revision changed".into());
            }
            let result = host.resume_editor_recovery(id, &operation, r.get_sha256()?)?;
            let record =
                crate::versioned_record::VersionedRecord::Tasks(Box::new(result.committed));
            out.set_revision(result.receipt.revision);
            out.set_payload(&crate::content_api::encode_envelope(
                crate::content_api_capnp::EnvelopeKind::Commit,
                id,
                &operation,
                observed.source_revision,
                result.receipt.revision,
                result.repeated,
                Some(&record),
            )?);
        }
        wire::Action::AcknowledgeEditorRecovery => {
            host.acknowledge_editor_recovery(id, &text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::AbandonEditorRecovery => {
            let observed = host.editor_recovery(id)?.ok_or("editor recovery absent")?;
            if observed.source_revision != r.get_revision() {
                return Err("editor recovery source revision changed".into());
            }
            host.abandon_editor_recovery(id, &text(r.get_operation())?, r.get_sha256()?)?;
        }
        wire::Action::FinishCapturedCard => {
            let (operation, bytes) = host
                .capture_transfers
                .finish(&text(r.get_transfer())?, crate::now(host.start))?;
            let message = editor_message(&bytes)?;
            let upload = message.get_root::<wire::captured_card_save::Reader>()?;
            if text(upload.get_operation())? != operation {
                return Err("versioned save upload identity mismatch".into());
            }
            let target = text(upload.get_target())?;
            let scope = text(upload.get_scope())?;
            let revision = upload.get_revision();
            if revision == 0 || scope.is_empty() {
                return Err("versioned captured edit requires an existing editor baseline".into());
            }
            let crate::cards_content::CardAction::Edit(fields) =
                crate::content_api::card_edit(upload.get_payload()?)?
            else {
                return Err("captured card save must be an Edit".into());
            };
            let snapshot = editor_snapshot(upload.get_snapshot()?)?;
            let result =
                host.edit_card_captured(&operation, &target, revision, &fields, &scope, snapshot)?;
            let record =
                crate::versioned_record::VersionedRecord::Tasks(Box::new(result.committed));
            out.set_revision(result.receipt.revision);
            out.set_payload(&crate::content_api::encode_envelope(
                crate::content_api_capnp::EnvelopeKind::Commit,
                &target,
                &operation,
                revision,
                result.receipt.revision,
                result.repeated,
                Some(&record),
            )?);
        }
        wire::Action::FinishCapturedSave => {
            let (operation, bytes) = host
                .capture_transfers
                .finish(&text(r.get_transfer())?, crate::now(host.start))?;
            let message = editor_message(&bytes)?;
            let upload = message.get_root::<wire::captured_save::Reader>()?;
            if text(upload.get_operation())? != operation {
                return Err("save upload identity mismatch".into());
            }
            let target = text(upload.get_target())?;
            let scope = text(upload.get_scope())?;
            let revision = upload.get_revision();
            let req = codec::decode_request(upload.get_payload()?)?;
            let snapshot = editor_snapshot(upload.get_snapshot()?)?;
            let record = match req.action {
                Action::Create if revision == 0 && req.proposed.id == target => {
                    host.create_captured(&operation, req.proposed, &scope, snapshot)?
                }
                Action::Edit if revision > 0 && req.proposed.id == target => host.apply_captured(
                    crate::Mutation {
                        operation: &operation,
                        id: &target,
                        revision,
                        action: req.action,
                        proposed: Some(req.proposed),
                        text: &req.text,
                        flag: req.flag,
                    },
                    &scope,
                    snapshot,
                )?,
                _ => return Err("captured save target or route".into()),
            };
            out.set_revision(record.revision);
            out.set_payload(&codec::encode_response(&Response {
                idea: record.idea,
                ids: vec![],
            })?);
        }
        wire::Action::Capture => {
            let scope = text(r.get_capture_scope())?;
            let parent = text(r.get_capture_parent())?;
            if scope.is_empty() {
                if !parent.is_empty() {
                    return Err("capture parent requires an editor scope".into());
                }
                out.set_payload(&host.capture(r.get_payload()?.to_vec())?);
            } else {
                let (ticket, bytes) =
                    host.capture_scoped(&scope, r.get_payload()?.to_vec(), &parent)?;
                out.set_capture_ticket(&ticket);
                out.set_payload(&bytes);
            }
        }
        _ => return Err("unexpected editor action".into()),
    }
    Ok(())
}

// Large editor metadata uses the same bounded ordered transfer primitive in a separate lane.
// It remains runtime Cap'n Proto; the host produces the persistent Protobuf projection itself.
fn editor_message(bytes: &[u8]) -> Result<capnp::message::Reader<capnp::serialize::OwnedSegments>> {
    if bytes.is_empty() || bytes.len() > 4 * 1024 * 1024 {
        return Err("editor upload bounds".into());
    }
    let mut cursor = std::io::Cursor::new(bytes);
    let message = serialize::read_message(
        &mut cursor,
        ReaderOptions {
            traversal_limit_in_words: Some(1024 * 1024),
            nesting_limit: 20,
        },
    )?;
    if cursor.position() != bytes.len() as u64 {
        return Err("trailing editor upload bytes".into());
    }
    Ok(message)
}
fn paste_event(r: wire::paste_event::Reader<'_>) -> Result<crate::capture_provenance::PasteEvent> {
    use crate::capture_provenance::{PasteEvent, PastePart};
    let raw = r.get_parts()?;
    if raw.len() > 1024 {
        return Err("paste part budget".into());
    }
    let parts = raw
        .iter()
        .map(|v| {
            Ok(PastePart {
                ticket: text(v.get_ticket())?,
                literal: text(v.get_literal())?,
                selection: text(v.get_selection())?,
            })
        })
        .collect::<Result<Vec<_>>>()?;
    Ok(PasteEvent {
        id: text(r.get_id())?,
        field: text(r.get_field())?,
        before: text(r.get_before())?,
        start_utf16: r.get_start_utf16(),
        end_utf16: r.get_end_utf16(),
        parts,
        after: text(r.get_after())?,
    })
}
fn editor_snapshot(
    r: wire::editor_snapshot::Reader<'_>,
) -> Result<crate::capture_provenance::EditorSnapshot> {
    use crate::capture_provenance::{AttachmentAlias, EditorSnapshot};
    let raw = r.get_aliases()?;
    if raw.len() > 1024 {
        return Err("editor alias budget".into());
    }
    let aliases = raw
        .iter()
        .map(|v| {
            Ok(AttachmentAlias {
                id: text(v.get_id())?,
                location: text(v.get_location())?,
                name: text(v.get_name())?,
            })
        })
        .collect::<Result<Vec<_>>>()?;
    Ok(EditorSnapshot {
        title: text(r.get_title())?,
        description: text(r.get_description())?,
        hypothesis: text(r.get_hypothesis())?,
        conclusion: text(r.get_conclusion())?,
        todos: text(r.get_todos())?,
        aliases,
    })
}
