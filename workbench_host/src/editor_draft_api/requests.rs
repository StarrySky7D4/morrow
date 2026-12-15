//! Decode the bounded request frames and validate their wire identity.

use super::{MAX_WRITE_FRAME, digest, text, wire};
use crate::{Result, editor_draft};
use capnp::{message::ReaderOptions, serialize};
use editor_draft::model::{proto, validate_request};
use std::io::Cursor;

fn text_value(value: wire::text_value::Reader<'_>) -> Result<proto::TextValue> {
    Ok(proto::TextValue {
        text: text(value.get_text())?,
        selection_base: value.get_selection_base(),
        selection_extent: value.get_selection_extent(),
        affinity: value.get_affinity().into(),
        directional: value.get_directional(),
        composing_start: value.get_composing_start(),
        composing_end: value.get_composing_end(),
    })
}

fn values(value: wire::values::Reader<'_>) -> Result<proto::Values> {
    if !value.has_title()
        || !value.has_description()
        || !value.has_hypothesis()
        || !value.has_conclusion()
        || !value.has_todos()
    {
        return Err("editor draft text fields missing".into());
    }
    Ok(proto::Values {
        title: Some(text_value(value.get_title()?)?),
        description: Some(text_value(value.get_description()?)?),
        hypothesis: Some(text_value(value.get_hypothesis()?)?),
        conclusion: Some(text_value(value.get_conclusion()?)?),
        todos: Some(text_value(value.get_todos()?)?),
        category: text(value.get_category())?,
        stage: text(value.get_stage())?,
    })
}

fn selected(value: wire::asset_selection::Reader<'_>) -> Result<proto::AssetSelection> {
    let aliases = value.get_aliases()?;
    if aliases.len() > 8 {
        return Err("editor draft alias count".into());
    }
    Ok(proto::AssetSelection {
        origin: u32::from(value.get_origin()),
        asset_id: text(value.get_asset_id())?,
        aliases: aliases.iter().map(text).collect::<Result<Vec<_>>>()?,
    })
}

fn decode_request(value: wire::write_request::Reader<'_>) -> Result<proto::WriteRequest> {
    if value.get_version() != 1 || value.get_digest()? != digest() {
        return Err("editor draft wire contract mismatch".into());
    }
    if !value.has_values() {
        return Err("editor draft values missing".into());
    }
    let assets = value.get_assets()?;
    if assets.len() > 20 {
        return Err("editor draft asset count".into());
    }
    let request = proto::WriteRequest {
        schema_version: 1,
        card_id: text(value.get_card_id())?,
        draft_id: text(value.get_draft_id())?,
        operation_id: text(value.get_operation())?,
        expected_generation: value.get_expected_generation(),
        source_revision: value.get_source_revision(),
        source_kind: u32::from(value.get_source_kind()),
        commit_operation: text(value.get_commit_operation())?,
        capture_scope: text(value.get_capture_scope())?,
        capture_events: value.get_capture_events(),
        predecessor_operation: text(value.get_predecessor_operation())?,
        predecessor_sha256: value.get_predecessor_digest()?.to_vec(),
        values: Some(values(value.get_values()?)?),
        assets: assets.iter().map(selected).collect::<Result<Vec<_>>>()?,
    };
    validate_request(&request)?;
    Ok(request)
}

pub(crate) fn decode_write(bytes: &[u8]) -> Result<proto::WriteRequest> {
    if bytes.is_empty() || bytes.len() > MAX_WRITE_FRAME {
        return Err("editor draft wire frame budget".into());
    }
    let mut cursor = Cursor::new(bytes);
    let message = serialize::read_message(
        &mut cursor,
        ReaderOptions {
            traversal_limit_in_words: Some(4 * 1024 * 1024),
            nesting_limit: 20,
        },
    )?;
    if cursor.position() != bytes.len() as u64 {
        return Err("trailing editor draft wire bytes".into());
    }
    let request = decode_request(message.get_root::<wire::write_request::Reader>()?)?;
    if request.assets.iter().any(|asset| asset.origin == 4) {
        return Err("parent pins require the explicit handoff upload".into());
    }
    Ok(request)
}

pub(super) fn decode_parent_link(
    value: wire::parent_link::Reader<'_>,
) -> Result<proto::ParentLink> {
    Ok(proto::ParentLink {
        parent_draft_id: text(value.get_parent_draft_id())?,
        parent_generation: value.get_parent_generation(),
        parent_save_operation: text(value.get_parent_save_operation())?,
        parent_request_sha256: value.get_parent_request_sha256()?.to_vec(),
        committed_operation: text(value.get_committed_operation())?,
        committed_sha256: value.get_committed_sha256()?.to_vec(),
        child_operation: text(value.get_child_operation())?,
    })
}

pub(crate) fn decode_resume(bytes: &[u8]) -> Result<(proto::WriteRequest, proto::ResumeLink)> {
    if bytes.is_empty() || bytes.len() > MAX_WRITE_FRAME {
        return Err("editor draft resume wire frame budget".into());
    }
    let mut cursor = Cursor::new(bytes);
    let message = serialize::read_message(
        &mut cursor,
        ReaderOptions {
            traversal_limit_in_words: Some(4 * 1024 * 1024),
            nesting_limit: 20,
        },
    )?;
    if cursor.position() != bytes.len() as u64 {
        return Err("trailing editor draft resume bytes".into());
    }
    let value = message.get_root::<wire::resume_request::Reader>()?;
    if value.get_version() != 1
        || value.get_digest()? != digest()
        || !value.has_request()
        || !value.has_resume_link()
    {
        return Err("editor draft resume contract or identity missing".into());
    }
    let request = decode_request(value.get_request()?)?;
    let value = value.get_resume_link()?;
    let link = proto::ResumeLink {
        parent_draft_id: text(value.get_parent_draft_id())?,
        parent_generation: value.get_parent_generation(),
        parent_save_operation: text(value.get_parent_save_operation())?,
        parent_request_sha256: value.get_parent_request_sha256()?.to_vec(),
        parent_business_operation: text(value.get_parent_business_operation())?,
        retirement_operation: text(value.get_retirement_operation())?,
    };
    editor_draft::model::validate_resume_link(&request, &link)?;
    if request.expected_generation != 0 {
        return Err("resume requires first child generation".into());
    }
    Ok((request, link))
}

pub(crate) fn decode_handoff(bytes: &[u8]) -> Result<(proto::WriteRequest, proto::ParentLink)> {
    if bytes.is_empty() || bytes.len() > MAX_WRITE_FRAME {
        return Err("editor draft handoff wire frame budget".into());
    }
    let mut cursor = Cursor::new(bytes);
    let message = serialize::read_message(
        &mut cursor,
        ReaderOptions {
            traversal_limit_in_words: Some(4 * 1024 * 1024),
            nesting_limit: 20,
        },
    )?;
    if cursor.position() != bytes.len() as u64 {
        return Err("trailing editor draft handoff wire bytes".into());
    }
    let value = message.get_root::<wire::handoff_request::Reader>()?;
    if value.get_version() != 1 || value.get_digest()? != digest() {
        return Err("editor draft handoff wire contract mismatch".into());
    }
    if !value.has_request() || !value.has_parent_link() {
        return Err("editor draft handoff identity missing".into());
    }
    let request = decode_request(value.get_request()?)?;
    let link = decode_parent_link(value.get_parent_link()?)?;
    editor_draft::model::validate_parent_link(&request, &link)?;
    Ok((request, link))
}

pub(crate) fn decode_proposal(
    bytes: &[u8],
) -> Result<(proto::WriteRequest, proto::ParentLink, String)> {
    if bytes.is_empty() || bytes.len() > MAX_WRITE_FRAME {
        return Err("editor draft proposal wire frame budget".into());
    }
    let mut cursor = Cursor::new(bytes);
    let message = serialize::read_message(
        &mut cursor,
        ReaderOptions {
            traversal_limit_in_words: Some(4 * 1024 * 1024),
            nesting_limit: 20,
        },
    )?;
    if cursor.position() != bytes.len() as u64 {
        return Err("trailing editor draft proposal wire bytes".into());
    }
    let value = message.get_root::<wire::handoff_proposal::Reader>()?;
    if value.get_version() != 1 || value.get_digest()? != digest() {
        return Err("editor draft proposal wire contract mismatch".into());
    }
    if !value.has_request() || !value.has_parent_link() {
        return Err("editor draft proposal identity missing".into());
    }
    let request = decode_request(value.get_request()?)?;
    let link = decode_parent_link(value.get_parent_link()?)?;
    editor_draft::model::validate_parent_link(&request, &link)?;
    let retirement = text(value.get_retirement_operation())?;
    if retirement.is_empty() {
        return Err("editor draft proposal retirement operation missing".into());
    }
    Ok((request, link, retirement))
}

pub(super) fn decode_maintenance(
    bytes: &[u8],
) -> Result<editor_draft::EditorDraftArchiveMaintenanceRequest> {
    if bytes.is_empty() || bytes.len() > 4096 {
        return Err("draft maintenance request budget".into());
    }
    let mut cursor = Cursor::new(bytes);
    let message = serialize::read_message(
        &mut cursor,
        ReaderOptions {
            traversal_limit_in_words: Some(1024),
            nesting_limit: 12,
        },
    )?;
    if cursor.position() != bytes.len() as u64 {
        return Err("draft maintenance trailing bytes".into());
    }
    let value = message.get_root::<wire::archive_maintenance_request::Reader<'_>>()?;
    if value.get_version() != 1 || value.get_digest()? != digest() {
        return Err("draft maintenance schema changed".into());
    }
    Ok(editor_draft::EditorDraftArchiveMaintenanceRequest {
        card_id: text(value.get_card_id())?,
        draft_id: text(value.get_draft_id())?,
        generation: value.get_generation(),
        request_sha256: value.get_request_sha256()?.to_vec(),
        archive_operation: text(value.get_archive_operation())?,
        archive_sha256: value.get_archive_sha256()?.to_vec(),
        operation: text(value.get_operation())?,
    })
}
