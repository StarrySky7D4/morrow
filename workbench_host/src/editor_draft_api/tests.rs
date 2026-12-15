use super::replies::{parent_link_reply, record_reply, request_reply};
use super::requests::decode_parent_link;
use super::*;
use capnp::{
    message::{Builder, ReaderOptions},
    serialize,
};
use editor_draft::model::{proto, validate_request};
use prost::Message;
use std::io::Cursor;

fn text_value() -> proto::TextValue {
    proto::TextValue {
        text: "x".repeat(512 * 1024),
        selection_base: 0,
        selection_extent: 0,
        affinity: 0,
        directional: false,
        composing_start: -1,
        composing_end: -1,
    }
}

fn near_limit_request(alias_len: usize) -> proto::WriteRequest {
    let alias = "a".repeat(alias_len);
    proto::WriteRequest {
        schema_version: 1,
        card_id: "card".into(),
        draft_id: "draft".into(),
        operation_id: "save-draft".into(),
        expected_generation: 0,
        source_revision: 1,
        source_kind: 0,
        commit_operation: String::new(),
        capture_scope: String::new(),
        capture_events: 0,
        predecessor_operation: String::new(),
        predecessor_sha256: Vec::new(),
        values: Some(proto::Values {
            title: Some(text_value()),
            description: Some(text_value()),
            hypothesis: Some(text_value()),
            conclusion: Some(text_value()),
            todos: Some(text_value()),
            category: String::new(),
            stage: String::new(),
        }),
        assets: (0..20)
            .map(|i| proto::AssetSelection {
                origin: 0,
                asset_id: format!("asset-{i}"),
                aliases: vec![alias.clone(); 8],
            })
            .collect(),
    }
}

#[test]
fn capnp_write_over_four_mib_still_decodes_when_protobuf_fits() {
    let mut low = 1usize;
    let mut high = 16 * 1024;
    while low < high {
        let mid = (low + high + 1) / 2;
        if near_limit_request(mid).encoded_len() <= editor_draft::model::MAX_BODY_BYTES {
            low = mid;
        } else {
            high = mid - 1;
        }
    }
    let request = near_limit_request(low);
    validate_request(&request).unwrap();
    let mut message = Builder::new_default();
    request_reply(
        &request,
        message.init_root::<wire::write_request::Builder>(),
    )
    .unwrap();
    let bytes = serialize::write_message_to_words(&message);
    assert!(bytes.len() > 4 * 1024 * 1024);
    assert!(bytes.len() <= MAX_WRITE_FRAME);
    assert_eq!(decode_write(&bytes).unwrap(), request);
}
fn small_request() -> proto::WriteRequest {
    let mut request = near_limit_request(0);
    let values = request.values.as_mut().unwrap();
    for value in [
        values.title.as_mut().unwrap(),
        values.description.as_mut().unwrap(),
        values.hypothesis.as_mut().unwrap(),
        values.conclusion.as_mut().unwrap(),
        values.todos.as_mut().unwrap(),
    ] {
        value.text = "raw".into();
    }
    request.assets = vec![proto::AssetSelection {
        origin: 4,
        asset_id: "parent-asset".into(),
        aliases: vec!["original-name".into()],
    }];
    request
}

fn link() -> proto::ParentLink {
    proto::ParentLink {
        parent_draft_id: "parent".into(),
        parent_generation: 1,
        parent_save_operation: "parent-save".into(),
        parent_request_sha256: vec![1; 32],
        committed_operation: "business-commit".into(),
        committed_sha256: vec![2; 32],
        child_operation: "save-draft".into(),
    }
}

fn handoff_frame(request: &proto::WriteRequest, link: &proto::ParentLink) -> Vec<u8> {
    let mut message = Builder::new_default();
    let mut out = message.init_root::<wire::handoff_request::Builder>();
    out.set_version(1);
    out.set_digest(&digest());
    request_reply(request, out.reborrow().init_request()).unwrap();
    parent_link_reply(link, out.reborrow().init_parent_link());
    serialize::write_message_to_words(&message)
}

#[test]
fn handoff_frame_binds_parent_and_rejects_old_upload_origin_four() {
    let request = small_request();
    let link = link();
    let frame = handoff_frame(&request, &link);
    assert_eq!(
        decode_handoff(&frame).unwrap(),
        (request.clone(), link.clone())
    );

    let mut old = Builder::new_default();
    request_reply(&request, old.init_root::<wire::write_request::Builder>()).unwrap();
    assert!(decode_write(&serialize::write_message_to_words(&old)).is_err());

    let mut changed = link.clone();
    changed.parent_request_sha256.pop();
    assert!(decode_handoff(&handoff_frame(&request, &changed)).is_err());
    changed = link;
    changed.child_operation = "other-operation".into();
    assert!(decode_handoff(&handoff_frame(&request, &changed)).is_err());

    let mut wrong_digest = Builder::new_default();
    let mut out = wrong_digest.init_root::<wire::handoff_request::Builder>();
    out.set_version(1);
    out.set_digest(&[7; 32]);
    request_reply(&request, out.reborrow().init_request()).unwrap();
    parent_link_reply(&changed, out.reborrow().init_parent_link());
    assert!(decode_handoff(&serialize::write_message_to_words(&wrong_digest)).is_err());
}

#[test]
fn record_wire_includes_parent_link_and_distinct_retirement_marker() {
    let mut request = small_request();
    request.source_kind = 1;
    request.source_revision = 0;
    request.assets.clear();
    let request_hash = Sha256::digest(request.encode_to_vec());
    let link = link();
    let retirement = proto::ParentRetirement {
        child_draft_id: "descendant".into(),
        child_operation: "descendant-save".into(),
        operation_id: "retire-operation".into(),
        parent_generation: 1,
    };
    let record = editor_draft::EditorDraftRecord {
        slot: proto::Slot {
            request: Some(request),
            parent_link: Some(link.clone()),
            retirement: Some(retirement.clone()),
            ..Default::default()
        },
        current_generation: 2,
        current_active: false,
        repeated: false,
    };
    let mut message = Builder::new_default();
    record_reply(&record, message.init_root::<wire::record::Builder>()).unwrap();
    let bytes = serialize::write_message_to_words(&message);
    let mut cursor = Cursor::new(bytes);
    let decoded = serialize::read_message(&mut cursor, ReaderOptions::default()).unwrap();
    let reply = decoded.get_root::<wire::record::Reader>().unwrap();
    assert!(reply.has_parent_link());
    assert!(reply.has_retirement());
    assert_eq!(reply.get_request_sha256().unwrap(), request_hash.as_slice());
    assert_eq!(
        decode_parent_link(reply.get_parent_link().unwrap()).unwrap(),
        link
    );
    let retired = reply.get_retirement().unwrap();
    assert_eq!(
        text(retired.get_child_draft_id()).unwrap(),
        retirement.child_draft_id
    );
    assert_eq!(
        text(retired.get_child_operation()).unwrap(),
        retirement.child_operation
    );
    assert_eq!(
        text(retired.get_operation()).unwrap(),
        retirement.operation_id
    );
    assert_eq!(
        retired.get_parent_generation(),
        retirement.parent_generation
    );
}

#[test]
fn lineage_page_echoes_cursor_limit_and_full_parent_binding() {
    let cursor = format!("morrow-host-editor-draft-{}", "a".repeat(64));
    let entry = editor_draft::EditorDraftLineage {
        card_id: "card".into(),
        child_draft_id: "draft".into(),
        child_generation: 2,
        child_active: true,
        parent_generation: 3,
        parent_active: false,
        link: link(),
        cursor: cursor.clone(),
    };
    let bytes = lineages_envelope(std::slice::from_ref(&entry), "", 1, &cursor).unwrap();
    let decoded =
        serialize::read_message(&mut Cursor::new(bytes), ReaderOptions::default()).unwrap();
    let page = decoded.get_root::<wire::envelope::Reader>().unwrap();
    assert_eq!(page.get_kind().unwrap(), wire::ResultKind::Lineages);
    assert_eq!(text(page.get_request_cursor()).unwrap(), "");
    assert_eq!(page.get_request_limit(), 1);
    assert_eq!(text(page.get_next_cursor()).unwrap(), cursor);
    let items = page.get_lineages().unwrap();
    assert_eq!(items.len(), 1);
    let item = items.get(0);
    assert_eq!(
        text(item.get_child_draft_id()).unwrap(),
        entry.child_draft_id
    );
    assert_eq!(item.get_child_generation(), entry.child_generation);
    assert_eq!(item.get_child_active(), entry.child_active);
    assert_eq!(item.get_parent_generation(), entry.parent_generation);
    assert_eq!(item.get_parent_active(), entry.parent_active);
    assert_eq!(
        decode_parent_link(item.get_parent_link().unwrap()).unwrap(),
        entry.link
    );
}

#[test]
fn lineage_cursor_rejects_foreign_and_noncanonical_keys() {
    assert!(valid_lineage_cursor(""));
    assert!(valid_lineage_cursor(&format!(
        "morrow-host-editor-draft-{}",
        "a".repeat(64)
    )));
    assert!(!valid_lineage_cursor("morrow-host-editor-draft-a"));
    assert!(!valid_lineage_cursor(&format!(
        "morrow-host-editor-draft-{}",
        "A".repeat(64)
    )));
    assert!(!valid_lineage_cursor(&format!(
        "morrow-host-editor-imports-{}",
        "a".repeat(64)
    )));
}

#[test]
fn proposal_absence_keeps_child_operation_without_page_fields() {
    let bytes = proposal_envelope(ProposalEnvelope {
        kind: wire::ResultKind::Absent,
        card: "card",
        parent: "parent",
        operation: "child-operation",
        record: None,
        summaries: &[],
        request_cursor: "",
        request_limit: 0,
        next_cursor: "",
    })
    .unwrap();
    let decoded =
        serialize::read_message(&mut Cursor::new(bytes), ReaderOptions::default()).unwrap();
    let value = decoded.get_root::<wire::envelope::Reader>().unwrap();
    assert_eq!(value.get_kind().unwrap(), wire::ResultKind::Absent);
    assert_eq!(text(value.get_card_id()).unwrap(), "card");
    assert_eq!(text(value.get_draft_id()).unwrap(), "parent");
    assert_eq!(text(value.get_operation()).unwrap(), "child-operation");
    assert_eq!(value.get_expected_generation(), 0);
    assert!(!value.has_request_cursor());
    assert_eq!(value.get_request_limit(), 0);
    assert!(!value.has_next_cursor());
    assert!(!value.has_handoff_proposal());
}

#[test]
fn proposal_page_of_32_exposes_only_bounded_summaries() {
    let mut request = small_request();
    request
        .values
        .as_mut()
        .unwrap()
        .description
        .as_mut()
        .unwrap()
        .text = "S2".repeat(120000);
    let mut records = Vec::new();
    for index in 0..32 {
        let mut child = request.clone();
        child.operation_id = format!("child-{index}");
        child.draft_id = format!("draft-{index}");
        let mut parent_link = link();
        parent_link.child_operation = child.operation_id.clone();
        records.push(editor_draft::HandoffProposalRecord {
            request: child,
            parent_link,
            retirement_operation: format!("retire-{index}"),
            status: editor_draft::HandoffProposalStatus::Pending,
            revision: 1,
            parent_generation: 1,
            parent_active: true,
            child_generation: 0,
            child_active: false,
            cursor: format!("proposal-{index:02}"),
        });
    }
    let bytes = proposal_envelope(ProposalEnvelope {
        kind: wire::ResultKind::HandoffProposals,
        card: "",
        parent: "",
        operation: "",
        record: None,
        summaries: &records,
        request_cursor: "",
        request_limit: 32,
        next_cursor: "",
    })
    .unwrap();
    assert!(
        bytes.len() < 16 * 1024,
        "summary page included a request body"
    );
    let decoded =
        serialize::read_message(&mut Cursor::new(bytes), ReaderOptions::default()).unwrap();
    let page = decoded.get_root::<wire::envelope::Reader>().unwrap();
    assert_eq!(page.get_request_limit(), 32);
    assert!(!page.has_handoff_proposal());
    let summaries = page.get_handoff_proposal_summaries().unwrap();
    assert_eq!(summaries.len(), 32);
    for (index, summary) in summaries.iter().enumerate() {
        assert_eq!(
            text(summary.get_child_operation()).unwrap(),
            records[index].request.operation_id
        );
        assert_eq!(
            text(summary.get_parent_draft_id()).unwrap(),
            records[index].parent_link.parent_draft_id
        );
        assert_eq!(text(summary.get_cursor()).unwrap(), records[index].cursor);
    }
}
