//! Optional Windows UI response. IDs and the physical page cursor are always
//! authoritative, including when no record fits and individual reads are needed.
use super::{
    Builder, MAX_FRAME, VersionedRecord, host_wire, page_id, record_envelope, serialize, write_page,
};

pub(crate) struct PageStatus {
    pub(crate) read_only: bool,
    pub(crate) warning: Option<String>,
}

pub(crate) fn wants_page_records(request: host_wire::request::Reader<'_>) -> bool {
    matches!(request.get_action(), Ok(host_wire::Action::PageVersioned))
        && request
            .get_kind()
            .is_ok_and(|kind| kind.as_bytes() == b"morrow.content.page.records.v1")
}

// Mirror protocol::respond_target in allocation order. Include segment headers,
// landing pads, alignment and the outer warning. Never shrink IDs or cursor.
fn frame_size(
    records: &[VersionedRecord],
    cursor: &str,
    status: &PageStatus,
    payload_len: usize,
) -> usize {
    let mut message = Builder::new_default();
    {
        let mut out = message.init_root::<host_wire::response::Builder>();
        out.set_version(1);
        out.set_digest(&[0; 32]); // Same wire length as the host contract digest.
        write_page(out.reborrow(), records, cursor);
        if payload_len != 0 {
            out.reborrow().init_payload(payload_len as u32);
        }
        out.set_read_only(status.read_only);
        if let Some(warning) = &status.warning {
            out.set_maintenance_warning(warning);
        }
    }
    serialize::compute_serialized_size_in_words(&message) * 8
}

pub(super) fn encode(records: &[VersionedRecord], cursor: &str, status: &PageStatus) -> Vec<u8> {
    if records.is_empty() {
        return Vec::new();
    }
    let mut payload = b"MVP1\0\0\0\0".to_vec();
    let mut ends = Vec::with_capacity(records.len().min(128));
    for record in records.iter().take(128) {
        // Leave an unencodable record and everything after it for ReadVersioned.
        let Ok((revision, bytes)) = record_envelope(page_id(record), record) else {
            break;
        };
        if payload.len() + 12 + bytes.len() > MAX_FRAME {
            break;
        }
        payload.extend_from_slice(&revision.to_le_bytes());
        payload.extend_from_slice(&(bytes.len() as u32).to_le_bytes());
        payload.extend_from_slice(&bytes);
        ends.push(payload.len());
    }
    // Encode each record once. Normally the whole candidate fits, otherwise
    // search only the saved boundaries without encoding those records again.
    let fits = |&end: &usize| frame_size(records, cursor, status, end) <= MAX_FRAME;
    let count = if ends.last().is_some_and(fits) {
        ends.len()
    } else {
        ends.partition_point(fits)
    };
    if count == 0 {
        return Vec::new();
    }
    payload.truncate(ends[count - 1]);
    payload[4..8].copy_from_slice(&(count as u32).to_le_bytes());
    payload
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Record;
    use morrow_workbench_plugin::Idea;

    fn legacy(index: usize, size: usize) -> VersionedRecord {
        VersionedRecord::Legacy(Box::new(Record {
            idea: Idea {
                id: format!("card-{index:03}"),
                title: "Title".into(),
                description: "x".repeat(size),
                ..Default::default()
            },
            revision: (1u64 << 40) + index as u64,
        }))
    }

    fn check_prefix(payload: &[u8], records: &[VersionedRecord]) {
        assert_eq!(&payload[..4], b"MVP1");
        assert_eq!(&payload[4..8], &(records.len() as u32).to_le_bytes());
        let mut tail = &payload[8..];
        for record in records {
            let (revision, bytes) = record_envelope(page_id(record), record).unwrap();
            assert_eq!(&tail[..8], &revision.to_le_bytes());
            assert_eq!(&tail[8..12], &(bytes.len() as u32).to_le_bytes());
            assert_eq!(&tail[12..12 + bytes.len()], bytes);
            tail = &tail[12 + bytes.len()..];
        }
        assert!(tail.is_empty());
    }

    #[test]
    fn empty_full_and_oversize_records_preserve_the_contiguous_prefix() {
        let status = PageStatus {
            read_only: false,
            warning: None,
        };
        assert!(encode(&[], "", &status).is_empty());
        let records: Vec<_> = (0..128).map(|i| legacy(i, 0)).collect();
        check_prefix(&encode(&records, "card-127", &status), &records);
        let records = [legacy(0, 1), legacy(1, MAX_FRAME), legacy(2, 1)];
        check_prefix(&encode(&records, "card-002", &status), &records[..1]);
        assert!(encode(&records[1..], "card-002", &status).is_empty());
    }

    #[test]
    fn outer_budget_includes_ids_cursor_segments_and_read_only_warning() {
        let status = PageStatus {
            read_only: true,
            warning: Some("恢复".repeat(900)),
        };
        let cursor = "physical-next";
        let size = 1400;
        let row_bytes = 12
            + record_envelope("card-000", &legacy(0, size))
                .unwrap()
                .1
                .len();
        let n = (MAX_FRAME - 8) / row_bytes;
        assert!((2..=128).contains(&n));
        // The entire candidate payload alone fits. Its outer frame does not.
        let records: Vec<_> = (0..n).map(|i| legacy(i, size)).collect();
        let payload = encode(&records, cursor, &status);
        let count = u32::from_le_bytes(payload[4..8].try_into().unwrap()) as usize;
        assert!((1..n).contains(&count));
        check_prefix(&payload, &records[..count]);
        let mut message = Builder::new_default();
        {
            let mut out = message.init_root::<host_wire::response::Builder>();
            out.set_version(1);
            out.set_digest(&crate::host_protocol_digest());
            write_page(out.reborrow(), &records, cursor);
            out.set_payload(&payload);
            out.set_read_only(true);
            out.set_maintenance_warning(status.warning.as_deref().unwrap());
        }
        let actual = serialize::write_message_to_words(&message).len();
        assert_eq!(actual, frame_size(&records, cursor, &status, payload.len()));
        assert!(actual <= MAX_FRAME);
        assert!(frame_size(&records, cursor, &status, payload.len() + row_bytes) > MAX_FRAME);
    }
}
