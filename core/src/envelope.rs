//! Versioned Protobuf + LZ4 container. SHA-256 detects corruption, not authorship.
use crate::{
    Error, Result,
    content::{CardRecord, MAX_RECORD_BYTES},
};
use sha2::{Digest, Sha256};
const MAGIC: &[u8; 8] = b"MORROWC1";
const HEADER: usize = 50; // magic + version(u16) + raw/packed lengths(u32) + SHA-256
const RAW_LENGTH: std::ops::Range<usize> = 10..14;

/// Untrusted scheduling hint only. Even a matching length says nothing about
/// the validity of the envelope or the amount of memory it may be granted.
#[cfg(not(target_arch = "wasm32"))]
pub(crate) fn raw_length_hint(bytes: &[u8]) -> Option<usize> {
    Some(u32::from_le_bytes(bytes.get(RAW_LENGTH)?.try_into().ok()?) as usize)
}

pub const MAX_CONTAINER_BYTES: usize = MAX_RECORD_BYTES + MAX_RECORD_BYTES / 255 + 128;
pub fn encode(card: &CardRecord) -> Result<Vec<u8>> {
    pack(MAGIC, &card.encode(), MAX_RECORD_BYTES)
}
pub(crate) fn pack(magic: &[u8; 8], raw: &[u8], limit: usize) -> Result<Vec<u8>> {
    if raw.len() > limit {
        return Err(Error::Limit);
    }
    let packed = lz4_flex::block::compress(raw);
    let mut result = Vec::with_capacity(HEADER + packed.len());
    result.extend_from_slice(magic);
    result.extend_from_slice(&1u16.to_le_bytes());
    result.extend_from_slice(&(raw.len() as u32).to_le_bytes());
    result.extend_from_slice(&(packed.len() as u32).to_le_bytes());
    result.extend_from_slice(&Sha256::digest(raw));
    result.extend_from_slice(&packed);
    Ok(result)
}
pub fn decode(bytes: &[u8]) -> Result<CardRecord> {
    CardRecord::decode(&unpack(MAGIC, bytes, MAX_RECORD_BYTES)?)
}
pub(crate) fn unpack(magic: &[u8; 8], bytes: &[u8], limit: usize) -> Result<Vec<u8>> {
    unpack_with_digest(magic, bytes, limit, None).map(|(raw, _)| raw)
}

/// Per scan lane, retain at most 1 MiB of exact bytes and the SHA state
/// after those bytes. No digest or validation decision is reused. In
/// particular, even a previous *invalid* header cannot affect a later hash.
#[derive(Default)]
pub(crate) struct PrefixHash {
    bytes: Box<[u8]>,
    state: Sha256,
}

impl PrefixHash {
    fn digest(&mut self, raw: &[u8]) -> [u8; 32] {
        // Leave a varying tail while making the prefix a whole number of
        // compression blocks. Small records use the ordinary one-shot path.
        const BLOCK: usize = 32 * 1024;
        let len = raw.len().min(1024 * 1024) / BLOCK * BLOCK;
        if len == 0 {
            return Sha256::digest(raw).into();
        }
        let (prefix, tail) = raw.split_at(len);
        if self.bytes.as_ref() != prefix {
            self.state = Sha256::new().chain_update(prefix);
            if self.bytes.len() == len {
                self.bytes.copy_from_slice(prefix);
            } else {
                // Drop the old allocation before reserving a different length.
                self.bytes = Box::default();
                self.bytes = prefix.into();
            }
        }
        self.state.clone().chain_update(tail).finalize().into()
    }
}

/// Return the computed digest only after comparing it with the envelope header.
/// Callers with an independent trusted reference must still compare against it.
pub(crate) fn unpack_with_digest(
    magic: &[u8; 8],
    bytes: &[u8],
    limit: usize,
    prefix: Option<&mut PrefixHash>,
) -> Result<(Vec<u8>, [u8; 32])> {
    unpack_reusing(magic, bytes, limit, prefix, Vec::new())
}

/// The caller gives up the allocation on error. No raw bytes are returned
/// until the same envelope checks as a fresh decode have completed.
pub(crate) fn unpack_reusing(
    magic: &[u8; 8],
    bytes: &[u8],
    limit: usize,
    prefix: Option<&mut PrefixHash>,
    mut raw: Vec<u8>,
) -> Result<(Vec<u8>, [u8; 32])> {
    if bytes.len() > limit + limit / 255 + 128 {
        return Err(Error::Limit);
    }
    if bytes.len() < HEADER || &bytes[..8] != magic {
        return Err(Error::Invalid("container header"));
    }
    if u16::from_le_bytes(bytes[8..10].try_into().unwrap()) != 1 {
        return Err(Error::UnsupportedVersion);
    }
    let raw_len = u32::from_le_bytes(bytes[RAW_LENGTH].try_into().unwrap()) as usize;
    let packed_len = u32::from_le_bytes(bytes[14..18].try_into().unwrap()) as usize;
    if raw_len > limit {
        return Err(Error::Limit);
    }
    if bytes.len() - HEADER != packed_len {
        return Err(Error::Invalid("container length"));
    }
    if raw.capacity() < raw_len {
        drop(raw);
        raw = vec![0; raw_len];
    } else {
        // Match a fresh zeroed destination, even for a malformed LZ4 block.
        raw.clear();
        raw.resize(raw_len, 0);
    }
    let written = lz4_flex::block::decompress_into(&bytes[HEADER..], &mut raw)
        .map_err(|_| Error::Invalid("lz4"))?;
    if written != raw_len {
        return Err(Error::Invalid("decoded length"));
    }
    let digest: [u8; 32] = match prefix {
        Some(cache) => cache.digest(&raw),
        None => Sha256::digest(&raw).into(),
    };
    if digest[..] != bytes[18..HEADER] {
        return Err(Error::Integrity);
    }
    Ok((raw, digest))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[cfg(not(target_arch = "wasm32"))]
    #[test]
    fn length_hint_only_reads_the_available_length_word() {
        let mut bytes = pack(MAGIC, &[42; 513], 1024).unwrap();
        for end in 0..14 {
            assert_eq!(raw_length_hint(&bytes[..end]), None);
        }
        assert_eq!(raw_length_hint(&bytes[..14]), Some(513));
        bytes[10..14].copy_from_slice(&u32::MAX.to_le_bytes());
        assert_eq!(raw_length_hint(&bytes), Some(u32::MAX as usize));
        assert_eq!(unpack(MAGIC, &bytes, 1024), Err(Error::Limit));
        bytes[0] ^= 1;
        assert_eq!(raw_length_hint(&bytes), Some(u32::MAX as usize));
        assert_eq!(
            unpack(MAGIC, &bytes, 1024),
            Err(Error::Invalid("container header"))
        );
    }

    #[test]
    fn reused_destination_preserves_length_lz4_and_digest_failures() {
        let good = pack(MAGIC, &[17; 512], 1024).unwrap();
        let mut wrong_length = good.clone();
        wrong_length[10..14].copy_from_slice(&513u32.to_le_bytes());
        let mut truncated = good[..HEADER + 1].to_vec();
        truncated[14..18].copy_from_slice(&1u32.to_le_bytes());
        truncated[HEADER] = 0xf0;
        let mut wrong_digest = good.clone();
        wrong_digest[18] ^= 1;
        for (bytes, expected) in [
            (wrong_length, Error::Invalid("decoded length")),
            (truncated, Error::Invalid("lz4")),
            (wrong_digest, Error::Integrity),
        ] {
            assert_eq!(unpack(MAGIC, &bytes, 1024).unwrap_err(), expected);
            assert_eq!(
                unpack_reusing(MAGIC, &bytes, 1024, None, vec![0xa5; 1024]).unwrap_err(),
                expected
            );
        }
    }

    #[test]
    fn invalid_first_header_never_seeds_a_digest_decision() {
        let mut raw = vec![47; 96 * 1024 + 3];
        let mut bad = pack(MAGIC, &raw, raw.len()).unwrap();
        bad[18] ^= 1;
        let mut prefix = PrefixHash::default();
        assert_eq!(
            unpack_with_digest(MAGIC, &bad, raw.len(), Some(&mut prefix)),
            Err(Error::Integrity)
        );
        *raw.last_mut().unwrap() ^= 1;
        let next = pack(MAGIC, &raw, raw.len()).unwrap();
        let expected: [u8; 32] = Sha256::digest(&raw).into();
        assert_eq!(
            unpack_with_digest(MAGIC, &next, raw.len(), Some(&mut prefix)),
            Ok((raw, expected))
        );
    }

    #[test]
    fn prefix_matches_full_digest_for_hits_changes_and_alternating_sizes() {
        let mut prefix = PrefixHash::default();
        let cap = 1 << 20;
        let step = 32 * 1024;
        for n in [
            0,
            step - 1,
            step,
            step + 1,
            step * 2 - 1,
            cap - 1,
            cap,
            cap + 1,
            cap + step,
            step + 1,
        ] {
            let mut data = vec![21; n];
            let expected: [u8; 32] = Sha256::digest(&data).into();
            for _ in 0..2 {
                assert_eq!(prefix.digest(&data), expected);
                assert!(prefix.bytes.len() <= cap);
            }
            if n == 0 {
                continue;
            }
            for at in [0, n / 2, (n - 1).min(step - 1), (n - 1).min(cap - 1), n - 1] {
                data[at] ^= 1;
                let changed: [u8; 32] = Sha256::digest(&data).into();
                assert_ne!(expected, changed);
                assert_eq!(prefix.digest(&data), changed);
                data[at] ^= 1;
                assert_eq!(prefix.digest(&data), expected);
            }
        }
    }
}
