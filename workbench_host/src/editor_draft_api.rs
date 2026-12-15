//! Typed private draft transport. Protobuf journal bytes remain host-owned.

mod replies;
mod requests;
#[cfg(test)]
mod tests;
mod transfer;

use crate::{Result, WorkbenchState, editor_draft, editor_draft_api_capnp as wire, host_capnp};
use morrow_workbench_plugin::Asset;
use sha2::{Digest, Sha256};
use std::path::Path;

use replies::{
    archive_envelope, envelope, history_envelope, lineages_envelope, maintenance_envelope,
    proposal_envelope,
};
use requests::decode_maintenance;
pub(crate) use requests::{decode_handoff, decode_proposal, decode_resume, decode_write};
pub(crate) use transfer::{bind_reply, chunk, envelope_chunk, reply_correlation};
use transfer::{proposal_chunk, record_chunk};

const MAX_WRITE_FRAME: usize = crate::transfer::MAX_DRAFT_BYTES;
const MAX_ENVELOPE: usize = crate::transfer::MAX_DRAFT_BYTES;

pub fn digest() -> [u8; 32] {
    Sha256::digest(
        include_str!("../schemas/editor_draft_api.capnp")
            .replace("\r\n", "\n")
            .as_bytes(),
    )
    .into()
}

fn text(value: capnp::Result<capnp::text::Reader<'_>>) -> Result<String> {
    Ok(value?.to_str()?.to_owned())
}

struct DraftEnvelope<'a> {
    kind: wire::ResultKind,
    card: &'a str,
    draft: &'a str,
    operation: &'a str,
    expected_generation: u64,
    record: Option<&'a editor_draft::EditorDraftRecord>,
    summaries: &'a [editor_draft::EditorDraftSummary],
    asset: Option<&'a Asset>,
}

struct ProposalEnvelope<'a> {
    kind: wire::ResultKind,
    card: &'a str,
    parent: &'a str,
    operation: &'a str,
    record: Option<&'a editor_draft::HandoffProposalRecord>,
    summaries: &'a [editor_draft::HandoffProposalRecord],
    request_cursor: &'a str,
    request_limit: u32,
    next_cursor: &'a str,
}

fn proposal_outer_fields(r: host_capnp::request::Reader<'_>, list: bool) -> Result<()> {
    if r.get_revision() != 0
        || !r.get_payload()?.is_empty()
        || !text(r.get_selected_path())?.is_empty()
        || !text(r.get_name())?.is_empty()
        || !text(r.get_kind())?.is_empty()
        || r.get_offset() != 0
        || r.get_total_length() != 0
        || !r.get_sha256()?.is_empty()
        || !text(r.get_capture_scope())?.is_empty()
        || !text(r.get_capture_parent())?.is_empty()
        || (!list && (!text(r.get_cursor())?.is_empty() || r.get_limit() != 0))
    {
        return Err("editor draft proposal outer fields".into());
    }
    Ok(())
}

fn valid_lineage_cursor(cursor: &str) -> bool {
    const PREFIX: &str = "morrow-host-editor-draft-";
    cursor.is_empty()
        || cursor.strip_prefix(PREFIX).is_some_and(|suffix| {
            suffix.len() == 64
                && suffix
                    .bytes()
                    .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
        })
}

pub(crate) fn is_action(action: host_capnp::Action) -> bool {
    use host_capnp::Action;
    matches!(
        action,
        Action::BeginEditorDraft
            | Action::AppendEditorDraft
            | Action::FinishEditorDraft
            | Action::AbortEditorDraftTransfer
            | Action::ReadEditorDraft
            | Action::ReadEditorDraftPart
            | Action::ListEditorDrafts
            | Action::DiscardEditorDraft
            | Action::ImportEditorDraftAsset
            | Action::ExportEditorDraftAsset
            | Action::ExportEditorDraftCapture
            | Action::RetireEditorDraftResumeParent
            | Action::StageEditorDraftAssets
            | Action::ArchiveEditorDraft
            | Action::MaintainEditorDraftArchive
            | Action::InspectEditorDraftArchiveMaintenance
            | Action::InspectEditorDraftArchive
            | Action::ListEditorDraftHistory
            | Action::ExportEditorDraftHistory
            | Action::FinishEditorDraftResume
            | Action::FinishEditorDraftHandoff
            | Action::RetireEditorDraftParent
            | Action::ListEditorDraftLineages
            | Action::PrepareEditorDraftHandoffProposal
            | Action::InspectEditorDraftHandoffProposal
            | Action::ListEditorDraftHandoffProposals
            | Action::CompleteEditorDraftHandoffProposal
            | Action::RetireEditorDraftHandoffProposal
            | Action::CancelEditorDraftHandoffProposal
    )
}

pub(crate) fn handle(
    host: &mut WorkbenchState,
    r: host_capnp::request::Reader<'_>,
    mut out: host_capnp::response::Builder<'_>,
) -> Result<()> {
    use host_capnp::Action;
    let action = r.get_action()?;
    let reply_owner = reply_correlation(host, action, r)?;
    let card = text(r.get_id())?;
    let draft = text(r.get_attachment())?;
    let now = crate::now(host.start);
    match action {
        Action::BeginEditorDraft => {
            let token = host.draft_transfers.begin(
                text(r.get_operation())?,
                r.get_total_length(),
                r.get_sha256()?,
                now,
            )?;
            out.set_transfer(&token);
        }
        Action::AppendEditorDraft => {
            let token = text(r.get_transfer())?;
            let offset =
                host.draft_transfers
                    .append(&token, r.get_offset(), r.get_payload()?, now)?;
            out.set_transfer(&token);
            out.set_offset(offset as u64);
        }
        Action::FinishEditorDraft => {
            let operation = text(r.get_operation())?;
            let upload_token = text(r.get_transfer())?;
            let (uploaded_operation, bytes) = host.draft_transfers.finish(&upload_token, now)?;
            let request = decode_write(&bytes)?;
            if uploaded_operation != request.operation_id
                || operation != request.operation_id
                || card != request.card_id
                || draft != request.draft_id
                || r.get_revision() != request.expected_generation
            {
                return Err("editor draft upload outer binding changed".into());
            }
            let record = host.save_editor_draft(&request)?;
            let reply_token = record_chunk(
                host,
                out,
                &card,
                &draft,
                &operation,
                request.expected_generation,
                &record,
            )?;
            // The caller may lose this first reply and know only its upload token.
            // Keep one exact pair; transfer tokens are monotonically unique per lane.
            bind_reply(host, &upload_token, reply_token);
        }
        Action::FinishEditorDraftHandoff => {
            let operation = text(r.get_operation())?;
            let upload_token = text(r.get_transfer())?;
            let (uploaded_operation, bytes) = host.draft_transfers.finish(&upload_token, now)?;
            let (request, link) = decode_handoff(&bytes)?;
            if uploaded_operation != request.operation_id
                || operation != request.operation_id
                || operation != link.child_operation
                || card != request.card_id
                || draft != request.draft_id
                || r.get_revision() != 0
                || !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || !text(r.get_name())?.is_empty()
                || !text(r.get_kind())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
            {
                return Err("editor draft handoff outer binding changed".into());
            }
            let record = host.handoff_editor_draft(&request, &link)?;
            let reply_token = record_chunk(host, out, &card, &draft, &operation, 0, &record)?;
            bind_reply(host, &upload_token, reply_token);
        }
        Action::FinishEditorDraftResume => {
            let operation = text(r.get_operation())?;
            let upload = text(r.get_transfer())?;
            let (uploaded_operation, bytes) = host.draft_transfers.finish(&upload, now)?;
            let (request, link) = decode_resume(&bytes)?;
            if uploaded_operation != request.operation_id
                || operation != request.operation_id
                || card != request.card_id
                || draft != request.draft_id
                || r.get_revision() != 0
                || !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || !text(r.get_name())?.is_empty()
                || !text(r.get_kind())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
            {
                return Err("editor draft resume outer binding changed".into());
            }
            let record = host.resume_editor_draft(&request, &link)?;
            let reply = record_chunk(host, out, &card, &draft, &operation, 0, &record)?;
            bind_reply(host, &upload, reply);
        }
        Action::StageEditorDraftAssets => {
            let operation = text(r.get_operation())?;
            if !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || !text(r.get_name())?.is_empty()
                || !text(r.get_kind())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
            {
                return Err("draft asset staging outer fields changed".into());
            }
            let record = host.stage_editor_draft_assets(
                &card,
                &draft,
                r.get_revision(),
                &operation,
                &text(r.get_capture_scope())?,
            )?;
            let reply = record_chunk(
                host,
                out,
                &card,
                &draft,
                &operation,
                r.get_revision(),
                &record,
            )?;
            bind_reply(host, &reply_owner, reply);
        }
        Action::RetireEditorDraftResumeParent => {
            let operation = text(r.get_operation())?;
            let parent = text(r.get_name())?;
            let expected = r.get_revision();
            let (_, child) = host
                .draft_card(&card, &draft)?
                .ok_or("resumed child missing")?;
            let link = child.resume_link.as_ref().ok_or("resume link missing")?;
            if parent != link.parent_draft_id
                || expected != link.parent_generation
                || text(r.get_kind())? != link.parent_business_operation
                || operation != link.retirement_operation
                || !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
            {
                return Err("editor draft resume retirement outer binding changed".into());
            }
            let record = host.retire_resumed_editor_draft_parent(&card, &draft, &operation)?;
            let reply = record_chunk(host, out, &card, &parent, &operation, expected, &record)?;
            bind_reply(host, &reply_owner, reply);
        }
        Action::PrepareEditorDraftHandoffProposal => {
            proposal_outer_fields(r, false)?;
            let operation = text(r.get_operation())?;
            let upload = text(r.get_transfer())?;
            let (uploaded_operation, bytes) = host.draft_transfers.finish(&upload, now)?;
            let (request, link, retirement) = decode_proposal(&bytes)?;
            if uploaded_operation != request.operation_id
                || operation != request.operation_id
                || operation != link.child_operation
                || card != request.card_id
                || draft != link.parent_draft_id
            {
                return Err("editor draft proposal outer binding changed".into());
            }
            let record =
                host.prepare_editor_draft_handoff_proposal(&request, &link, &retirement)?;
            let download = proposal_chunk(host, out, &card, &draft, &operation, Some(&record))?;
            bind_reply(host, &upload, download);
        }
        Action::InspectEditorDraftHandoffProposal
        | Action::CompleteEditorDraftHandoffProposal
        | Action::RetireEditorDraftHandoffProposal
        | Action::CancelEditorDraftHandoffProposal => {
            proposal_outer_fields(r, false)?;
            let operation = text(r.get_operation())?;
            let record = match action {
                Action::InspectEditorDraftHandoffProposal => {
                    host.inspect_editor_draft_handoff_proposal(&card, &draft, &operation)?
                }
                Action::CompleteEditorDraftHandoffProposal => {
                    Some(host.complete_editor_draft_handoff_proposal(&card, &draft, &operation)?)
                }
                Action::RetireEditorDraftHandoffProposal => {
                    Some(host.retire_editor_draft_handoff_proposal(&card, &draft, &operation)?)
                }
                Action::CancelEditorDraftHandoffProposal => {
                    Some(host.cancel_editor_draft_handoff_proposal(&card, &draft, &operation)?)
                }
                _ => unreachable!(),
            };
            let download = proposal_chunk(host, out, &card, &draft, &operation, record.as_ref())?;
            bind_reply(host, &reply_owner, download);
        }
        Action::ListEditorDraftHandoffProposals => {
            proposal_outer_fields(r, true)?;
            if !card.is_empty()
                || !draft.is_empty()
                || !text(r.get_operation())?.is_empty()
                || r.get_limit() == 0
                || r.get_limit() > 32
            {
                return Err("editor draft proposal page outer fields".into());
            }
            let cursor = text(r.get_cursor())?;
            let (page, next) =
                host.list_editor_draft_handoff_proposals(&cursor, r.get_limit() as usize)?;
            if page.iter().any(|record| record.cursor <= cursor) {
                return Err("editor draft proposal page cursor did not advance".into());
            }
            let next = next.unwrap_or_default();
            if !next.is_empty() && page.last().is_none_or(|last| last.cursor != next) {
                return Err("editor draft proposal next cursor changed".into());
            }
            let bytes = proposal_envelope(ProposalEnvelope {
                kind: wire::ResultKind::HandoffProposals,
                card: "",
                parent: "",
                operation: "",
                record: None,
                summaries: &page,
                request_cursor: &cursor,
                request_limit: r.get_limit(),
                next_cursor: &next,
            })?;
            let download = envelope_chunk(host, out, bytes, 0)?;
            bind_reply(host, &reply_owner, download);
        }
        Action::AbortEditorDraftTransfer => {
            let token = text(r.get_transfer())?;
            host.draft_transfers.abort(&token);
            if let Some((upload, download)) = host.draft_reply_owner.as_ref()
                && upload == &token
            {
                host.draft_transfers.abort(download);
                host.draft_reply_owner = None;
            }
        }
        Action::ReadEditorDraft => {
            if let Some((_, slot)) = host.draft_card(&card, &draft)? {
                let generation = slot.generation;
                let active = slot.active;
                let record = editor_draft::EditorDraftRecord {
                    slot,
                    current_generation: generation,
                    current_active: active,
                    repeated: false,
                };
                let download = record_chunk(host, out, &card, &draft, "", 0, &record)?;
                bind_reply(host, &reply_owner, download);
            } else {
                let bytes = envelope(DraftEnvelope {
                    kind: wire::ResultKind::Absent,
                    card: &card,
                    draft: &draft,
                    operation: "",
                    expected_generation: 0,
                    record: None,
                    summaries: &[],
                    asset: None,
                })?;
                let download = envelope_chunk(host, out, bytes, 0)?;
                bind_reply(host, &reply_owner, download);
            }
        }
        Action::ReadEditorDraftPart => {
            let part = host
                .draft_transfers
                .read(&text(r.get_transfer())?, r.get_offset(), now)?;
            let revision = host.draft_download_revision;
            let mut out = out;
            out.set_revision(revision);
            chunk(out, &part);
        }
        Action::ListEditorDrafts => {
            let summaries = host
                .all_draft_metadata()?
                .into_iter()
                .filter(|slot| slot.active)
                .map(|slot| {
                    let request = slot.request.expect("validated draft metadata");
                    editor_draft::EditorDraftSummary {
                        card_id: request.card_id,
                        draft_id: request.draft_id,
                        generation: slot.generation,
                        active: true,
                    }
                })
                .collect::<Vec<_>>();
            let bytes = envelope(DraftEnvelope {
                kind: wire::ResultKind::List,
                card: "",
                draft: "",
                operation: "",
                expected_generation: 0,
                record: None,
                summaries: &summaries,
                asset: None,
            })?;
            let download = envelope_chunk(host, out, bytes, 0)?;
            bind_reply(host, &reply_owner, download);
        }
        Action::DiscardEditorDraft => {
            let operation = text(r.get_operation())?;
            let expected = r.get_revision();
            let record = host.discard_editor_draft(&card, &draft, expected, &operation)?;
            let download = record_chunk(host, out, &card, &draft, &operation, expected, &record)?;
            bind_reply(host, &reply_owner, download);
        }
        Action::MaintainEditorDraftArchive | Action::InspectEditorDraftArchiveMaintenance => {
            let operation = text(r.get_operation())?;
            let generation = r.get_revision();
            if !text(r.get_selected_path())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
                || !r.get_sha256()?.is_empty()
            {
                return Err("draft maintenance outer fields".into());
            }
            let receipt = if action == Action::MaintainEditorDraftArchive {
                let request = decode_maintenance(r.get_payload()?)?;
                if request.card_id != card
                    || request.draft_id != draft
                    || request.operation != operation
                    || request.generation != generation
                {
                    return Err("draft maintenance outer correlation changed".into());
                }
                Some(host.maintain_editor_draft_archive(&request)?)
            } else {
                if !operation.is_empty() || generation != 0 || !r.get_payload()?.is_empty() {
                    return Err("draft maintenance inspection outer fields".into());
                }
                host.inspect_editor_draft_archive_maintenance(&card, &draft)?
            };
            let bytes =
                maintenance_envelope(&card, &draft, &operation, generation, receipt.as_ref())?;
            let revision = receipt.as_ref().map_or(0, |value| value.request.generation);
            let download = envelope_chunk(host, out, bytes, revision)?;
            bind_reply(host, &reply_owner, download);
        }
        Action::ArchiveEditorDraft | Action::InspectEditorDraftArchive => {
            let operation = text(r.get_operation())?;
            let generation = r.get_revision();
            let hash = r.get_sha256()?;
            if !text(r.get_selected_path())?.is_empty()
                || !r.get_payload()?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
            {
                return Err("draft archive outer fields".into());
            }
            let archive = if action == Action::ArchiveEditorDraft {
                Some(host.archive_editor_draft(&card, &draft, generation, hash, &operation)?)
            } else {
                if !operation.is_empty() || generation != 0 || !hash.is_empty() {
                    return Err("draft archive inspection outer fields".into());
                }
                host.inspect_editor_draft_archive(&card, &draft)?
            };
            let bytes = archive_envelope(&card, &draft, &operation, generation, archive.as_ref())?;
            let revision = archive.as_ref().map_or(0, |value| value.generation);
            let download = envelope_chunk(host, out, bytes, revision)?;
            bind_reply(host, &reply_owner, download);
        }
        Action::ListEditorDraftHistory => {
            let cursor = text(r.get_cursor())?;
            let limit = r.get_limit();
            if !card.is_empty()
                || !draft.is_empty()
                || !text(r.get_operation())?.is_empty()
                || r.get_revision() != 0
                || !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
            {
                return Err("draft history outer fields".into());
            }
            let page = host.list_editor_draft_history(&cursor, limit)?;
            let bytes = history_envelope(&page, &cursor, limit)?;
            let download = envelope_chunk(host, out, bytes, 0)?;
            bind_reply(host, &reply_owner, download);
        }
        Action::ImportEditorDraftAsset => {
            let path = text(r.get_selected_path())?;
            let mut file = std::fs::File::open(&path)?;
            let metadata = file.metadata()?;
            if !metadata.is_file() || metadata.len() != r.get_total_length() {
                return Err("draft selected file length changed".into());
            }
            let name = text(r.get_name())?;
            let kind = text(r.get_kind())?;
            let asset = host.import_editor_draft_asset(
                &card,
                &draft,
                r.get_revision(),
                &name,
                &kind,
                &mut file,
                metadata.len(),
            )?;
            let bytes = envelope(DraftEnvelope {
                kind: wire::ResultKind::Imported,
                card: &card,
                draft: &draft,
                operation: "",
                expected_generation: r.get_revision(),
                record: None,
                summaries: &[],
                asset: Some(&asset),
            })?;
            let download = envelope_chunk(host, out, bytes, r.get_revision())?;
            bind_reply(host, &reply_owner, download);
        }
        Action::ExportEditorDraftAsset
        | Action::ExportEditorDraftCapture
        | Action::ExportEditorDraftHistory => {
            let asset_id = text(r.get_name())?;
            let bytes = if action == Action::ExportEditorDraftHistory {
                if !asset_id.is_empty() {
                    return Err("history export has no asset selector".into());
                }
                host.export_editor_draft_history(&card, &draft, r.get_revision())?
            } else if action == Action::ExportEditorDraftCapture {
                if !asset_id.is_empty() {
                    return Err("capture export has no asset selector".into());
                }
                host.export_editor_draft_capture(&card, &draft, r.get_revision())?
            } else {
                host.export_editor_draft_asset(&card, &draft, r.get_revision(), &asset_id)?
            };
            let selected = text(r.get_selected_path())?;
            let destination = Path::new(&selected);
            if !destination.parent().is_some_and(Path::is_dir) {
                return Err("draft export directory unavailable".into());
            }
            let mut file = std::fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(destination)?;
            use std::io::Write;
            let result = file.write_all(&bytes).and_then(|_| file.sync_all());
            drop(file);
            if result.is_err() {
                let _ = std::fs::remove_file(destination);
            }
            result?;
            let bytes = envelope(DraftEnvelope {
                kind: wire::ResultKind::Exported,
                card: &card,
                draft: &draft,
                operation: "",
                expected_generation: r.get_revision(),
                record: None,
                summaries: &[],
                asset: None,
            })?;
            let download = envelope_chunk(host, out, bytes, r.get_revision())?;
            bind_reply(host, &reply_owner, download);
        }
        Action::RetireEditorDraftParent => {
            let operation = text(r.get_operation())?;
            let parent = text(r.get_name())?;
            let child_operation = text(r.get_kind())?;
            let expected = r.get_revision();
            if !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || !text(r.get_cursor())?.is_empty()
                || r.get_limit() != 0
            {
                return Err("editor draft parent retirement outer fields".into());
            }
            let (_, child_slot) = host
                .draft_card(&card, &draft)?
                .ok_or("editor draft child missing")?;
            let link = child_slot
                .parent_link
                .as_ref()
                .ok_or("editor draft child has no parent link")?;
            if parent != link.parent_draft_id
                || child_operation != link.child_operation
                || expected != link.parent_generation
            {
                return Err("editor draft parent retirement outer binding changed".into());
            }
            let record = host.retire_editor_draft_parent(&card, &draft, &operation, false)?;
            let download = record_chunk(host, out, &card, &parent, &operation, expected, &record)?;
            bind_reply(host, &reply_owner, download);
        }
        Action::ListEditorDraftLineages => {
            let cursor = text(r.get_cursor())?;
            let limit = r.get_limit();
            if !card.is_empty()
                || !draft.is_empty()
                || !text(r.get_name())?.is_empty()
                || !text(r.get_operation())?.is_empty()
                || r.get_revision() != 0
                || !r.get_payload()?.is_empty()
                || !text(r.get_selected_path())?.is_empty()
                || limit == 0
                || limit > 32
                || !valid_lineage_cursor(&cursor)
            {
                return Err("editor draft lineage page request".into());
            }
            let mut all = host.list_editor_draft_lineages()?;
            if all
                .iter()
                .any(|item| !valid_lineage_cursor(&item.cursor) || item.cursor.is_empty())
            {
                return Err("editor draft lineage cursor changed".into());
            }
            all.sort_by(|left, right| left.cursor.cmp(&right.cursor));
            let mut page = all
                .into_iter()
                .filter(|item| cursor.is_empty() || item.cursor > cursor)
                .collect::<Vec<_>>();
            let more = page.len() > limit as usize;
            page.truncate(limit as usize);
            let next = if more {
                page.last().map_or("", |item| item.cursor.as_str())
            } else {
                ""
            };
            let bytes = lineages_envelope(&page, &cursor, limit, next)?;
            let download = envelope_chunk(host, out, bytes, 0)?;
            bind_reply(host, &reply_owner, download);
        }
        _ => return Err("not an editor draft action".into()),
    }
    Ok(())
}
