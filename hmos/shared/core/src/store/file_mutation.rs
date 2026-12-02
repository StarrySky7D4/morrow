//! Admission of the unchanged Windows file mutation plan into the local IO ledger.
use super::{Store, boundary, io_evidence, io_intent, sql};
use crate::{
    Error, Result,
    file_mutation::RequestRecord,
    io_evidence::{Kind, Material},
    io_intent::{Phase, Record},
};
use rusqlite::{Connection, TransactionBehavior};

impl Store {
    /// Retains one plan, its original request, and follow-up capacity in one transaction.
    /// The plan remains Prepared until a native owner can admit its content and effect.
    pub fn prepare_file_mutation_local_authorized(
        &mut self,
        prepared: &Record,
        material: &Material,
        mut authorize: impl FnMut() -> Result<()>,
    ) -> Result<Record> {
        let command = prepared.command();
        if prepared.phase() != Phase::Prepared
            || !command.is_file_mutation()
            || material.kind() != Kind::Request
            || material.operation_id() != command.operation_id
            || material.subject() != command.subject
            || material.request_sha256() != command.request_sha256
            || material.payload_sha256() != command.request_sha256
            || material.payload().len() as u64 != command.request_bytes
        {
            return Err(Error::Invalid("file mutation preparation metadata"));
        }
        let request = RequestRecord::decode(material.payload())?;
        prepared.matches_command(&request.command()?)?;

        let tx = sql(self
            .connection
            .transaction_with_behavior(TransactionBehavior::Immediate))?;
        let version: i64 = sql(tx.query_row("PRAGMA user_version", [], |r| r.get(0)))?;
        if !(21..=super::SCHEMA_VERSION).contains(&version) {
            return Err(Error::UnsupportedVersion);
        }
        let existing = io_intent::history(&tx, &command.operation_id)?;
        verify_history(&tx, &existing)?;
        let (stored, _) =
            io_intent::append_in_tx(&tx, self.budget, prepared, &mut authorize, false)?;
        io_intent::reserve_followup_in_tx(&tx, self.budget, command, &mut authorize)?;
        io_evidence::reserve_materials_in_tx(&tx, self.budget, command, &mut authorize)?;
        io_evidence::store_material_in_tx(
            &tx,
            &command.subject,
            Kind::Request,
            material,
            &mut authorize,
        )?;
        authorize()?;
        boundary("file-mutation-before-commit");
        tx.commit().map_err(|_| Error::CommitUnknown)?;
        boundary("file-mutation-after-commit");
        Ok(stored)
    }
}

pub(super) fn verify_history(connection: &Connection, history: &[Record]) -> Result<()> {
    let Some(initial) = history
        .first()
        .filter(|record| record.command().is_file_mutation())
    else {
        return Ok(());
    };
    if !matches!(
        history.last().map(Record::phase),
        Some(Phase::Prepared | Phase::CancelledBeforeDispatch)
    ) {
        return Err(Error::UnsupportedVersion);
    }
    let material = io_evidence::load_material(
        connection,
        &initial.command().operation_id,
        Kind::Request,
        history,
    )?
    .ok_or(Error::Integrity)?;
    let request = RequestRecord::decode(material.payload())?;
    initial.matches_command(&request.command()?)
}
