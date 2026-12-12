//! A source batch changes only the boundaries of opaque archive parts. Its
//! entries carry the same two original protobufs as the legacy V2 part pair.
use super::proto;
use crate::Result;
use morrow_core::{read_archive::MAX_PART_BYTES, store::Store};
use prost::{
    Message,
    encoding::{
        WireType, decode_key, decode_varint, encode_key, encode_varint, encoded_len_varint,
    },
};
use std::borrow::Cow;

pub(super) const TYPE: &str = "morrow.query.source-batch.v2";
const VERSION: u32 = 1;
const MAX_ENTRIES: usize = 32;
// Three one-byte keys, a 256-byte operation ID, a u64 and a SHA-256.
const MAX_FACT_BYTES: usize = (1 + 2 + 256) + (1 + 10) + (1 + 1 + 32);
type Pair<'a> = (&'a [u8], &'a [u8]);
type Part<'a> = (&'static str, Cow<'a, [u8]>);

fn legacy((fact, card): Pair<'_>) -> [Part<'_>; 2] {
    [
        ("morrow.query.source-fact.v2", Cow::Borrowed(fact)),
        ("morrow.query.card.v2", Cow::Borrowed(card)),
    ]
}

// All keys in SourceBatch and SourceEntry fit in one byte.
fn field_len(len: usize) -> usize {
    1 + encoded_len_varint(len as u64) + len
}

fn entry_len((fact, card): Pair<'_>) -> usize {
    field_len(fact.len()) + field_len(card.len())
}

fn prefix(out: &mut Vec<u8>, tag: u32, len: usize) {
    encode_key(tag, WireType::LengthDelimited, out);
    encode_varint(len as u64, out);
}

/// One flush is one Store transaction. Never split a fact from its card or
/// cross an observation. Borrow large legacy parts and copy packed data once.
pub(super) fn encode<'a>(pairs: impl IntoIterator<Item = Pair<'a>>) -> Result<Vec<Part<'a>>> {
    let mut entries = Vec::new();
    let mut room = Store::MAX_READ_CAPTURE_BATCH_BYTES;
    for (fact, card) in pairs {
        if entries.len() == MAX_ENTRIES || card.is_empty() || card.len() > MAX_PART_BYTES {
            return Err("query source entry budget".into());
        }
        check_fact(fact)?;
        room = room
            .checked_sub(fact.len() + card.len())
            .ok_or("query source transaction budget")?;
        entries.push((fact, card));
    }
    if entries.is_empty() {
        return Err("empty query source batch".into());
    }
    let header = proto::SourceBatch {
        schema_version: VERSION,
        entries: vec![],
    };
    let mut parts = Vec::new();
    let mut rest = entries.as_slice();
    while let Some(&first) = rest.first() {
        let mut size = header.encoded_len();
        let mut original = 0;
        let mut count = 0;
        for &pair in rest {
            let next = size + field_len(entry_len(pair));
            if next > MAX_PART_BYTES {
                break;
            }
            size = next;
            original += pair.0.len() + pair.1.len();
            count += 1;
        }
        if count == 0 {
            // Even a maximum-sized card must remain archivable.
            parts.extend(legacy(first));
            rest = &rest[1..];
            continue;
        }
        let Some(remaining) = room.checked_sub(size - original) else {
            // The raw pairs fit the Store budget, but their envelopes do not.
            return Ok(entries.iter().copied().flat_map(legacy).collect());
        };
        room = remaining;
        let mut out = Vec::with_capacity(size);
        header.encode(&mut out)?;
        for &(fact, card) in &rest[..count] {
            prefix(&mut out, 2, entry_len((fact, card)));
            prefix(&mut out, 1, fact.len());
            out.extend_from_slice(fact);
            prefix(&mut out, 2, card.len());
            out.extend_from_slice(card);
        }
        debug_assert_eq!(out.len(), size);
        parts.push((TYPE, Cow::Owned(out)));
        rest = &rest[count..];
    }
    Ok(parts)
}

fn bytes<'a>(raw: &mut &'a [u8], limit: usize) -> Result<&'a [u8]> {
    let len = usize::try_from(decode_varint(raw)?)?;
    if len == 0 || len > limit || len > raw.len() {
        return Err("query source field length".into());
    }
    let (value, rest) = raw.split_at(len);
    *raw = rest;
    Ok(value)
}

// Read bounded slices before any generated message can allocate a repeated
// field. The caller checks sequence against its pinned snapshot readpoint.
fn check_fact(mut raw: &[u8]) -> Result<()> {
    if raw.len() > MAX_FACT_BYTES {
        return Err("query source fact budget".into());
    }
    let mut seen = 0;
    while !raw.is_empty() {
        match decode_key(&mut raw)? {
            (1, WireType::LengthDelimited) if seen & 1 == 0 => {
                let id = std::str::from_utf8(bytes(&mut raw, 256)?)?;
                if id
                    .chars()
                    .any(|c| c.is_control() || matches!(c, '/' | '\\' | ':'))
                {
                    return Err("query source operation ID".into());
                }
                seen |= 1;
            }
            (2, WireType::Varint) if seen & 2 == 0 => {
                if decode_varint(&mut raw)? == 0 {
                    return Err("query source sequence".into());
                }
                seen |= 2;
            }
            (3, WireType::LengthDelimited) if seen & 4 == 0 => {
                if bytes(&mut raw, 32)?.len() != 32 {
                    return Err("query source digest".into());
                }
                seen |= 4;
            }
            _ => return Err("query source fact wire".into()),
        }
    }
    if seen != 7 {
        return Err("incomplete query source fact".into());
    }
    Ok(())
}

// Only independent replay opens archived sources. Ready delivery reads the
// committed result and must never touch the source or run a new query.
#[cfg(test)]
pub(super) fn decode_fact(raw: &[u8]) -> Result<proto::SourceFact> {
    check_fact(raw)?;
    Ok(proto::SourceFact::decode(raw)?)
}

#[cfg(test)]
fn decode_entry(mut raw: &[u8]) -> Result<Pair<'_>> {
    let (mut fact, mut card) = (None, None);
    while !raw.is_empty() {
        match decode_key(&mut raw)? {
            (1, WireType::LengthDelimited) if fact.is_none() => {
                let value = bytes(&mut raw, MAX_FACT_BYTES)?;
                check_fact(value)?;
                fact = Some(value);
            }
            (2, WireType::LengthDelimited) if card.is_none() => {
                card = Some(bytes(&mut raw, MAX_PART_BYTES)?);
            }
            _ => return Err("query source entry wire".into()),
        }
    }
    Ok((
        fact.ok_or("missing source fact")?,
        card.ok_or("missing source card")?,
    ))
}

/// Return borrowed originals. Replay decodes each card, verifies the census,
/// and checks order across all pages, observations and legacy parts.
#[cfg(test)]
pub(super) fn decode(mut raw: &[u8]) -> Result<Vec<Pair<'_>>> {
    if raw.len() > MAX_PART_BYTES {
        return Err("query source batch budget".into());
    }
    let mut version = false;
    let mut entries = Vec::new();
    while !raw.is_empty() {
        match decode_key(&mut raw)? {
            (1, WireType::Varint) if !version => {
                if decode_varint(&mut raw)? != u64::from(VERSION) {
                    return Err("query source batch version".into());
                }
                version = true;
            }
            (2, WireType::LengthDelimited) if entries.len() < MAX_ENTRIES => {
                entries.push(decode_entry(bytes(&mut raw, MAX_PART_BYTES)?)?);
            }
            _ => return Err("query source batch wire".into()),
        }
    }
    if !version || entries.is_empty() {
        return Err("incomplete query source batch".into());
    }
    Ok(entries)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fact() -> proto::SourceFact {
        proto::SourceFact {
            operation_id: "operation".into(),
            sequence: 128,
            commit_sha256: vec![42; 32],
        }
    }

    #[test]
    fn generated_schema_matches_borrowed_codec_and_original_order() {
        let mut entries = Vec::new();
        for i in 1..=MAX_ENTRIES {
            let mut source = fact();
            source.sequence = i as u64;
            entries.push(proto::SourceEntry {
                fact_pb: source.encode_to_vec(),
                // The envelope must preserve opaque card bytes, including
                // embedded zeros and both sides of a varint length boundary.
                card_pb: vec![i as u8; 126 + i],
            });
        }
        let expected = proto::SourceBatch {
            schema_version: VERSION,
            entries,
        };
        let pairs: Vec<_> = expected
            .entries
            .iter()
            .map(|entry| (entry.fact_pb.as_slice(), entry.card_pb.as_slice()))
            .collect();
        let parts = encode(pairs.iter().copied()).unwrap();
        assert_eq!(parts.len(), 1);
        assert_eq!(parts[0].0, TYPE);
        let raw = parts[0].1.as_ref();
        assert_eq!(raw, expected.encode_to_vec());
        assert_eq!(decode(raw).unwrap(), pairs);
        assert!(encode(std::iter::empty()).is_err());
        assert!(encode([pairs[0]; MAX_ENTRIES + 1]).is_err());
        let mut excess = expected;
        excess.entries.push(excess.entries[0].clone());
        assert!(decode(&excess.encode_to_vec()).is_err());
    }

    #[test]
    fn encoded_limit_splits_at_whole_entries_and_preserves_legacy_large_cards() {
        let fact = fact().encode_to_vec();
        let card = vec![7; MAX_PART_BYTES];
        let overhead = 2 + field_len(entry_len((&fact, &card))) - MAX_PART_BYTES;
        let exact = &card[..MAX_PART_BYTES - overhead];
        let pair = (fact.as_slice(), exact);
        let parts = encode([pair, pair]).unwrap();
        assert_eq!(parts.len(), 2);
        for (kind, raw) in parts {
            assert_eq!(kind, TYPE);
            assert_eq!(raw.len(), MAX_PART_BYTES);
            assert_eq!(decode(&raw).unwrap(), [pair]);
        }

        let small = (fact.as_slice(), &card[..1]);
        let large = (fact.as_slice(), card.as_slice());
        let parts = encode([small, large, small]).unwrap();
        assert_eq!(parts.len(), 4);
        assert_eq!(decode(&parts[0].1).unwrap(), [small]);
        assert_eq!(parts[1..3], legacy(large));
        assert!(matches!(parts[2].1, Cow::Borrowed(_)));
        assert_eq!(decode(&parts[3].1).unwrap(), [small]);

        // No space left for framing in the same 16 MiB transaction.
        let tail = (fact.as_slice(), &card[..MAX_PART_BYTES - 2 * fact.len()]);
        let parts = encode([large, tail]).unwrap();
        assert_eq!(parts.len(), 4);
        assert!(parts.iter().all(|(_, raw)| matches!(raw, Cow::Borrowed(_))));
        assert_eq!(parts[2..], legacy(tail));
        assert!(encode([large, tail, small]).is_err());
        let oversized = vec![0; MAX_PART_BYTES + 1];
        assert!(encode([(fact.as_slice(), oversized.as_slice())]).is_err());
        assert!(decode(&oversized).is_err());
    }

    #[test]
    fn fact_checks_bound_identity_sequence_digest_and_unique_fields() {
        let maximum = proto::SourceFact {
            operation_id: "x".repeat(256),
            sequence: u64::MAX,
            ..fact()
        };
        let raw = maximum.encode_to_vec();
        assert_eq!(raw.len(), MAX_FACT_BYTES);
        assert_eq!(decode_fact(&raw).unwrap(), maximum);
        for id in ["", "a:b", "a/b", "a\\b", "a\nb", &"x".repeat(257)] {
            let mut value = fact();
            value.operation_id = id.into();
            assert!(decode_fact(&value.encode_to_vec()).is_err());
        }
        let mut value = fact();
        value.sequence = 0;
        assert!(decode_fact(&value.encode_to_vec()).is_err());
        for length in [0, 31, 33] {
            let mut value = fact();
            value.commit_sha256.resize(length, 0);
            assert!(decode_fact(&value.encode_to_vec()).is_err());
        }
        let mut repeated = fact().encode_to_vec();
        repeated.extend([0x10, 1]);
        assert!(decode_fact(&repeated).is_err());
        assert!(encode([(repeated.as_slice(), b"card".as_slice())]).is_err());
    }

    #[test]
    fn malformed_envelopes_and_nested_entries_fail_closed() {
        let entry = proto::SourceEntry {
            fact_pb: fact().encode_to_vec(),
            card_pb: vec![1],
        };
        let mut batch = proto::SourceBatch {
            schema_version: VERSION,
            entries: vec![entry.clone()],
        };
        let good = batch.encode_to_vec();
        for end in 0..good.len() {
            assert!(decode(&good[..end]).is_err());
        }
        assert!(decode(&good[2..]).is_err()); // missing version
        for suffix in [
            &[8, 1][..],
            &[24, 1],
            &[18, 0],
            &[18, 0xff, 0xff, 0xff, 0x7f],
        ] {
            assert!(decode(&[good.as_slice(), suffix].concat()).is_err());
        }
        batch.schema_version = 2;
        assert!(decode(&batch.encode_to_vec()).is_err());
        batch.schema_version = VERSION;
        batch.entries[0].card_pb.clear();
        assert!(decode(&batch.encode_to_vec()).is_err());
        batch.entries[0] = entry.clone();
        batch.entries[0].fact_pb.clear();
        assert!(decode(&batch.encode_to_vec()).is_err());
        batch.entries[0].fact_pb = vec![0x10, 0];
        assert!(decode(&batch.encode_to_vec()).is_err());
        let mut nested = entry.encode_to_vec();
        nested.extend([18, 1, 2]); // duplicate card field
        let mut raw = vec![8, 1];
        prefix(&mut raw, 2, nested.len());
        raw.extend(nested);
        assert!(decode(&raw).is_err());
    }
}
