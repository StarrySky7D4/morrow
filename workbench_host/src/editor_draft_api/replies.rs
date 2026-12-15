//! Encode records, lineage, proposals and archive replies before chunking.

use super::{DraftEnvelope, MAX_ENVELOPE, ProposalEnvelope, digest, wire};
use crate::{Result, editor_draft};
use capnp::{message::Builder, serialize};
use editor_draft::model::proto;
use morrow_core::content::CardRecord;
use prost::Message;
use sha2::{Digest, Sha256};

fn text_reply(value: &proto::TextValue, mut out: wire::text_value::Builder<'_>) {
    out.set_text(&value.text);
    out.set_selection_base(value.selection_base);
    out.set_selection_extent(value.selection_extent);
    out.set_affinity(value.affinity as u16);
    out.set_directional(value.directional);
    out.set_composing_start(value.composing_start);
    out.set_composing_end(value.composing_end);
}

fn values_reply(value: &proto::Values, mut out: wire::values::Builder<'_>) -> Result<()> {
    text_reply(
        value.title.as_ref().ok_or("draft title missing")?,
        out.reborrow().init_title(),
    );
    text_reply(
        value
            .description
            .as_ref()
            .ok_or("draft description missing")?,
        out.reborrow().init_description(),
    );
    text_reply(
        value
            .hypothesis
            .as_ref()
            .ok_or("draft hypothesis missing")?,
        out.reborrow().init_hypothesis(),
    );
    text_reply(
        value
            .conclusion
            .as_ref()
            .ok_or("draft conclusion missing")?,
        out.reborrow().init_conclusion(),
    );
    text_reply(
        value.todos.as_ref().ok_or("draft todos missing")?,
        out.reborrow().init_todos(),
    );
    out.set_category(&value.category);
    out.set_stage(&value.stage);
    Ok(())
}

fn selected_reply(
    value: &proto::AssetSelection,
    mut out: wire::asset_selection::Builder<'_>,
) -> Result<()> {
    out.set_origin(value.origin.try_into()?);
    out.set_asset_id(&value.asset_id);
    let mut aliases = out.init_aliases(value.aliases.len().try_into()?);
    for (index, alias) in value.aliases.iter().enumerate() {
        aliases.set(index as u32, alias);
    }
    Ok(())
}

pub(super) fn request_reply(
    value: &proto::WriteRequest,
    mut out: wire::write_request::Builder<'_>,
) -> Result<()> {
    out.set_version(1);
    out.set_digest(&digest());
    out.set_card_id(&value.card_id);
    out.set_draft_id(&value.draft_id);
    out.set_operation(&value.operation_id);
    out.set_expected_generation(value.expected_generation);
    out.set_source_revision(value.source_revision);
    out.set_source_kind(value.source_kind.try_into()?);
    out.set_commit_operation(&value.commit_operation);
    out.set_capture_scope(&value.capture_scope);
    out.set_capture_events(value.capture_events);
    out.set_predecessor_operation(&value.predecessor_operation);
    out.set_predecessor_digest(&value.predecessor_sha256);
    values_reply(
        value.values.as_ref().ok_or("draft values missing")?,
        out.reborrow().init_values(),
    )?;
    let mut assets = out.init_assets(value.assets.len().try_into()?);
    for (index, asset) in value.assets.iter().enumerate() {
        selected_reply(asset, assets.reborrow().get(index as u32))?;
    }
    Ok(())
}

pub(super) fn parent_link_reply(
    value: &proto::ParentLink,
    mut out: wire::parent_link::Builder<'_>,
) {
    out.set_parent_draft_id(&value.parent_draft_id);
    out.set_parent_generation(value.parent_generation);
    out.set_parent_save_operation(&value.parent_save_operation);
    out.set_parent_request_sha256(&value.parent_request_sha256);
    out.set_committed_operation(&value.committed_operation);
    out.set_committed_sha256(&value.committed_sha256);
    out.set_child_operation(&value.child_operation);
}

fn retirement_reply(
    value: &proto::ParentRetirement,
    mut out: wire::parent_retirement::Builder<'_>,
) {
    out.set_child_draft_id(&value.child_draft_id);
    out.set_child_operation(&value.child_operation);
    out.set_operation(&value.operation_id);
    out.set_parent_generation(value.parent_generation);
}

pub(super) fn record_reply(
    record: &editor_draft::EditorDraftRecord,
    mut out: wire::record::Builder<'_>,
) -> Result<()> {
    let slot = &record.slot;
    let request = slot.request.as_ref().ok_or("draft request missing")?;
    request_reply(request, out.reborrow().init_request())?;
    out.set_request_sha256(&Sha256::digest(request.encode_to_vec()));
    out.set_discard_operation(&slot.discard_operation);
    out.set_generation(slot.generation);
    out.set_active(slot.active);
    out.set_current_generation(record.current_generation);
    out.set_current_active(record.current_active);
    out.set_repeated(record.repeated);
    if request.source_kind == 0 {
        let source = CardRecord::decode(&slot.source_card)?;
        out.set_source_format(source.summary().format_version);
        out.set_source_revision(source.summary().revision);
        out.set_source_sha256(&Sha256::digest(&slot.source_card));
    } else {
        out.set_source_format(0);
        out.set_source_revision(0);
        out.set_source_sha256(&[]);
    }
    if !slot.predecessor_card.is_empty() {
        let predecessor = CardRecord::decode(&slot.predecessor_card)?;
        out.set_predecessor_revision(predecessor.summary().revision);
        out.set_predecessor_sha256(&Sha256::digest(&slot.predecessor_card));
    } else {
        out.set_predecessor_revision(0);
        out.set_predecessor_sha256(&[]);
    }
    let mut assets = out.reborrow().init_assets(slot.assets.len().try_into()?);
    for (index, asset) in slot.assets.iter().enumerate() {
        let mut item = assets.reborrow().get(index as u32);
        selected_reply(
            asset
                .selection
                .as_ref()
                .ok_or("draft asset selection missing")?,
            item.reborrow().init_selection(),
        )?;
        item.set_name(&asset.display_name);
        item.set_media_type(&asset.media_type);
        item.set_bytes(asset.byte_length);
        item.set_sha256(&asset.sha256);
    }
    if let Some(link) = &slot.parent_link {
        parent_link_reply(link, out.reborrow().init_parent_link());
    }
    if let Some(link) = &slot.resume_link {
        let mut value = out.reborrow().init_resume_link();
        value.set_parent_draft_id(&link.parent_draft_id);
        value.set_parent_generation(link.parent_generation);
        value.set_parent_save_operation(&link.parent_save_operation);
        value.set_parent_request_sha256(&link.parent_request_sha256);
        value.set_parent_business_operation(&link.parent_business_operation);
        value.set_retirement_operation(&link.retirement_operation);
    }
    if let Some(retirement) = &slot.retirement {
        retirement_reply(retirement, out.reborrow().init_retirement());
    }
    Ok(())
}

pub(super) fn envelope(value: DraftEnvelope<'_>) -> Result<Vec<u8>> {
    let DraftEnvelope {
        kind,
        card,
        draft,
        operation,
        expected_generation,
        record,
        summaries,
        asset,
    } = value;
    let mut message = Builder::new_default();
    {
        let mut out = message.init_root::<wire::envelope::Builder>();
        out.set_version(1);
        out.set_digest(&digest());
        out.set_kind(kind);
        out.set_card_id(card);
        out.set_draft_id(draft);
        out.set_operation(operation);
        out.set_expected_generation(expected_generation);
        if let Some(record) = record {
            record_reply(record, out.reborrow().init_record())?;
        }
        if kind == wire::ResultKind::List {
            let mut list = out.reborrow().init_summaries(summaries.len().try_into()?);
            for (index, summary) in summaries.iter().enumerate() {
                let mut item = list.reborrow().get(index as u32);
                item.set_card_id(&summary.card_id);
                item.set_draft_id(&summary.draft_id);
                item.set_generation(summary.generation);
                item.set_active(summary.active);
            }
        }
        if let Some(asset) = asset {
            let mut item = out.init_asset();
            item.set_id(&asset.id);
            item.set_name(&asset.name);
            item.set_kind(&asset.kind);
            item.set_bytes(asset.bytes);
        }
    }
    let bytes = serialize::write_message_to_words(&message);
    if bytes.len() > MAX_ENVELOPE {
        return Err("editor draft envelope budget".into());
    }
    Ok(bytes)
}

pub(super) fn lineages_envelope(
    lineages: &[editor_draft::EditorDraftLineage],
    request_cursor: &str,
    request_limit: u32,
    next_cursor: &str,
) -> Result<Vec<u8>> {
    let mut message = Builder::new_default();
    {
        let mut out = message.init_root::<wire::envelope::Builder>();
        out.set_version(1);
        out.set_digest(&digest());
        out.set_kind(wire::ResultKind::Lineages);
        out.set_card_id("");
        out.set_draft_id("");
        out.set_operation("");
        out.set_expected_generation(0);
        out.set_request_cursor(request_cursor);
        out.set_request_limit(request_limit);
        out.set_next_cursor(next_cursor);
        let mut items = out.init_lineages(lineages.len().try_into()?);
        for (index, lineage) in lineages.iter().enumerate() {
            let mut item = items.reborrow().get(index as u32);
            item.set_card_id(&lineage.card_id);
            item.set_child_draft_id(&lineage.child_draft_id);
            item.set_child_generation(lineage.child_generation);
            item.set_child_active(lineage.child_active);
            item.set_parent_generation(lineage.parent_generation);
            item.set_parent_active(lineage.parent_active);
            parent_link_reply(&lineage.link, item.reborrow().init_parent_link());
            item.set_cursor(&lineage.cursor);
        }
    }
    let bytes = serialize::write_message_to_words(&message);
    if bytes.len() > MAX_ENVELOPE {
        return Err("editor draft lineage envelope budget".into());
    }
    Ok(bytes)
}

pub(super) fn archive_envelope(
    card: &str,
    draft: &str,
    operation: &str,
    generation: u64,
    archive: Option<&editor_draft::EditorDraftArchive>,
) -> Result<Vec<u8>> {
    let mut message = Builder::new_default();
    let mut out = message.init_root::<wire::envelope::Builder>();
    out.set_version(1);
    out.set_digest(&digest());
    out.set_kind(wire::ResultKind::Archive);
    out.set_card_id(card);
    out.set_draft_id(draft);
    out.set_operation(operation);
    out.set_expected_generation(generation);
    if let Some(value) = archive {
        let mut item = out.init_archive();
        item.set_card_id(&value.card_id);
        item.set_draft_id(&value.draft_id);
        item.set_generation(value.generation);
        item.set_request_sha256(&value.request_sha256);
        item.set_slot_sha256(&value.slot_sha256);
        item.set_operation(&value.operation);
        item.set_repeated(value.repeated);
        item.set_archive_version(value.version);
        item.set_archive_sha256(&value.archive_sha256);
        item.set_legacy_auxiliary_count(value.legacy_auxiliary_count);
    }
    Ok(serialize::write_message_to_words(&message))
}

fn maintenance_request_reply(
    value: &editor_draft::EditorDraftArchiveMaintenanceRequest,
    mut out: wire::archive_maintenance_request::Builder<'_>,
) {
    out.set_version(1);
    out.set_digest(&digest());
    out.set_card_id(&value.card_id);
    out.set_draft_id(&value.draft_id);
    out.set_generation(value.generation);
    out.set_request_sha256(&value.request_sha256);
    out.set_archive_operation(&value.archive_operation);
    out.set_archive_sha256(&value.archive_sha256);
    out.set_operation(&value.operation);
}

pub(super) fn maintenance_envelope(
    card: &str,
    draft: &str,
    operation: &str,
    generation: u64,
    receipt: Option<&editor_draft::EditorDraftArchiveMaintenance>,
) -> Result<Vec<u8>> {
    let mut message = Builder::new_default();
    let mut out = message.init_root::<wire::envelope::Builder>();
    out.set_version(1);
    out.set_digest(&digest());
    out.set_kind(wire::ResultKind::ArchiveMaintenance);
    out.set_card_id(card);
    out.set_draft_id(draft);
    out.set_operation(operation);
    out.set_expected_generation(generation);
    if let Some(receipt) = receipt {
        let mut item = out.init_archive_maintenance();
        maintenance_request_reply(&receipt.request, item.reborrow().init_request());
        item.set_auxiliary_count(receipt.auxiliary_count);
        item.set_auxiliary_bytes(receipt.auxiliary_bytes);
        item.set_auxiliary_sha256(&receipt.auxiliary_sha256);
        item.set_repeated(receipt.repeated);
    }
    Ok(serialize::write_message_to_words(&message))
}

pub(super) fn history_envelope(
    page: &editor_draft::EditorDraftHistoryPage,
    cursor: &str,
    limit: u32,
) -> Result<Vec<u8>> {
    let mut message = Builder::new_default();
    let mut out = message.init_root::<wire::envelope::Builder>();
    out.set_version(1);
    out.set_digest(&digest());
    out.set_kind(wire::ResultKind::History);
    out.set_card_id("");
    out.set_draft_id("");
    out.set_operation("");
    out.set_request_cursor(cursor);
    out.set_request_limit(limit);
    out.set_next_cursor(&page.next_cursor);
    out.set_unarchived_count(page.unarchived);
    out.set_archived_count(page.archived);
    out.set_archived_bytes(page.archived_bytes);
    let mut rows = out.init_history(page.rows.len().try_into()?);
    for (index, row) in page.rows.iter().enumerate() {
        let mut item = rows.reborrow().get(index as u32);
        item.set_card_id(&row.card_id);
        item.set_draft_id(&row.draft_id);
        item.set_generation(row.generation);
        item.set_request_sha256(&row.request_sha256);
        item.set_archive_operation(&row.archive_operation);
        item.set_cursor(&row.cursor);
        item.set_title(&row.title);
        item.set_preview(&row.preview);
    }
    Ok(serialize::write_message_to_words(&message))
}

fn proposal_summary_reply(
    value: &editor_draft::HandoffProposalRecord,
    mut out: wire::handoff_proposal_summary::Builder<'_>,
) {
    use editor_draft::HandoffProposalStatus;
    out.set_card_id(&value.request.card_id);
    out.set_parent_draft_id(&value.parent_link.parent_draft_id);
    out.set_child_draft_id(&value.request.draft_id);
    out.set_child_operation(&value.request.operation_id);
    out.set_retirement_operation(&value.retirement_operation);
    out.set_revision(value.revision);
    out.set_status(match value.status {
        HandoffProposalStatus::Pending => 0,
        HandoffProposalStatus::ChildCommitted => 1,
        HandoffProposalStatus::ParentRetired => 2,
        HandoffProposalStatus::Cancelled => 3,
        HandoffProposalStatus::Conflict => 4,
    });
    out.set_parent_generation(value.parent_generation);
    out.set_parent_active(value.parent_active);
    out.set_child_generation(value.child_generation);
    out.set_child_active(value.child_active);
    out.set_cursor(&value.cursor);
}

pub(super) fn proposal_envelope(value: ProposalEnvelope<'_>) -> Result<Vec<u8>> {
    let ProposalEnvelope {
        kind,
        card,
        parent,
        operation,
        record,
        summaries,
        request_cursor,
        request_limit,
        next_cursor,
    } = value;
    let mut message = Builder::new_default();
    {
        let mut out = message.init_root::<wire::envelope::Builder>();
        out.set_version(1);
        out.set_digest(&digest());
        out.set_kind(kind);
        out.set_card_id(card);
        out.set_draft_id(parent);
        out.set_operation(operation);
        out.set_expected_generation(0);
        if kind == wire::ResultKind::HandoffProposals {
            out.set_request_cursor(request_cursor);
            out.set_request_limit(request_limit);
            out.set_next_cursor(next_cursor);
        }
        if let Some(value) = record {
            let mut item = out.reborrow().init_handoff_proposal();
            let mut proposal = item.reborrow().init_proposal();
            proposal.set_version(1);
            proposal.set_digest(&digest());
            request_reply(&value.request, proposal.reborrow().init_request())?;
            parent_link_reply(&value.parent_link, proposal.reborrow().init_parent_link());
            proposal.set_retirement_operation(&value.retirement_operation);
            proposal_summary_reply(value, item.init_summary());
        }
        if kind == wire::ResultKind::HandoffProposals {
            let mut list = out.init_handoff_proposal_summaries(summaries.len().try_into()?);
            for (index, summary) in summaries.iter().enumerate() {
                proposal_summary_reply(summary, list.reborrow().get(index as u32));
            }
        }
    }
    let bytes = serialize::write_message_to_words(&message);
    if bytes.len() > MAX_ENVELOPE {
        return Err("editor draft proposal envelope budget".into());
    }
    Ok(bytes)
}
