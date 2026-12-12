//! Scratch space for one scan lane in one stable read transaction.
//! Skip writes only for immutable cached chunks at the very same offset.
//! Each reconstructed container must still pass its own full SHA-256 check.
use super::{CHUNK_BYTES, Error, Result};
use crate::task_evidence::MAX_CONTAINER_BYTES;

pub(super) const REUSE_LIMIT: usize = 1024 * 1024;
const SLOTS: usize = REUSE_LIMIT / CHUNK_BYTES;

#[derive(Default)]
enum State {
    #[default]
    Idle,
    Writing {
        len: usize,
        filled: usize,
    },
    #[cfg(any(not(target_arch = "wasm32"), test))]
    Loaned {
        address: usize,
        len: usize,
    },
    InvalidLength,
}

#[derive(Default)]
pub(super) struct Scratch {
    bytes: Vec<u8>,
    keys: [Option<[u8; 32]>; SLOTS],
    state: State,
    #[cfg(test)]
    copied: usize,
}

impl Scratch {
    pub(super) fn begin(&mut self, len: usize) {
        // An abandoned write, missing return, or growth past capacity
        // invalidates every position. Release first, then allocate.
        if !matches!(self.state, State::Idle)
            || len == 0
            || len > REUSE_LIMIT
            || len > self.bytes.capacity()
        {
            *self = Self::default();
        }
        if len == 0 || len > MAX_CONTAINER_BYTES {
            self.state = State::InvalidLength;
            return;
        }
        if self.bytes.capacity() < len {
            let capacity = if len <= REUSE_LIMIT {
                len.next_multiple_of(CHUNK_BYTES)
            } else {
                len
            };
            self.bytes = Vec::with_capacity(capacity);
        } else if self.bytes.len() != len {
            // A partial tail with changed length is never interchangeable.
            let keep = self.bytes.len().min(len) / CHUNK_BYTES;
            self.bytes.truncate(keep * CHUNK_BYTES);
            self.keys[keep..].fill(None);
        }
        self.state = State::Writing { len, filled: 0 };
        #[cfg(test)]
        {
            self.copied = 0;
        }
    }

    // Some(key) is valid only for a verified entry in the scan's append-only
    // cache. No identity is retained for uncached bytes, even if equal.
    pub(super) fn put(
        &mut self,
        ordinal: usize,
        cached: Option<[u8; 32]>,
        payload: &[u8],
    ) -> Result<()> {
        let State::Writing { len, filled } = self.state else {
            return Err(self.abort());
        };
        if filled >= len
            || ordinal != filled / CHUNK_BYTES
            || payload.len() != (len - filled).min(CHUNK_BYTES)
        {
            return Err(self.abort());
        }
        let end = filled + payload.len();
        let reuse = if len <= REUSE_LIMIT {
            let previous = std::mem::replace(&mut self.keys[ordinal], cached);
            cached.is_some() && cached == previous && self.bytes.len() >= end
        } else {
            false
        };
        if !reuse {
            if self.bytes.len() >= end {
                self.bytes[filled..end].copy_from_slice(payload);
            } else {
                self.bytes.truncate(filled);
                self.bytes.extend_from_slice(payload);
            }
            #[cfg(test)]
            {
                self.copied += payload.len();
            }
        }
        self.state = State::Writing { len, filled: end };
        Ok(())
    }

    pub(super) fn finish(&mut self) -> Result<Vec<u8>> {
        let State::Writing { len, filled } = self.state else {
            return Err(self.abort());
        };
        if filled != len || self.bytes.len() != len {
            return Err(self.abort());
        }
        let bytes = std::mem::take(&mut self.bytes);
        self.state = State::Idle;
        #[cfg(any(not(target_arch = "wasm32"), test))]
        if len <= REUSE_LIMIT {
            self.state = State::Loaned {
                address: bytes.as_ptr().addr(),
                len,
            };
        }
        Ok(bytes)
    }

    // The caller returns the exact unmodified Vec after read-only use.
    // Reject late or unrelated returns without disturbing a new write.
    #[cfg(any(not(target_arch = "wasm32"), test))]
    pub(super) fn reclaim(&mut self, bytes: Vec<u8>) {
        if let State::Loaned { address, len } = self.state
            && bytes.as_ptr().addr() == address
            && bytes.len() == len
            && bytes.capacity() <= REUSE_LIMIT
        {
            self.bytes = bytes;
            self.state = State::Idle;
        }
    }

    fn abort(&mut self) -> Error {
        let invalid = matches!(self.state, State::InvalidLength);
        *self = Self::default();
        if invalid {
            Error::Limit
        } else {
            Error::Integrity
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn copies_only_changed_or_uncached_positions() {
        let mut scratch = Scratch::default();
        let a = vec![1; CHUNK_BYTES];
        let b = vec![2; CHUNK_BYTES];
        let key = Some([1; 32]);
        let len = 2 * CHUNK_BYTES + 3;
        for (first, second, second_key, copied) in [
            (&a, &b, Some([2; 32]), len),
            (&a, &b, Some([2; 32]), 3),
            (&a, &a, key, CHUNK_BYTES + 3),
            (&a, &b, None, CHUNK_BYTES + 3),
            (&a, &a, key, CHUNK_BYTES + 3),
        ] {
            scratch.begin(len);
            scratch.put(0, key, first).unwrap();
            scratch.put(1, second_key, second).unwrap();
            scratch.put(2, None, b"xyz").unwrap();
            let bytes = scratch.finish().unwrap();
            assert_eq!(scratch.copied, copied);
            assert_eq!(bytes, [&first[..], &second[..], b"xyz"].concat());
            scratch.reclaim(bytes);
        }
    }

    #[test]
    fn resize_and_one_shot_never_retain_stale_tails() {
        let mut scratch = Scratch::default();
        for len in [
            REUSE_LIMIT,
            CHUNK_BYTES + 1,
            CHUNK_BYTES + 9,
            CHUNK_BYTES,
            REUSE_LIMIT,
            REUSE_LIMIT + 1,
            CHUNK_BYTES + 4,
        ] {
            let sample = vec![23; len];
            scratch.begin(len);
            for (i, payload) in sample.chunks(CHUNK_BYTES).enumerate() {
                let key = (payload.len() == CHUNK_BYTES).then_some([23; 32]);
                scratch.put(i, key, payload).unwrap();
            }
            let bytes = scratch.finish().unwrap();
            assert_eq!(bytes, sample);
            scratch.reclaim(bytes);
            assert!(scratch.bytes.capacity() <= REUSE_LIMIT);
            if len > REUSE_LIMIT {
                assert_eq!(scratch.bytes.capacity(), 0);
                assert!(scratch.keys.iter().all(Option::is_none));
            }
        }
    }

    #[test]
    fn failed_and_abandoned_writes_and_late_returns_discard_identity() {
        let mut scratch = Scratch::default();
        let key = Some([1; 32]);
        let write = |s: &mut Scratch| {
            s.begin(1);
            s.put(0, key, &[1]).unwrap();
            let bytes = s.finish().unwrap();
            assert_eq!(s.copied, 1);
            bytes
        };
        let late = write(&mut scratch);
        scratch.reclaim(vec![2]);
        scratch.begin(1);
        scratch.reclaim(late);
        scratch.put(0, key, &[1]).unwrap();
        assert_eq!(scratch.copied, 1);
        let bytes = scratch.finish().unwrap();
        assert_eq!(bytes, [1]);
        scratch.reclaim(bytes);
        scratch.begin(1);
        assert_eq!(scratch.put(usize::MAX, key, &[1]), Err(Error::Integrity));
        let bytes = write(&mut scratch);
        scratch.reclaim(bytes);
        scratch.begin(1);
        scratch.put(0, None, &[2]).unwrap();
        drop(write(&mut scratch));
        drop(write(&mut scratch));
    }

    #[test]
    fn rejects_bad_lengths_order_gaps_and_extra_chunks() {
        let mut scratch = Scratch::default();
        for n in [0, MAX_CONTAINER_BYTES + 1, usize::MAX] {
            scratch.begin(n);
            assert_eq!(scratch.bytes.capacity(), 0);
            assert_eq!(scratch.finish(), Err(Error::Limit));
        }
        scratch.begin(1);
        assert_eq!(scratch.put(0, None, &[]), Err(Error::Integrity));
        scratch.begin(1);
        assert_eq!(scratch.put(0, None, &[1, 2]), Err(Error::Integrity));
        scratch.begin(1);
        assert_eq!(scratch.finish(), Err(Error::Integrity));
        scratch.begin(1);
        scratch.put(0, None, &[1]).unwrap();
        assert_eq!(scratch.put(1, None, &[1]), Err(Error::Integrity));
        assert_eq!(scratch.finish(), Err(Error::Integrity));
    }
}
