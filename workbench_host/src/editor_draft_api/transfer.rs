//! Bind uploads and reply downloads to their original request.

use super::{
    DraftEnvelope, ProposalEnvelope,
    replies::{envelope, proposal_envelope},
    text, wire,
};
use crate::{Result, WorkbenchState, editor_draft, host_capnp};

pub(super) fn proposal_chunk(
    host: &mut WorkbenchState,
    out: host_capnp::response::Builder<'_>,
    card: &str,
    parent: &str,
    operation: &str,
    record: Option<&editor_draft::HandoffProposalRecord>,
) -> Result<String> {
    let kind = if record.is_some() {
        wire::ResultKind::HandoffProposal
    } else {
        wire::ResultKind::Absent
    };
    let bytes = proposal_envelope(ProposalEnvelope {
        kind,
        card,
        parent,
        operation,
        record,
        summaries: &[],
        request_cursor: "",
        request_limit: 0,
        next_cursor: "",
    })?;
    envelope_chunk(host, out, bytes, record.map_or(0, |r| r.revision))
}

pub(crate) fn chunk(mut out: host_capnp::response::Builder<'_>, part: &crate::transfer::Chunk) {
    out.set_transfer(&part.token);
    out.set_offset(part.offset as u64);
    out.set_total_length(part.total as u64);
    out.set_sha256(&part.sha);
    out.set_payload(&part.bytes);
}

pub(crate) fn envelope_chunk(
    host: &mut WorkbenchState,
    mut out: host_capnp::response::Builder<'_>,
    bytes: Vec<u8>,
    revision: u64,
) -> Result<String> {
    let part = host.draft_transfers.open(bytes, crate::now(host.start))?;
    host.draft_download_revision = revision;
    out.set_revision(revision);
    chunk(out, &part);
    Ok(part.token)
}

pub(super) fn record_chunk(
    host: &mut WorkbenchState,
    out: host_capnp::response::Builder<'_>,
    card: &str,
    draft: &str,
    operation: &str,
    expected: u64,
    record: &editor_draft::EditorDraftRecord,
) -> Result<String> {
    let bytes = envelope(DraftEnvelope {
        kind: wire::ResultKind::Record,
        card,
        draft,
        operation,
        expected_generation: expected,
        record: Some(record),
        summaries: &[],
        asset: None,
    })?;
    envelope_chunk(host, out, bytes, record.current_generation)
}

pub(crate) fn reply_correlation(
    host: &mut WorkbenchState,
    action: host_capnp::Action,
    request: host_capnp::request::Reader<'_>,
) -> Result<String> {
    use host_capnp::Action;
    if !matches!(
        action,
        Action::ReadEditorDraft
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
            | Action::BeginEditorDraftImport
            | Action::CompleteEditorDraftImport
            | Action::InspectEditorDraftImport
            | Action::ListEditorDraftImports
            | Action::ExportEditorDraftImport
            | Action::AbandonEditorDraftImport
            | Action::ReconcileEditorDraftImports
            | Action::PrepareEditorDraftImportDecision
            | Action::InspectEditorDraftImportDecision
            | Action::ListEditorDraftImportDecisions
            | Action::CancelEditorDraftImportDecision
            | Action::ListEditorDraftImportDecisionScopes
            | Action::RetireEditorDraftParent
            | Action::ListEditorDraftLineages
            | Action::InspectEditorDraftHandoffProposal
            | Action::ListEditorDraftHandoffProposals
            | Action::CompleteEditorDraftHandoffProposal
            | Action::RetireEditorDraftHandoffProposal
            | Action::CancelEditorDraftHandoffProposal
    ) {
        return Ok(String::new());
    }
    let key = text(request.get_transfer())?;
    if matches!(
        action,
        Action::InspectEditorDraftHandoffProposal
            | Action::RetireEditorDraftResumeParent
            | Action::StageEditorDraftAssets
            | Action::ArchiveEditorDraft
            | Action::MaintainEditorDraftArchive
            | Action::InspectEditorDraftArchiveMaintenance
            | Action::InspectEditorDraftArchive
            | Action::ListEditorDraftHistory
            | Action::ExportEditorDraftHistory
            | Action::ListEditorDraftHandoffProposals
            | Action::CompleteEditorDraftHandoffProposal
            | Action::RetireEditorDraftHandoffProposal
            | Action::CancelEditorDraftHandoffProposal
    ) && key.is_empty()
    {
        return Err("editor draft maintenance reply correlation missing".into());
    }
    if key.is_empty() {
        return Ok(key); // Compatibility for callers predating reply correlations.
    }
    morrow_core::runtime::Command::ReadSummary {
        request_id: key.clone(),
        card_id: "draft-reply".into(),
    }
    .validate()?;
    let suffix = key
        .strip_prefix("draft-request-")
        .ok_or("editor draft reply correlation prefix")?;
    if suffix.is_empty()
        || (suffix.len() > 1 && suffix.starts_with('0'))
        || !suffix.bytes().all(|byte| byte.is_ascii_digit())
    {
        return Err("editor draft reply correlation sequence".into());
    }
    let sequence: u64 = suffix.parse()?;
    if host
        .draft_reply_sequence
        .is_some_and(|last| sequence <= last)
    {
        return Err("editor draft reply correlation replay".into());
    }
    // Admit before any journal or selected-file effect. A failed request still
    // consumes its sequence, so a stale Abort can never match a later reply.
    host.draft_reply_sequence = Some(sequence);
    Ok(key)
}

pub(crate) fn bind_reply(host: &mut WorkbenchState, key: &str, download: String) {
    if !key.is_empty() {
        host.draft_reply_owner = Some((key.into(), download));
    }
}
