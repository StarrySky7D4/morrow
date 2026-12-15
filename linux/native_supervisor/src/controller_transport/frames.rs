//! Frame admission, nonblocking reads and writes, and transport retirement.

use super::*;
use std::io::Read;
use subtle::ConstantTimeEq;
use zeroize::Zeroize;

impl CapabilityTransport {
    pub fn bound_artifact_digest(&self) -> [u8; 32] {
        self.artifact
    }
    pub fn queued_bytes(&self) -> usize {
        self.queued_bytes
    }
    pub fn healthy(&self) -> bool {
        !self.failed && !self.eof
    }
    fn reject(&mut self, message: &'static str) -> io::Error {
        self.failed = true;
        invalid(message)
    }
    fn now(&mut self, now: Duration) -> io::Result<()> {
        if self
            .current_context
            .is_some_and(|pid| pid != std::process::id())
        {
            return Err(self.reject("current controller endpoint process changed"));
        }
        if now < self.last_now {
            return Err(self.reject("controller transport clock regression"));
        }
        self.last_now = now;
        if self.failed {
            return Err(invalid("controller transport already failed"));
        }
        Ok(())
    }
    pub fn queue(&mut self, kind: FrameKind, payload: &[u8], now: Duration) -> io::Result<()> {
        self.now(now)?;
        if !self.healthy() || !self.role.sends(kind) || !payload_valid(kind, payload.len()) {
            return Err(self.reject("controller output role/payload policy"));
        }
        let length = FRAME_PREFIX + payload.len();
        if self.outgoing.len() >= MAX_QUEUED_FRAMES
            || self.queued_bytes + length + 4 > MAX_QUEUE_BYTES
        {
            return Err(self.reject("controller output queue budget"));
        }
        let sequence = self
            .sent
            .checked_add(1)
            .ok_or_else(|| self.reject("controller output sequence exhausted"))?;
        let mut bytes = Zeroizing::new(Vec::with_capacity(length + 4));
        bytes.extend_from_slice(&(length as u32).to_le_bytes());
        bytes.extend_from_slice(b"MCTL");
        bytes.extend_from_slice(&[1, self.role as u8, kind as u8, 0]);
        bytes.extend_from_slice(&sequence.to_le_bytes());
        bytes.extend_from_slice(&self.session);
        bytes.extend_from_slice(&*self.capability);
        bytes.extend_from_slice(payload);
        let deadline = now
            .checked_add(self.limits.frame_timeout)
            .ok_or_else(|| self.reject("controller output deadline overflow"))?;
        self.queued_bytes += bytes.len();
        self.sent = sequence;
        self.outgoing.push_back(Pending {
            bytes,
            offset: 0,
            deadline,
        });
        Ok(())
    }
    /// true means every queued frame physically completed. false is still a
    /// pending original offset, never permission to replay it from byte zero.
    pub fn poll_write(&mut self, now: Duration) -> io::Result<bool> {
        self.now(now)?;
        let mut written = 0;
        for _ in 0..POLL_ATTEMPTS {
            let Some(frame) = self.outgoing.front_mut() else {
                return Ok(true);
            };
            if now >= frame.deadline {
                return Err(self.reject("controller output deadline expired"));
            }
            let amount = (frame.bytes.len() - frame.offset).min(POLL_BYTES - written);
            if amount == 0 {
                return Ok(false);
            }
            let writer = self
                .writer
                .as_mut()
                .ok_or(invalid("controller writer retired"))?;
            match writer.write(&frame.bytes[frame.offset..frame.offset + amount]) {
                Ok(0) => return Err(self.reject("zero controller write")),
                Ok(count) => {
                    frame.offset += count;
                    written += count;
                    if frame.offset == frame.bytes.len() {
                        let frame = self.outgoing.pop_front().unwrap();
                        self.queued_bytes -= frame.bytes.len();
                    }
                    if written >= POLL_BYTES {
                        return Ok(self.outgoing.is_empty());
                    }
                }
                Err(error) if error.kind() == io::ErrorKind::WouldBlock => return Ok(false),
                Err(error) if error.kind() == io::ErrorKind::Interrupted => continue,
                Err(_) => return Err(self.reject("controller write failed")),
            }
        }
        Ok(self.outgoing.is_empty())
    }
    pub fn poll_read(&mut self, now: Duration) -> io::Result<FrameRead> {
        self.now(now)?;
        if self.eof {
            return Ok(FrameRead::Eof);
        }
        if self
            .started
            .is_some_and(|first| now.saturating_sub(first) >= self.limits.frame_timeout)
        {
            return Err(self.reject("controller input original deadline expired"));
        }
        let mut buffer = Zeroizing::new([0u8; 4096]);
        let mut total = 0;
        for _ in 0..POLL_ATTEMPTS {
            let amount = (self.target - self.rx.len())
                .min(buffer.len())
                .min(POLL_BYTES - total);
            if amount == 0 {
                return Ok(FrameRead::Pending);
            }
            let reader = self
                .reader
                .as_mut()
                .ok_or(invalid("controller reader retired"))?;
            match reader.read(&mut buffer[..amount]) {
                Ok(0) => {
                    if !self.rx.is_empty() {
                        return Err(self.reject("truncated controller frame"));
                    }
                    self.eof = true;
                    return Ok(FrameRead::Eof);
                }
                Ok(count) => {
                    self.started.get_or_insert(now);
                    self.rx.extend_from_slice(&buffer[..count]);
                    total += count;
                    if self.target == 4 && self.rx.len() == 4 {
                        let body = u32::from_le_bytes(self.rx[..4].try_into().unwrap()) as usize;
                        if !(FRAME_PREFIX..=FRAME_PREFIX + MAX_CONTROL_PAYLOAD).contains(&body) {
                            return Err(self.reject("controller input length budget"));
                        }
                        self.target = body + 4;
                    }
                    if self.target > 4 && self.rx.len() == self.target {
                        let result = self.decode();
                        self.rx.zeroize();
                        self.target = 4;
                        self.started = None;
                        return result.map(FrameRead::Frame);
                    }
                    if total >= POLL_BYTES {
                        return Ok(FrameRead::Pending);
                    }
                }
                Err(error) if error.kind() == io::ErrorKind::WouldBlock => {
                    return Ok(FrameRead::Pending);
                }
                Err(error) if error.kind() == io::ErrorKind::Interrupted => continue,
                Err(_) => return Err(self.reject("controller read failed")),
            }
        }
        Ok(FrameRead::Pending)
    }
    fn decode(&mut self) -> io::Result<AuthenticatedFrame> {
        let frame = &self.rx[4..];
        let expected_role = if self.role == Role::Controller {
            Role::Supervisor
        } else {
            Role::Controller
        };
        if &frame[..4] != b"MCTL"
            || frame[4] != 1
            || frame[5] != expected_role as u8
            || frame[7] != 0
            || frame[16..48] != self.session
            || !bool::from(frame[48..80].ct_eq(&*self.capability))
        {
            return Err(self.reject("controller frame authentication/session/role mismatch"));
        }
        let kind = match frame[6] {
            1 => FrameKind::Data,
            2 => FrameKind::Heartbeat,
            3 => FrameKind::GracefulClose,
            4 => FrameKind::Reply,
            5 => FrameKind::Status,
            6 => FrameKind::Diagnostic,
            _ => return Err(self.reject("unknown controller frame kind")),
        };
        if !self.role.accepts(kind) || !payload_valid(kind, frame.len() - FRAME_PREFIX) {
            return Err(self.reject("controller input kind/payload policy"));
        }
        let sequence = u64::from_le_bytes(frame[8..16].try_into().unwrap());
        if self.received.checked_add(1) != Some(sequence) {
            return Err(self.reject("controller input sequence replay/gap"));
        }
        let result = AuthenticatedFrame {
            kind,
            sequence,
            session: self.session,
            payload: Zeroizing::new(frame[FRAME_PREFIX..].to_vec()),
        };
        self.received = sequence;
        Ok(result)
    }
    /// Explicit IO retirement is distinct from EOF/reap. Nonblocking syscalls
    /// have already returned; no async worker or pending kernel buffer escapes.
    pub fn retire(&mut self) {
        self.failed = true;
        self.reader.take();
        self.writer.take();
        self.outgoing.clear();
        self.queued_bytes = 0;
        self.rx.zeroize();
        self.started = None;
        self.capability.zeroize();
    }
    pub fn io_retired(&self) -> bool {
        self.reader.is_none()
            && self.writer.is_none()
            && self.outgoing.is_empty()
            && self.rx.is_empty()
    }
}
fn payload_valid(kind: FrameKind, length: usize) -> bool {
    match kind {
        FrameKind::Data => (1..=MAX_CONTROL_PAYLOAD).contains(&length),
        FrameKind::Heartbeat | FrameKind::GracefulClose => length == 0,
        FrameKind::Reply => length <= MAX_CONTROL_PAYLOAD,
        FrameKind::Status | FrameKind::Diagnostic => length <= 4096,
    }
}
