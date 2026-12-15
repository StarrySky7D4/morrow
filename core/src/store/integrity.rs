//! Verify a single database snapshot, including the audit binding and payloads.

use super::*;

impl Store {
    pub fn integrity_check(&self) -> Result<()> {
        let snapshot = sql(self.connection.unchecked_transaction())?;
        Self::integrity_connection(&snapshot, self.audit_trust.as_ref())
    }
    pub(super) fn integrity_connection(
        snapshot: &Connection,
        trust: Option<&crate::audit::TrustedLog>,
    ) -> Result<()> {
        #[cfg(test)]
        disk_tests::record_integrity_pass();
        let result: String = sql(snapshot.query_row("PRAGMA integrity_check", [], |r| r.get(0)))?;
        if result != "ok" {
            return Err(Error::Integrity);
        }
        io_intent::verify_schema(snapshot)?;
        io_evidence::verify_schema(snapshot)?;
        file_content::verify_schema(snapshot)?;
        file_content_receipt::verify_schema(snapshot)?;
        channel_journal::verify_schema(snapshot)?;
        changes_history::verify(snapshot)?;
        agent_ledger::verify_schema(snapshot)?;
        blob_stage::verify_schema(snapshot)?;
        blob_upload_journal::verify_schema(snapshot)?;
        service_config::verify_schema(snapshot)?;
        service_authority::verify_schema(snapshot)?;
        outbound_authority::verify_schema(snapshot)?;
        tls_identity::verify_schema(snapshot)?;
        read_archive_retention::verify_schema(snapshot)?;
        read_capture::verify_schema(snapshot)?;
        read_archive::verify_schema(snapshot)?;
        evidence::verify_schema(snapshot)?;
        evidence_chunks::verify_schema(snapshot)?;
        binding::verify(snapshot, trust)?;
        seals::verify(snapshot, trust)?;
        let verified = open_verification::OpenVerification::new(snapshot)?;
        read_capture::verify(snapshot)?;
        read_archive_retention::verify(snapshot)?;
        io_intent::verify(snapshot)?;
        io_evidence::verify(snapshot)?;
        file_content_receipt::verify(snapshot)?;
        file_content::verify(snapshot)?;
        let mut operations = sql(snapshot.prepare(
            "SELECT id,card_id,CASE WHEN length(payload)<=?1 THEN payload ELSE NULL END,object_kind FROM operations",
        ))?;
        let mut rows = sql(operations.query([crate::read_journal::MAX_CONTAINER_BYTES as i64]))?;
        while let Some(row) = sql(rows.next())? {
            let value = sql(row.get_ref(2))?;
            if matches!(value, rusqlite::types::ValueRef::Null) {
                return Err(Error::Limit);
            }
            let raw = value.as_blob().map_err(|_| Error::Integrity)?;
            let kind: i64 = sql(row.get(3))?;
            if kind == 6 {
                file_content_receipt::verify_operation(
                    snapshot,
                    &sql(row.get::<_, String>(0))?,
                    &sql(row.get::<_, String>(1))?,
                    raw,
                )?;
                continue;
            }
            if kind == 5 {
                io_intent::verify_operation(
                    snapshot,
                    &sql(row.get::<_, String>(0))?,
                    &sql(row.get::<_, String>(1))?,
                    raw,
                )?;
                continue;
            }
            if kind == 4 {
                read_journal::verify_operation_for_open(
                    snapshot,
                    &verified,
                    &sql(row.get::<_, String>(0))?,
                    &sql(row.get::<_, String>(1))?,
                    raw,
                )?;
                continue;
            }
            if kind != 0 {
                records::verify_operation(
                    snapshot,
                    kind,
                    &sql(row.get::<_, String>(0))?,
                    &sql(row.get::<_, String>(1))?,
                    raw,
                )?;
                continue;
            }
            let (event, receipt) = transaction::decode_commit(raw)?;
            blobs::verify_event(snapshot, &receipt.operation_id, &event.attachment_sha256)?;
            verified.verify_event(&receipt.operation_id, &event.task_evidence_sha256)?;
            if receipt.operation_id != sql(row.get::<_, String>(0))?
                || receipt.card_id != sql(row.get::<_, String>(1))?
            {
                return Err(Error::Integrity);
            }
        }
        let mut cards = sql(snapshot.prepare("SELECT id,payload FROM cards"))?;
        let mut rows = sql(cards.query([]))?;
        let mut latest_event = None;
        while let Some(row) = sql(rows.next())? {
            use sha2::{Digest, Sha256};
            let id: String = sql(row.get(0))?;
            let raw = sql(row.get_ref(1))?
                .as_blob()
                .map_err(|_| Error::Integrity)?;
            let card = transaction::StoredCard::decode(raw)?;
            let (card_id, revision) = blobs::verify_card(snapshot, card.record())?;
            // Prepare at the first lookup so empty stores and earlier card
            // failures keep their original behavior. Rebind for each card.
            let statement = match latest_event {
                Some(ref mut statement) => statement,
                None => latest_event.insert(sql(snapshot.prepare(
                    "SELECT o.payload FROM operations o JOIN operation_events e ON o.id=e.id WHERE o.card_id=?1 AND o.object_kind=0 ORDER BY e.sequence DESC LIMIT 1",
                ))?),
            };
            let receipt = with_prepared_blob(
                statement,
                &id,
                transaction::MAX_EVENT_BYTES + transaction::MAX_EVENT_BYTES / 255 + 128,
                |bytes| card.latest_receipt(bytes),
            )?
            .ok_or(Error::Integrity)?;
            if card_id != id
                || receipt.card_id != id
                || receipt.revision != revision
                // Freshly decoded, never edited. Hash the exact stored wire
                // bytes, including unknown fields, without cloning them.
                || receipt.content_sha256
                    != <[u8; 32]>::from(Sha256::digest(card.record().original_bytes()))
            {
                return Err(Error::Integrity);
            }
        }
        drop(latest_event);
        let missing: i64 = sql(snapshot.query_row("SELECT count(*) FROM operations o LEFT JOIN cards c ON o.card_id=c.id WHERE o.object_kind=0 AND c.id IS NULL", [], |r| r.get(0)))?;
        if missing != 0 {
            return Err(Error::Integrity);
        }
        records::verify(snapshot)?;
        blobs::verify(snapshot)?;
        verified.finish()?;
        Ok(())
    }
}
