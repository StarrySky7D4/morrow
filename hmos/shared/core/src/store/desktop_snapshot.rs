//! Read-only access to cards and their blobs in a verified desktop snapshot.
//! Never open the source with the writable Store adapter or run migrations on it.
use super::{
    APPLICATION_ID, Store, binding, blobs, read_card, seals, sql, verify_materialized_card,
};
use crate::{
    Error, Result,
    audit::TrustedLog,
    content::{Attachment, CardRecord},
    identity,
};
use rusqlite::{Connection, OpenFlags};
use std::{io::Seek, path::Path, time::Duration};

// The current Windows reference stores the same cards, attachment blocks and
// audit bindings at schema 28. Its additional host tables are not opened here.
const LATEST_DESKTOP_SCHEMA: i64 = 28;

pub struct DesktopSnapshotCards {
    connection: Connection,
}

impl DesktopSnapshotCards {
    /// The caller supplies the verification key from the selected archive.
    /// This checks internal evidence; the archive key is not local authority.
    pub fn open(path: &Path, trust: &TrustedLog) -> Result<Self> {
        let connection = sql(Connection::open_with_flags(
            path,
            OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX,
        ))?;
        sql(connection.busy_timeout(Duration::ZERO))?;
        sql(connection.pragma_update(None, "trusted_schema", false))?;
        sql(connection.execute_batch("BEGIN"))?;
        let app: i64 = sql(connection.pragma_query_value(None, "application_id", |r| r.get(0)))?;
        let version: i64 = sql(connection.pragma_query_value(None, "user_version", |r| r.get(0)))?;
        if app != APPLICATION_ID || !(6..=LATEST_DESKTOP_SCHEMA).contains(&version) {
            return Err(Error::UnsupportedVersion);
        }
        let tables: i64 = sql(connection.query_row(
            "SELECT count(*) FROM pragma_table_list
             WHERE schema='main' AND type='table' AND strict=1 AND name IN (
               'cards','operations','outbox','operation_events','sealed_segments',
               'audit_identity','blobs','blob_chunks','card_blobs'
             )",
            [],
            |row| row.get(0),
        ))?;
        if tables != 9 {
            return Err(Error::Integrity);
        }
        let integrity: String =
            sql(connection.query_row("PRAGMA integrity_check(1)", [], |r| r.get(0)))?;
        let bound = binding::read(&connection)?.ok_or(Error::Integrity)?;
        if integrity != "ok"
            || bound.log_id != trust.id
            || bound.public_key != *trust.key.as_bytes()
        {
            return Err(Error::Integrity);
        }
        seals::verify_external_snapshot(&connection, trust)?;
        Ok(Self { connection })
    }

    /// Visit one materialized card at a time in its original creation order.
    /// Only records of the requested application type reach the importing host.
    pub fn visit_cards(
        &self,
        type_id: &str,
        mut visit: impl FnMut(CardRecord) -> Result<()>,
    ) -> Result<()> {
        identity(type_id)?;
        let connection = &self.connection;
        let mut ids = sql(connection.prepare(
            "SELECT c.id, first_events.seq FROM cards c LEFT JOIN (
               SELECT o.card_id, min(e.sequence) AS seq FROM operations o
               JOIN operation_events e ON e.id=o.id WHERE o.object_kind=0 GROUP BY o.card_id
             ) first_events ON first_events.card_id=c.id ORDER BY first_events.seq,c.id",
        ))?;
        let mut rows = sql(ids.query([]))?;
        while let Some(row) = sql(rows.next())? {
            let id: String = sql(row.get(0))?;
            let card = read_card(connection, &id)?.ok_or(Error::Integrity)?;
            if card.summary().type_id != type_id {
                continue;
            }
            let sequence: Option<i64> = sql(row.get(1))?;
            if sequence.is_none_or(|value| value <= 0) {
                return Err(Error::Integrity);
            }
            verify_materialized_card(connection, &id, &card)?;
            visit(card)?;
        }
        Ok(())
    }

    /// Read a known card identity and bind its materialized bytes to history.
    pub fn verified_card(&self, id: &str) -> Result<Option<CardRecord>> {
        let Some(card) = read_card(&self.connection, id)? else {
            return Ok(None);
        };
        verify_materialized_card(&self.connection, id, &card)?;
        Ok(Some(card))
    }

    /// Compare an archived draft's exact source against this pinned snapshot.
    pub fn current_card_matches(&self, card: &CardRecord) -> Result<bool> {
        Ok(read_card(&self.connection, &card.summary().id)?
            .is_some_and(|current| current.encode() == card.encode()))
    }

    /// Stage the selected card's verified attachment originals on the receiving
    /// Store, holding at most one raw attachment outside either database.
    pub fn stage_attachments(
        &self,
        card: &CardRecord,
        destination: &mut Store,
        scratch: &Path,
    ) -> Result<usize> {
        let id = card.summary().id;
        let attachments = card.attachments();
        for attachment in &attachments {
            self.stage_attachment(&id, attachment, destination, scratch)?;
        }
        Ok(attachments.len())
    }

    /// Stage a single selected attachment, leaving other record pins in the archive.
    pub fn stage_attachment(
        &self,
        card_id: &str,
        attachment: &Attachment,
        destination: &mut Store,
        scratch: &Path,
    ) -> Result<()> {
        let mut payload = tempfile::tempfile_in(scratch).map_err(|_| Error::Io)?;
        blobs::export_attachment(&self.connection, card_id, attachment, &mut payload)?;
        payload.rewind().map_err(|_| Error::Io)?;
        destination.stage_blob(
            &mut payload,
            attachment.byte_length,
            Some(attachment.sha256),
            1,
        )?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::audit::{SigningKey, sealing, sign};
    use crate::store::EventBudget;

    #[test]
    fn the_archive_reader_rejects_a_card_modified_after_its_receipt() {
        let fixture = tempfile::tempdir().unwrap();
        let path = fixture.path().join("source.sqlite");
        let key = SigningKey::from_bytes(&[19; 32]);
        let trust = TrustedLog {
            id: "desktop-test".into(),
            key: key.verifying_key(),
        };
        let mut store =
            Store::open_audited(&path, EventBudget::default(), true, trust.clone()).unwrap();
        let card = CardRecord::new("card", "org.morrow.idea", 2, "Original", vec![1]).unwrap();
        store.create_local("original-create", &card).unwrap();
        sealing::flush(
            &mut store,
            &trust,
            2,
            |segment| sign(segment, &trust, &key),
            || {},
        )
        .unwrap();
        drop(store);

        let reader = DesktopSnapshotCards::open(&path, &trust).unwrap();
        let mut found = 0;
        reader
            .visit_cards("org.morrow.idea", |card| {
                assert_eq!(card.summary().title, "Original");
                found += 1;
                Ok(())
            })
            .unwrap();
        assert_eq!(found, 1);
        drop(reader);

        let writable = Connection::open(&path).unwrap();
        let changed = CardRecord::new("card", "org.morrow.idea", 2, "Changed", vec![2]).unwrap();
        writable
            .execute(
                "UPDATE cards SET payload=?1 WHERE id='card'",
                [crate::envelope::encode(&changed).unwrap()],
            )
            .unwrap();
        drop(writable);
        let reader = DesktopSnapshotCards::open(&path, &trust).unwrap();
        assert_eq!(
            reader.visit_cards("org.morrow.idea", |_| panic!(
                "altered card reached visitor"
            )),
            Err(Error::Integrity)
        );
    }
}
