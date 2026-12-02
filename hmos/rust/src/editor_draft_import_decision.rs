//! The Windows import decision schema and receipt checks, using the HMOS
//! development stage journal as the authority for an attachment's bytes.
use super::{
    DraftImportPhase, Reader, Result, Writer, hashed, identity, key as staging_key, proto,
    validate_request,
};
use crate::{
    Engine, Reply, Request, attachment_bridge::ImportWrite, draft_bridge, err, unix_millis,
};
use morrow_core::{
    content::CardRecord,
    transaction::{self, Lookup},
};
use morrow_editor_draft_staging_model::decision::Slot;
use prost::Message;
use serde::{Deserialize, Serialize};

pub(crate) const PREFIX: &str = "morrow-host-editor-import-decision-";
const TYPE: &str = "org.morrow.host.editor-draft-import-decision";
const TITLE: &str = "Editor draft import decision";
const MAX_IDENTITIES: usize = 256;
const MAX_BODY: usize = 64 * 1024;
const PAGE_SIZE: usize = 16;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
enum Status {
    Pending,
    Committed,
    Cancelled,
    Conflict,
}

#[derive(Debug, Serialize)]
pub(crate) struct View {
    request: ImportWrite,
    operation: String,
    expected_generation: String,
    status: Status,
    decision_revision: String,
    committed_revision: String,
    cleanup_pending: bool,
    cancellable: bool,
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct Command {
    request: Option<ImportWrite>,
    operation: String,
    expected_generation: String,
    after: String,
}

fn key(operation: &str) -> String {
    hashed(PREFIX, &[operation])
}

fn prepare_operation(operation: &str) -> String {
    hashed("draft-import-decision-prepare-", &[operation])
}

fn validate_operation(operation: &str, imported: &str) -> Result<()> {
    identity(operation)?;
    if operation == imported
        || operation.starts_with("draft-import-stage-")
        || operation.starts_with("draft-import-decision-prepare-")
    {
        return Err("reserved or reused draft import decision operation".into());
    }
    Ok(())
}

fn request(slot: &Slot) -> Result<&proto::ImportRequest> {
    slot.request
        .as_ref()
        .ok_or_else(|| "decision original request missing".into())
}

fn decode_body(body: &[u8]) -> Result<Slot> {
    if body.len() > MAX_BODY {
        return Err("draft import decision metadata limit".into());
    }
    let slot = Slot::decode(body)?;
    let original = request(&slot)?;
    validate_request(original)?;
    validate_operation(&slot.operation_id, &original.operation_id)?;
    if slot.schema_version != 1
        || slot.encode_to_vec() != body
        || !matches!(slot.revision, 1 | 2)
        || slot.cancelled != (slot.revision == 2)
        || slot.expected_generation < original.expected_generation
        || slot.expected_generation == u64::MAX
    {
        return Err("noncanonical draft import decision".into());
    }
    Ok(slot)
}

fn decode_card(card: &CardRecord) -> Result<Slot> {
    let summary = card.summary();
    if summary.type_id != TYPE
        || summary.format_version != 1
        || summary.title != TITLE
        || !card.attachments().is_empty()
    {
        return Err("unsupported import decision journal".into());
    }
    let slot = decode_body(&card.body())?;
    if summary.id != key(&slot.operation_id) || summary.revision != slot.revision {
        return Err("import decision journal identity changed".into());
    }
    Ok(slot)
}

pub(crate) fn is_journal(card: &CardRecord) -> bool {
    let summary = card.summary();
    summary.id.starts_with(PREFIX) || summary.type_id == TYPE
}

pub(crate) fn validate_journal(card: &CardRecord) -> Result<()> {
    decode_card(card).map(|_| ())
}

pub(crate) fn archive_scope(host: &super::HostRuntime, card: &CardRecord) -> Result<(String, String, bool)> {
    let slot = decode_card(card)?;
    let reader = Reader { host };
    reader.check_decision(&slot)?;
    let view = reader.decision_view(&slot)?;
    Ok((view.request.card_id, view.request.draft_id,
        matches!(view.status, Status::Committed | Status::Cancelled) && !view.cleanup_pending))
}

impl Reader<'_> {
    fn decision_history(&self, id: &str, operation: &str, revision: u64) -> Result<Slot> {
        let (commit, receipt) = self
            .host
            .store_local()
            .operation_commit(id, operation)?
            .ok_or("import decision operation history missing")?;
        let slot = match transaction::decode_command(&commit.command)?.action {
            Some(transaction::proto::command::Action::CreateCard(raw)) if revision == 1 => {
                decode_card(&CardRecord::decode(&raw)?)?
            }
            Some(transaction::proto::command::Action::SetContent(change))
                if revision == 2
                    && change.card_id == id
                    && change.title == TITLE
                    && change.expected_revision == 1
                    && change.preview_text.is_empty()
                    && change
                        .attachments
                        .as_ref()
                        .is_some_and(|refs| refs.items.is_empty()) =>
            {
                decode_body(&change.body)?
            }
            _ => return Err("import decision history command changed".into()),
        };
        if slot.revision != revision
            || receipt.revision != revision
            || key(&slot.operation_id) != id
        {
            return Err("import decision operation history changed".into());
        }
        Ok(slot)
    }

    fn check_decision(&self, slot: &Slot) -> Result<()> {
        let id = key(&slot.operation_id);
        let prepared = self.decision_history(&id, &prepare_operation(&slot.operation_id), 1)?;
        if prepared.request != slot.request
            || prepared.expected_generation != slot.expected_generation
            || prepared.operation_id != slot.operation_id
            || (slot.cancelled && self.decision_history(&id, &slot.operation_id, 2)? != *slot)
        {
            return Err("import decision changed its original proposal".into());
        }
        Ok(())
    }

    fn bound_decision(
        &self,
        original: &proto::ImportRequest,
        generation: u64,
        operation: &str,
    ) -> Result<Option<Slot>> {
        validate_operation(operation, &original.operation_id)?;
        let Some(card) = self.host.store_local().card(&key(operation))? else {
            return Ok(None);
        };
        let slot = decode_card(&card)?;
        self.check_decision(&slot)?;
        if request(&slot)? != original
            || slot.expected_generation != generation
            || slot.operation_id != operation
        {
            return Err("draft import decision scope changed".into());
        }
        Ok(Some(slot))
    }

    fn all_decisions(&self) -> Result<Vec<(String, Slot)>> {
        let mut after = PREFIX.to_owned();
        let mut slots = Vec::new();
        loop {
            let ids = self.host.store_local().card_ids_local(&after, 32)?;
            for id in &ids {
                if !id.starts_with(PREFIX) {
                    return Ok(slots);
                }
                let card = self
                    .host
                    .store_local()
                    .card(id)?
                    .ok_or("import decision journal missing")?;
                slots.push((id.clone(), decode_card(&card)?));
                if slots.len() > MAX_IDENTITIES + crate::editor_draft_history::MAX_ARCHIVED_AUXILIARY {
                    return Err("draft import decision identity capacity changed".into());
                }
            }
            if ids.len() < 32 {
                return Ok(slots);
            }
            after = ids
                .last()
                .ok_or("import decision scan position missing")?
                .clone();
        }
    }

    fn exact_abandon(&self, slot: &Slot, original: &proto::ImportRequest) -> Result<Option<u64>> {
        let stage = staging_key(&original.card_id, &original.draft_id);
        if self
            .host
            .store_local()
            .operation_commit(&stage, &slot.operation_id)?
            .is_none()
        {
            return Ok(None);
        }
        let history = self
            .stage_history(&original.card_id, &original.draft_id, &slot.operation_id)?
            .ok_or("stage commit history missing")?;
        let last = history
            .last_mutation
            .as_ref()
            .ok_or("stage mutation missing")?;
        if last.kind != 4
            || last.import_operation != original.operation_id
            || last.expected_generation != slot.expected_generation
            || !history.entries.iter().any(|entry| {
                entry.request.as_ref() == Some(original)
                    && entry.phase == DraftImportPhase::Retired.raw()
            })
        {
            return Ok(None);
        }
        Ok(Some(history.revision))
    }

    fn decision_view(&self, slot: &Slot) -> Result<View> {
        let original = request(slot)?;
        let committed = self.exact_abandon(slot, original)?;
        let unused = matches!(
            self.host.store_local().lookup(&slot.operation_id)?,
            Lookup::Absent
        );
        let status = if slot.cancelled {
            if committed.is_some() {
                return Err("cancelled import decision also committed".into());
            }
            Status::Cancelled
        } else if committed.is_some() {
            Status::Committed
        } else if unused
            && self
                .draft_card(&original.card_id, &original.draft_id)?
                .is_some_and(|(_, main)| {
                    main.active
                        && main.generation == slot.expected_generation
                        && !main.consumed_imports.contains(&original.operation_id)
                })
            && self
                .inspect_editor_draft_import(
                    &original.card_id,
                    &original.draft_id,
                    &original.operation_id,
                )?
                .is_some_and(|item| {
                    item.current_active
                        && item.request == *original
                        && item.phase != DraftImportPhase::Retired
                })
        {
            Status::Pending
        } else {
            Status::Conflict
        };
        let cleanup_pending = status == Status::Committed
            && self
                .staging_slot(&original.card_id, &original.draft_id)?
                .is_some_and(|stage| {
                    stage.entries.iter().any(|entry| {
                        entry.phase == DraftImportPhase::Retired.raw()
                            && entry.request.as_ref() == Some(original)
                    })
                });
        Ok(View {
            request: ImportWrite::from(original),
            operation: slot.operation_id.clone(),
            expected_generation: slot.expected_generation.to_string(),
            decision_revision: slot.revision.to_string(),
            committed_revision: committed.unwrap_or(0).to_string(),
            status,
            cleanup_pending,
            cancellable: unused && matches!(status, Status::Pending | Status::Conflict),
        })
    }

    fn decision_page(&self, after: &str) -> Result<(Vec<View>, String)> {
        let slots = self.all_decisions()?;
        if !after.is_empty() && !slots.iter().any(|(id, _)| id == after) {
            return Err("draft import decision cursor absent or foreign".into());
        }
        let mut remaining = slots
            .into_iter()
            .filter(|(id, _)| id.as_str() > after)
            .peekable();
        let mut records = Vec::new();
        let mut next = String::new();
        for (id, slot) in remaining.by_ref().take(PAGE_SIZE) {
            self.check_decision(&slot)?;
            records.push(self.decision_view(&slot)?);
            next = id;
        }
        if remaining.peek().is_none() {
            next.clear();
        }
        Ok((records, next))
    }
}

impl<F: FnMut() -> u64> Writer<'_, F> {
    fn write_decision(&mut self, slot: &Slot, operation: &str) -> Result<()> {
        let body = slot.encode_to_vec();
        decode_body(&body)?;
        self.write_journal(
            key(&slot.operation_id),
            TYPE,
            TITLE,
            body,
            slot.revision - 1,
            operation,
        )
    }

    fn prepare_decision(
        &mut self,
        original: proto::ImportRequest,
        generation: u64,
        operation: String,
    ) -> Result<View> {
        if let Some(slot) = self
            .reader()
            .bound_decision(&original, generation, &operation)?
        {
            return self.reader().decision_view(&slot);
        }
        self.local_phase_guard(&original.card_id, &original.draft_id)?;
        crate::editor_draft::require_mutable(self.host, &original.card_id, &original.draft_id)?;
        let slots = self.reader().all_decisions()?;
        let archived = crate::editor_draft_history::inventory(self.host)
            .map_err(|error| -> Box<dyn std::error::Error> { error.into() })?;
        if slots.len().saturating_sub(archived.auxiliary_count(crate::editor_draft_history::AuxiliaryKind::Decision)) >= MAX_IDENTITIES {
            return Err("draft import decision identity capacity reached".into());
        }
        for (_, old) in slots {
            if request(&old)? == &original {
                self.reader().check_decision(&old)?;
                if !old.cancelled {
                    return Err("import already has an abandonment decision".into());
                }
            }
        }
        let slot = Slot {
            schema_version: 1,
            request: Some(original),
            expected_generation: generation,
            revision: 1,
            cancelled: false,
            operation_id: operation,
        };
        if self.reader().decision_view(&slot)?.status != Status::Pending {
            return Err("import no longer matches decision baseline".into());
        }
        self.write_decision(&slot, &prepare_operation(&slot.operation_id))?;
        self.reader().check_decision(&slot)?;
        self.reader().decision_view(&slot)
    }

    fn apply_decision(&mut self, action: &str, mut slot: Slot) -> Result<View> {
        let view = self.reader().decision_view(&slot)?;
        let original = request(&slot)?;
        match (action, view.status) {
            ("import_decision_commit", Status::Pending) => {
                crate::editor_draft::require_mutable(
                    self.host,
                    &original.card_id,
                    &original.draft_id,
                )?;
                self.abandon_editor_draft_import(
                    &original.card_id,
                    &original.draft_id,
                    slot.expected_generation,
                    &original.operation_id,
                    &slot.operation_id,
                )?;
            }
            ("import_decision_commit", Status::Committed)
            | ("import_decision_cancel", Status::Cancelled) => return Ok(view),
            ("import_decision_cancel", _) if view.cancellable => {
                slot.cancelled = true;
                slot.revision = 2;
                self.write_decision(&slot, &slot.operation_id)?;
                self.reader().check_decision(&slot)?;
            }
            ("import_decision_cleanup", Status::Committed) => {
                if view.cleanup_pending {
                    self.reconcile_draft_imports(&original.card_id, &original.draft_id)?;
                }
            }
            _ => return Err("draft import decision action conflicts with current state".into()),
        }
        self.reader().decision_view(&slot)
    }
}

pub(crate) fn execute(engine: &mut Engine, mut outer: Request) -> crate::Result<Reply> {
    let command = outer
        .import_decision
        .take()
        .ok_or("ImportDecisionRequired")?;
    if !crate::editor_business::route_is_empty(&outer) {
        return Err("ImportDecisionOuterFields".into());
    }
    let action = outer.action.as_str();
    let reader = Reader { host: &engine.host };
    let (decisions, after) = if action == "import_decision_list" {
        if command.request.is_some()
            || !command.operation.is_empty()
            || !command.expected_generation.is_empty()
        {
            return Err("ImportDecisionListFields".into());
        }
        reader.decision_page(&command.after).map_err(err)?
    } else {
        if !command.after.is_empty() {
            return Err("ImportDecisionUnexpectedCursor".into());
        }
        let request = command.request.ok_or("ImportRequestRequired")?.request()?;
        let generation = draft_bridge::number(&command.expected_generation)?;
        let slot = reader
            .bound_decision(&request, generation, &command.operation)
            .map_err(err)?;
        let record = if action == "import_decision_read" {
            reader
                .decision_view(&slot.ok_or("ImportDecisionMissing")?)
                .map_err(err)?
        } else {
            let start = engine.start;
            let mut writer = Writer {
                host: &mut engine.host,
                effect: &mut engine.effect,
                blob_unix_ms: unix_millis()?,
                clock: || {
                    u64::try_from(start.elapsed().as_millis())
                        .unwrap_or(u64::MAX - 1)
                        .saturating_add(1)
                },
            };
            if action == "import_decision_prepare" {
                writer
                    .prepare_decision(request, generation, command.operation)
                    .map_err(err)?
            } else {
                writer
                    .apply_decision(action, slot.ok_or("ImportDecisionMissing")?)
                    .map_err(err)?
            }
        };
        (vec![record], String::new())
    };
    Ok(Reply {
        import_decisions: Some(decisions),
        import_decision_next_after: Some(after),
        ..Reply::empty(engine.effect)
    })
}
