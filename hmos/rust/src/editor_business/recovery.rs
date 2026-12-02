//! Read original save intents through the same transactional authority used by
//! the editor. Resuming never publishes a newer draft or creates another save.
use super::*;
use crate::{editor_handoff as handoff, editor_intent as intent};
use morrow_core::transaction::Lookup;
use morrow_editor_draft_model::intent_proto::Slot;
use serde_json::json;

pub(crate) const ABANDONED: &str = "abandoned_issued";
pub(crate) const ACKNOWLEDGED: &str = "acknowledged_saved";
const PAGE_ROWS: usize = 16;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct Command {
    step: String,
    after: String,
    proof: Option<intent::Proof>,
    observed: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
enum Status {
    Pending,
    Committed,
    Conflict,
    Abandoned,
    Confirmed,
    Handoff,
}

#[derive(Debug, Serialize)]
struct Row {
    proof: intent::Proof,
    card_id: String,
    title: String,
    status: Status,
}

#[derive(Debug, Serialize)]
struct Page {
    rows: Vec<Row>,
    next_after: String,
}

#[derive(Debug, Serialize)]
struct Content {
    title: String,
    description: String,
    revision: String,
    deleted: bool,
}

#[derive(Debug, Serialize)]
struct Detail {
    row: Row,
    observed: String,
    can_abandon: bool,
    newer_draft: bool,
    source_revision: String,
    committed_revision: String,
    values: draft_bridge::Values,
    current: Option<Content>,
}

#[derive(Debug, Serialize)]
pub(crate) struct View {
    page: Option<Page>,
    detail: Option<Detail>,
}

struct Snapshot {
    first: Slot,
    live: Slot,
    parent: draft_proto::Slot,
    row: Row,
    observed: String,
    can_abandon: bool,
    newer_draft: bool,
    source_revision: u64,
    committed_revision: Option<u64>,
    original: draft_proto::Values,
    current: Option<CardRecord>,
}

fn operation(p: &intent::Proof, purpose: &str) -> String {
    let domain = format!(
        "morrow.hmos.editor-save-recovery.v1\0{}\0{purpose}",
        p.intent_id
    );
    format!("hmos-save-recovery-{}", hex(&hash(domain.as_bytes())))
}

fn resolution(first: &Slot, disposition: &str) -> intent::CloseLiteral {
    let proof = intent::proof(first);
    // Use the original business operation for abandonment. The Core transaction
    // reserves this operation in the same write that closes its intent. A save
    // already admitted by another connection must therefore win or lose that
    // same unique operation, even if it read the issued intent before us.
    let operation_id = if disposition == ABANDONED {
        first.business_operation.clone()
    } else {
        operation(&proof, "acknowledge-inactive")
    };
    intent::CloseLiteral {
        schema_version: 1,
        intent: proof,
        expected_generation: "2".into(),
        operation_id,
        disposition: disposition.into(),
        parent: None,
        plan_operation: String::new(),
    }
}

pub(crate) fn is_resolution(disposition: &str) -> bool {
    matches!(disposition, ABANDONED | ACKNOWLEDGED)
}

pub(crate) fn validate_resolution(first: &Slot, live: &Slot) -> Result<()> {
    let expected = resolution(first, &live.close_disposition);
    let (save, inspect) = intent::plans(first)?;
    if live.generation != 3
        || live.active
        || live.prepared_record_sha256 != intent::digest(&first.encode_to_vec())
        || live.save_request_json != save
        || live.inspect_request_json != inspect
        || live.mutation_operation != expected.operation_id
        || live.close_request_json != serde_json::to_string(&expected).map_err(err)?
        || !live.close_plan_operation.is_empty()
        || !live.handoff_request_json.is_empty()
        || !live.retirement_request_json.is_empty()
        || !live.plan_operation.is_empty()
        || !live.plan_assets.is_empty()
    {
        return Err("EditorRecoveryResolutionChanged".into());
    }
    Ok(())
}

fn candidate(slot: &Slot) -> bool {
    slot.active && slot.handoff_request_json.is_empty() && matches!(slot.phase, 0 | 1 | 4)
}

fn observe(engine: &Engine, proof: &intent::Proof) -> Result<Snapshot> {
    let host = &engine.host;
    let (first, live) = intent::immutable(host, proof)?;
    if intent::history(host, &proof.intent_id, &live.mutation_operation)?.as_ref() != Some(&live) {
        return Err("EditorRecoveryIntentReceiptChanged".into());
    }
    let submission = parse(&first.request_json)?;
    let publication = intent::publication_record(engine, &first)?.slot;
    let r = publication
        .request
        .as_ref()
        .ok_or("EditorRecoveryPublicationMissing")?;
    let parent = editor_draft::draft_card(host, &first.card_id, &r.draft_id)?
        .ok_or("EditorRecoveryDraftMissing")?;
    let current = host.store_local().card(&first.card_id).map_err(err)?;
    let lookup = host
        .store_local()
        .lookup(&first.business_operation)
        .map_err(err)?;
    let abandoned = live.phase == 2 && matches!(live.close_disposition.as_str(), "" | ABANDONED);
    let committed_revision = match &lookup {
        Lookup::Committed(receipt) if receipt.card_id == first.card_id => {
            Some(intent_result(host, &first)?.summary().revision)
        }
        _ => None,
    };
    let absent = matches!(lookup, Lookup::Absent);
    let base = unhex(&submission.business.source)?;
    let source_matches = if submission.mode == Mode::Create {
        current.is_none()
    } else {
        current.as_ref().is_some_and(|card| card.encode() == base)
    };
    let status = if abandoned {
        if committed_revision.is_some() {
            return Err("EditorRecoveryAbandonedCommitConflict".into());
        }
        Status::Abandoned
    } else if !live.handoff_request_json.is_empty() {
        Status::Handoff
    } else if live.phase == 2 && committed_revision.is_some() {
        Status::Confirmed
    } else if candidate(&live) && committed_revision.is_some() {
        Status::Committed
    } else if candidate(&live) && live.phase != 4 {
        if absent && source_matches && parent.active {
            Status::Pending
        } else {
            Status::Conflict
        }
    } else {
        return Err("EditorRecoveryIntentState".into());
    };
    let can_abandon = absent && live.active && matches!(live.phase, 0 | 1);
    let newer_draft =
        status == Status::Committed && live.phase == 1 && parent.active && parent != publication;
    let mut binding = Sha256::new();
    binding.update(b"morrow.hmos.editor-save-recovery.observation.v1\0");
    binding.update(hash(&live.encode_to_vec()));
    binding.update(hash(&parent.encode_to_vec()));
    binding.update(
        current
            .as_ref()
            .map_or([0; 32], |card| hash(&card.encode())),
    );
    match lookup {
        Lookup::Absent => binding.update([0]),
        Lookup::Committed(receipt) => {
            binding.update([1]);
            binding.update(receipt.revision.to_le_bytes());
            frame(&mut binding, receipt.card_id.as_bytes());
            binding.update(receipt.content_sha256);
        }
    }
    let row = Row {
        proof: proof.clone(),
        card_id: first.card_id.clone(),
        title: submission.business.title.chars().take(120).collect(),
        status,
    };
    Ok(Snapshot {
        first,
        live,
        parent,
        row,
        observed: hex(&binding.finalize()),
        can_abandon,
        newer_draft,
        source_revision: r.source_revision,
        committed_revision,
        original: r.values.clone().ok_or("EditorRecoveryValuesMissing")?,
        current,
    })
}

fn detail(snapshot: Snapshot) -> Result<Detail> {
    let current = snapshot
        .current
        .as_ref()
        .map(|record| {
            let view = card_view(record)?;
            Ok::<Content, String>(Content {
                title: view.title,
                description: view.description,
                revision: view.revision,
                deleted: view.deleted,
            })
        })
        .transpose()?;
    Ok(Detail {
        row: snapshot.row,
        observed: snapshot.observed,
        can_abandon: snapshot.can_abandon,
        newer_draft: snapshot.newer_draft,
        source_revision: snapshot.source_revision.to_string(),
        committed_revision: snapshot
            .committed_revision
            .map_or_else(String::new, |revision| revision.to_string()),
        values: (&snapshot.original).into(),
        current,
    })
}

fn page(engine: &Engine, after: &str) -> Result<Page> {
    if !after.is_empty() {
        intent::identity(after)?;
        if !after.starts_with(intent::PREFIX) {
            return Err("EditorRecoveryCursor".into());
        }
    }
    let mut items = intent::all(&engine.host)?
        .into_iter()
        .filter(candidate)
        .map(|slot| intent::first_of(&slot).map(|first| intent::proof(&first)))
        .filter(|result| {
            result
                .as_ref()
                .map_or(true, |proof| proof.intent_id.as_str() > after)
        });
    let mut rows = Vec::new();
    for proof in items.by_ref().take(PAGE_ROWS) {
        rows.push(observe(engine, &proof?)?.row);
    }
    let next_after = if items.next().transpose()?.is_some() {
        rows.last()
            .ok_or("EditorRecoveryPageEmpty")?
            .proof
            .intent_id
            .clone()
    } else {
        String::new()
    };
    Ok(Page { rows, next_after })
}

fn resume(engine: &mut Engine, snapshot: &Snapshot) -> Result<()> {
    let wire = if snapshot.live.phase == 0 {
        intent::issue(
            engine,
            intent::Issue {
                intent: snapshot.row.proof.clone(),
                expected_generation: "1".into(),
            },
        )?;
        intent::plans(&snapshot.first)?.0
    } else {
        snapshot.live.save_request_json.clone()
    };
    let mut request: Request = serde_json::from_str(&wire).map_err(err)?;
    request.transport_json = wire;
    super::execute(engine, request)?;
    Ok(())
}

fn finish_without_retiring(
    engine: &mut Engine,
    mut snapshot: Snapshot,
    disposition: &str,
) -> Result<()> {
    let closing = resolution(&snapshot.first, disposition);
    let live = &mut snapshot.live;
    live.phase = 2;
    live.generation = 3;
    live.active = false;
    live.active_bytes = 0;
    live.close_request_json = serde_json::to_string(&closing).map_err(err)?;
    live.close_disposition = closing.disposition;
    live.mutation_operation = closing.operation_id;
    intent::preflight(engine, &snapshot.first, live)?;
    intent::write(engine, live, 2)
}

fn abandon(engine: &mut Engine, snapshot: Snapshot) -> Result<()> {
    if snapshot.live.phase == 0 {
        let proof = &snapshot.row.proof;
        let wire = json!({"schema_version":1,"intent":proof,"expected_generation":"1",
            "operation_id":operation(proof, "cancel-prepared"),"disposition":"cancel_prepared"});
        intent::close(
            engine,
            intent::Close {
                request_json: serde_json::to_string(&wire).map_err(err)?,
            },
        )?;
        Ok(())
    } else {
        finish_without_retiring(engine, snapshot, ABANDONED)
    }
}

fn acknowledge(engine: &mut Engine, snapshot: Snapshot) -> Result<()> {
    if snapshot.live.phase == 4 {
        let wire = snapshot.live.close_request_json;
        let request = serde_json::from_str(&wire).map_err(err)?;
        handoff::close(engine, &wire, request)?;
        return Ok(());
    }
    if !snapshot.parent.active {
        return finish_without_retiring(engine, snapshot, ACKNOWLEDGED);
    }
    let proof = &snapshot.row.proof;
    let p = snapshot
        .parent
        .request
        .as_ref()
        .ok_or("EditorRecoveryDraftRequestMissing")?;
    let parent = handoff::DraftProof {
        draft_id: p.draft_id.clone(),
        generation: snapshot.parent.generation.to_string(),
        save_operation: p.operation_id.clone(),
        request_sha256: editor_draft::request_sha256(p),
    };
    if snapshot.newer_draft {
        let revision = snapshot
            .committed_revision
            .ok_or("EditorRecoveryCommitMissing")?;
        let child = draft_bridge::Write::continuation(
            p,
            operation(proof, "draft"),
            operation(proof, "first-child"),
            revision,
        );
        let wire = json!({"schema_version":1,"intent":proof,"parent":parent,"child":child,
            "plan_operation":operation(proof, "plan"),"retirement_operation":operation(proof, "retire")});
        handoff::handoff(engine, &serde_json::to_string(&wire).map_err(err)?)?;
    } else {
        let close = intent::CloseLiteral {
            schema_version: 1,
            intent: proof.clone(),
            expected_generation: "2".into(),
            operation_id: operation(proof, "close"),
            disposition: "saved_exact".into(),
            parent: Some(handoff::CloseParent {
                proof: parent,
                discard_operation: operation(proof, "retire-exact"),
            }),
            plan_operation: String::new(),
        };
        handoff::close(engine, &serde_json::to_string(&close).map_err(err)?, close)?;
    }
    Ok(())
}

pub(crate) fn execute(engine: &mut Engine, mut request: Request) -> Result<Reply> {
    let command = request
        .editor_recovery
        .take()
        .ok_or("EditorRecoveryCommandRequired")?;
    if !route_is_empty(&request) {
        return Err("EditorRecoveryOuterFields".into());
    }
    let view = if command.step == "list" && command.proof.is_none() && command.observed.is_empty() {
        View {
            page: Some(page(engine, &command.after)?),
            detail: None,
        }
    } else {
        if !command.after.is_empty() {
            return Err("EditorRecoveryUnexpectedCursor".into());
        }
        let proof = command.proof.ok_or("EditorRecoveryProofRequired")?;
        let mut snapshot = observe(engine, &proof)?;
        if command.step != "read" || !command.observed.is_empty() {
            if snapshot.observed != command.observed {
                return Err("EditorRecoveryObservationChanged".into());
            }
            match (command.step.as_str(), snapshot.row.status) {
                ("resume", Status::Pending) => resume(engine, &snapshot)?,
                ("abandon", Status::Pending | Status::Conflict) if snapshot.can_abandon => {
                    abandon(engine, snapshot)?
                }
                ("acknowledge", Status::Committed) => acknowledge(engine, snapshot)?,
                _ => return Err("EditorRecoveryStepChanged".into()),
            }
            snapshot = observe(engine, &proof)?;
        }
        View {
            page: None,
            detail: Some(detail(snapshot)?),
        }
    };
    let reply = Reply {
        editor_recovery: Some(view),
        ..Reply::empty(engine.effect)
    };
    if serde_json::to_vec(&reply).map_err(err)?.len() > crate::LIMIT {
        return Err("EditorRecoveryReplyBytesLimit".into());
    }
    Ok(reply)
}
