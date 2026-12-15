//! Backpressure, acknowledgement and termination for the trusted source thread.

use super::{Error, Producer, ProducerOutcome, Result};
use crate::monotonic::Instant;
use morrow_core::channel::{Frame, Kind, Status};
use std::{sync::atomic::Ordering, time::Duration};

impl Producer {
    /// At most one unacknowledged inbound frame. Waiting is bounded by the original deadline.
    pub fn push(&self, bytes: Vec<u8>, cursor: Vec<u8>) -> Result<()> {
        self.push_sequence(bytes, cursor).map(|_| ())
    }
    fn push_sequence(&self, bytes: Vec<u8>, cursor: Vec<u8>) -> Result<u64> {
        if bytes.is_empty()
            || bytes.len() > self.resource.max_frame_bytes as usize
            || cursor.len() > morrow_core::channel::MAX_CURSOR_BYTES
            || (self.resource.source.kind == Kind::ByteStream && !cursor.is_empty())
        {
            return Err(Error::Invalid);
        }
        // Keep the context alive outside every queue lock; its final Drop closes
        // resources and must never run while this producer holds its own queue.
        let context = self.resource.context.upgrade().ok_or(Error::Denied)?;
        loop {
            self.resource.gate()?;
            let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
            self.resource.check_locked(&mut queue)?;
            if queue.cause.is_some() || queue.eof {
                return Err(Error::Closed);
            }
            if queue.frame.is_none() {
                let sequence = queue.next_sequence.checked_add(1).ok_or(Error::Limit)?;
                let source = self
                    .resource
                    .source_guard
                    .lock()
                    .map_err(|_| Error::Unknown)?
                    .clone();
                if let Some(source) = source
                    && let Err(error) = source.check_frame(sequence, &bytes, &cursor)
                {
                    self.resource.close_locked(
                        &mut queue,
                        match error {
                            Error::Expired => Status::Expired,
                            Error::Denied => Status::Revoked,
                            _ => Status::Unknown,
                        },
                    );
                    return Err(error);
                }
                context.reserve(1, bytes.len() as u64, false)?;
                self.resource.check_locked(&mut queue)?;
                queue.next_sequence = sequence;
                queue.frame = Some(Frame {
                    sequence,
                    source_epoch: self.resource.epoch,
                    bytes,
                    cursor,
                });
                queue.delivered = false;
                self.resource.changed.notify_all();
                return Ok(sequence);
            }
            let wait = self
                .resource
                .deadline
                .checked_duration_since(Instant::now())
                .ok_or(Error::Expired)?
                .min(Duration::from_millis(25));
            let (next, _) = self
                .resource
                .changed
                .wait_timeout(queue, wait)
                .map_err(|_| Error::Unknown)?;
            drop(next);
        }
    }
    /// Check this exact frame's committed ACK without waiting or reading a source.
    /// Duplex adapters may service bounded outgoing work while this is false;
    /// it never authorizes reading the next inbound event or refunds credit.
    pub fn try_acked(&self, sequence: u64) -> Result<bool> {
        self.resource.gate()?;
        let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
        self.resource.check_locked(&mut queue)?;
        if queue.cause.is_some() {
            return Err(Error::Closed);
        }
        if sequence == 0 || sequence > queue.next_sequence || sequence < queue.last_acked {
            return Err(Error::Invalid);
        }
        Ok(sequence == queue.last_acked)
    }
    /// Wait for the exact original frame's committed consumption ACK. No refund,
    /// source read or network operation is performed while waiting.
    pub fn wait_acked(&self, sequence: u64) -> Result<()> {
        loop {
            self.resource.gate()?;
            let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
            self.resource.check_locked(&mut queue)?;
            if queue.cause.is_some() {
                return Err(Error::Closed);
            }
            if sequence == 0 || sequence > queue.next_sequence || sequence < queue.last_acked {
                return Err(Error::Invalid);
            }
            if sequence == queue.last_acked {
                return Ok(());
            }
            let wait = self
                .resource
                .deadline
                .checked_duration_since(Instant::now())
                .ok_or(Error::Expired)?
                .min(Duration::from_millis(25));
            let (next, _) = self
                .resource
                .changed
                .wait_timeout(queue, wait)
                .map_err(|_| Error::Unknown)?;
            drop(next);
        }
    }
    /// Preserve push's admission semantics, then await this frame's exact ACK
    /// before the adapter asks its upstream source for another event.
    pub fn push_and_wait_acked(&self, bytes: Vec<u8>, cursor: Vec<u8>) -> Result<()> {
        let sequence = self.push_sequence(bytes, cursor)?;
        self.wait_acked(sequence)
    }
    /// Accepted by the local broker is not proof that this trusted peer observed it.
    pub fn receive_sent(&self) -> Result<Option<(u64, Vec<u8>)>> {
        self.resource.gate()?;
        let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
        self.resource.check_locked(&mut queue)?;
        if queue.cause.is_some() {
            return Err(Error::Closed);
        }
        let sent = queue.sent.take();
        if let Some((sequence, _)) = &sent {
            queue.observed_sequence = *sequence;
        }
        self.resource.changed.notify_all();
        Ok(sent)
    }
    /// Blocking source-thread read, bounded by the original grant's deadline and revocation.
    /// This method is never called from a Wasm host callback.
    pub fn wait_sent(&self) -> Result<(u64, Vec<u8>)> {
        loop {
            self.resource.gate()?;
            let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
            self.resource.check_locked(&mut queue)?;
            if queue.cause.is_some() {
                return Err(Error::Closed);
            }
            if let Some(sent) = queue.sent.take() {
                queue.observed_sequence = sent.0;
                self.resource.changed.notify_all();
                return Ok(sent);
            }
            let wait = self
                .resource
                .deadline
                .checked_duration_since(Instant::now())
                .ok_or(Error::Expired)?
                .min(Duration::from_millis(25));
            let (next, _) = self
                .resource
                .changed
                .wait_timeout(queue, wait)
                .map_err(|_| Error::Unknown)?;
            drop(next);
        }
    }
    /// Explicit source EOF. Pending inbound data remains available for its original ACK.
    pub fn finish(mut self) -> Result<()> {
        self.resource.gate()?;
        let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
        self.resource.check_locked(&mut queue)?;
        if queue.cause.is_some() {
            return Err(Error::Closed);
        }
        queue.eof = true;
        queue.producer_outcome = ProducerOutcome::Eof;
        if queue.frame.is_none() {
            queue.cause = Some(Status::Closed);
            self.resource.source_closed.store(true, Ordering::Release);
            queue.sent = None;
        }
        self.finished = true;
        self.resource.changed.notify_all();
        Ok(())
    }
}
impl Drop for Producer {
    fn drop(&mut self) {
        if !self.finished {
            let mut queue = self
                .resource
                .queues
                .lock()
                .unwrap_or_else(|e| e.into_inner());
            // Record the uncertain source outcome and its first terminal cause
            // atomically. Cleanup must not insert Closed between these facts.
            queue.producer_outcome = ProducerOutcome::Unknown;
            self.resource.close_locked(&mut queue, Status::Unknown);
        }
    }
}
