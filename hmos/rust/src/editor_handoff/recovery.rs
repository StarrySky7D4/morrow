//! Discover and reconcile existing business continuation plans without running
//! the original card save again. All steps use their existing Core receipts.
use super::*;
use morrow_core::transaction::Lookup;

pub(super) const CANCELLED: &str = "handoff_cancelled";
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
    ChildCommitted,
    ParentRetired,
    Closed,
    Cancelled,
    Conflict,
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
struct Detail {
    row: Row,
    observed: String,
    parent_draft_id: String,
    child_draft_id: String,
    child_active: bool,
    can_cancel: bool,
    values: draft_bridge::Values,
    asset_names: Vec<String>,
}

#[derive(Debug, Serialize)]
pub(crate) struct View {
    page: Option<Page>,
    detail: Option<Detail>,
}

struct Snapshot {
    live: intent_proto::Slot,
    detail: Detail,
}

fn operation(p: &intent::Proof, plan: &str, step: &str) -> String {
    let literal = format!(
        "morrow.hmos.handoff-recovery.v1\0{}\0{plan}\0{step}",
        p.intent_id
    );
    format!("hmos-handoff-recovery-{}", hex(&hash(literal.as_bytes())))
}

fn closing(
    p: &intent::Proof,
    live: &intent_proto::Slot,
    step: &str,
    disposition: &str,
) -> intent::CloseLiteral {
    intent::CloseLiteral {
        schema_version: 1,
        intent: p.clone(),
        expected_generation: "3".into(),
        operation_id: operation(p, &live.plan_operation, step),
        disposition: disposition.into(),
        parent: None,
        plan_operation: live.plan_operation.clone(),
    }
}

pub(super) fn validate_cancellation(
    first: &intent_proto::Slot,
    live: &intent_proto::Slot,
) -> Result<()> {
    let request = closing(&intent::proof(first), live, "cancel", CANCELLED);
    if live.active
        || live.generation != 4
        || !live.close_plan_operation.is_empty()
        || live.mutation_operation != request.operation_id
        || live.close_request_json != serde_json::to_string(&request).map_err(err)?
    {
        return Err("HandoffCancellationShape".into());
    }
    Ok(())
}

fn observe(host: &HostRuntime, proof: &intent::Proof) -> Result<Snapshot> {
    let (first, live) = intent::immutable(host, proof)?;
    if live.handoff_request_json.is_empty() {
        return Err("HandoffRecoveryPlanMissing".into());
    }
    let (h, child_request) = parse_handoff(&live.handoff_request_json)?;
    let link = link_for(&first, &h, &child_request, &live.handoff_request_json)?;
    let audited = intent::history(host, &proof.intent_id, &h.plan_operation)?
        .ok_or("HandoffRecoveryPlanReceiptMissing")?;
    if audited.phase != 3
        || audited.handoff_request_json != live.handoff_request_json
        || audited.retirement_request_json != live.retirement_request_json
        || audited.plan_assets != live.plan_assets
        || intent::history(host, &proof.intent_id, &live.mutation_operation)?.as_ref()
            != Some(&live)
    {
        return Err("HandoffRecoveryPlanReceiptChanged".into());
    }
    editor_business::intent_result(host, &first)?;
    let original = parent_history(host, &first.card_id, &h.parent)?;
    let parent = draft::draft_card(host, &first.card_id, &h.parent.draft_id)?
        .ok_or("HandoffRecoveryParentMissing")?;
    let child = draft::draft_card(host, &first.card_id, &child_request.draft_id)?;
    let own_child = child
        .as_ref()
        .filter(|slot| slot.development_business_link.as_ref() == Some(&link));
    if let Some(slot) = own_child {
        verified_first(host, slot)?;
    }
    let free_child_operation = matches!(
        host.store_local()
            .lookup(&child_request.operation_id)
            .map_err(err)?,
        Lookup::Absent
    );
    let parent_unchanged = parent == original;
    let parent_retired = !parent.active
        && parent
            .development_business_retirement
            .as_ref()
            .is_some_and(|marker| {
                marker.operation_id == h.retirement_operation
                    && marker.child_draft_id == child_request.draft_id
                    && marker.business_link.as_ref() == Some(&link)
            });
    if parent_retired {
        verify_slot(host, &parent)?;
    }
    let can_cancel = live.active && live.phase == 3 && parent.active && free_child_operation;
    let child_active = own_child.is_some_and(|slot| slot.active);
    let status = match (live.active, parent_retired, own_child) {
        (false, _, None) if live.close_disposition == CANCELLED => Status::Cancelled,
        (false, true, Some(_)) if live.close_disposition == "handoff_retired" => Status::Closed,
        (false, _, _) => return Err("HandoffRecoveryClosedReceiptChanged".into()),
        (true, true, Some(_)) => Status::ParentRetired,
        (true, false, Some(_)) if parent_unchanged && child_active => Status::ChildCommitted,
        (true, false, None) if parent_unchanged && child.is_none() && free_child_operation => {
            Status::Pending
        }
        _ => Status::Conflict,
    };
    let values = child_request
        .values
        .as_ref()
        .ok_or("HandoffRecoveryValuesMissing")?;
    let mut binding = Sha256::new();
    binding.update(b"morrow.hmos.handoff-recovery.observation.v1\0");
    binding.update(Sha256::digest(live.encode_to_vec()));
    binding.update(Sha256::digest(parent.encode_to_vec()));
    binding.update(
        child
            .as_ref()
            .map_or([0; 32], |slot| Sha256::digest(slot.encode_to_vec()).into()),
    );
    binding.update([u8::from(free_child_operation)]);
    let detail = Detail {
        row: Row {
            proof: proof.clone(),
            card_id: first.card_id,
            title: values
                .title
                .as_ref()
                .map_or_else(String::new, |title| title.text.chars().take(120).collect()),
            status,
        },
        observed: hex(&binding.finalize()),
        parent_draft_id: h.parent.draft_id,
        child_draft_id: child_request.draft_id,
        child_active,
        can_cancel,
        values: values.into(),
        asset_names: live
            .plan_assets
            .iter()
            .map(|pin| pin.display_name.clone())
            .collect(),
    };
    Ok(Snapshot { live, detail })
}

fn page(host: &HostRuntime, after: &str) -> Result<Page> {
    if !after.is_empty() {
        intent::identity(after)?;
        if !after.starts_with(intent::PREFIX) {
            return Err("HandoffRecoveryCursor".into());
        }
    }
    let mut candidates = intent::all(host)?
        .into_iter()
        .filter(|slot| !slot.handoff_request_json.is_empty())
        .map(|slot| intent::first_of(&slot).map(|first| intent::proof(&first)))
        .filter(|result| {
            result
                .as_ref()
                .map_or(true, |proof| proof.intent_id.as_str() > after)
        });
    let mut rows = Vec::new();
    for proof in candidates.by_ref().take(PAGE_ROWS) {
        rows.push(observe(host, &proof?)?.detail.row);
    }
    let next_after = match candidates.next().transpose()? {
        Some(_) => rows
            .last()
            .ok_or("HandoffRecoveryEmptyPage")?
            .proof
            .intent_id
            .clone(),
        None => String::new(),
    };
    Ok(Page { rows, next_after })
}

fn cancel(engine: &mut Engine, proof: &intent::Proof, mut live: intent_proto::Slot) -> Result<()> {
    let request = closing(proof, &live, "cancel", CANCELLED);
    let (first, _) = intent::immutable(&engine.host, proof)?;
    live.close_request_json = serde_json::to_string(&request).map_err(err)?;
    live.close_disposition = request.disposition;
    live.mutation_operation = request.operation_id;
    live.generation = 4;
    live.phase = 2;
    live.active = false;
    live.active_bytes = 0;
    intent::preflight(engine, &first, &live)?;
    intent::write(engine, &live, 3)
}

pub(crate) fn execute(engine: &mut Engine, mut request: Request) -> Result<Reply> {
    let command = request
        .handoff_recovery
        .take()
        .ok_or("HandoffRecoveryCommandRequired")?;
    if !editor_business::route_is_empty(&request) {
        return Err("HandoffRecoveryOuterFields".into());
    }
    let view = if command.step == "list" && command.proof.is_none() && command.observed.is_empty() {
        View {
            page: Some(page(&engine.host, &command.after)?),
            detail: None,
        }
    } else {
        if !command.after.is_empty() {
            return Err("HandoffRecoveryUnexpectedCursor".into());
        }
        let proof = command.proof.ok_or("HandoffRecoveryProofRequired")?;
        let mut snapshot = observe(&engine.host, &proof)?;
        if command.step != "read" || !command.observed.is_empty() {
            if command.observed != snapshot.detail.observed {
                return Err("HandoffRecoveryObservationChanged".into());
            }
            match (command.step.as_str(), snapshot.detail.row.status) {
                ("complete", Status::Pending) => {
                    handoff(engine, &snapshot.live.handoff_request_json)?;
                }
                ("retire", Status::ChildCommitted) => {
                    retire(engine, &snapshot.live.retirement_request_json)?;
                }
                ("close", Status::ParentRetired) => {
                    let wire = if snapshot.live.phase == 4 {
                        snapshot.live.close_request_json
                    } else {
                        serde_json::to_string(&closing(
                            &proof,
                            &snapshot.live,
                            "close",
                            "handoff_retired",
                        ))
                        .map_err(err)?
                    };
                    let request = serde_json::from_str(&wire).map_err(err)?;
                    close(engine, &wire, request)?;
                }
                ("cancel", Status::Pending | Status::Conflict) if snapshot.detail.can_cancel => {
                    cancel(engine, &proof, snapshot.live)?;
                }
                _ => return Err("HandoffRecoveryStepChanged".into()),
            }
            snapshot = observe(&engine.host, &proof)?;
        }
        View {
            page: None,
            detail: Some(snapshot.detail),
        }
    };
    let reply = Reply {
        handoff_recovery: Some(view),
        ..Reply::empty(engine.effect)
    };
    if serde_json::to_vec(&reply).map_err(err)?.len() > crate::LIMIT {
        return Err("HandoffRecoveryReplyBytesLimit".into());
    }
    Ok(reply)
}
