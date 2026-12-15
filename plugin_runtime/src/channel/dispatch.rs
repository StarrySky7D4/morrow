//! Request admission, queue transitions and response construction.

use super::{ChannelBroker, Error, Result, SourceGuard};
use crate::manager::{ManagedInstance, Manager};
use morrow_core::{
    channel::{Action, Frame, Request, Response, Status},
    dispatch::HostRuntime,
};
use std::sync::atomic::Ordering;

impl ChannelBroker {
    pub fn dispatch(
        &self,
        manager: &Manager,
        host: &mut HostRuntime,
        instance: &ManagedInstance,
        request: &Request,
        now: u64,
    ) -> Result<Response> {
        self.owner(manager, host, instance)?;
        let digest = request.digest().map_err(|_| Error::Invalid)?;
        if request.reference != self.resource.reference
            || request.source_epoch != self.resource.epoch
        {
            return Err(Error::Denied);
        }
        let cleanup = matches!(request.action, Action::Close | Action::Query);
        let gate = self.gate(manager, host, instance, now);
        let mut frame = None;
        let mut status = if let Err(error) = gate {
            if !cleanup {
                return self.response(
                    request,
                    digest,
                    match error {
                        Error::Expired => Status::Expired,
                        Error::Invalid => Status::Unknown,
                        _ => Status::Revoked,
                    },
                    None,
                );
            }
            self.resource.reap()
        } else {
            match self.context.reserve(0, 0, true) {
                Ok(()) => Status::Ready,
                Err(Error::Limit) => Status::Limit,
                Err(Error::Expired) => {
                    self.resource.close(Status::Expired);
                    Status::Expired
                }
                Err(_) => Status::Unknown,
            }
        };
        if cleanup {
            status = if matches!(request.action, Action::Close) {
                self.cleanup()
            } else {
                self.resource.reap()
            };
        } else if status == Status::Ready {
            // Authorization is rechecked before accessing data and before delivering it.
            self.resource.gate()?;
            let mut queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
            self.resource.check_locked(&mut queue)?;
            if let Some(cause) = queue.cause {
                status = cause;
            } else {
                match &request.action {
                    Action::Receive {
                        last_acked,
                        credit_bytes,
                    } => {
                        if *last_acked != queue.last_acked {
                            status = Status::Invalid;
                        } else if let Some(pending) = &queue.frame {
                            if *credit_bytes < pending.bytes.len() as u32 {
                                status = Status::Limit;
                            } else {
                                frame = Some(pending.clone());
                                queue.delivered = true;
                                status = Status::Frame;
                            }
                        } else {
                            status = Status::Idle;
                        }
                    }
                    Action::Ack {
                        sequence,
                        frame_sha256,
                        cursor,
                    } => {
                        let valid = queue.delivered
                            && queue.frame.as_ref().is_some_and(|pending| {
                                pending.sequence == *sequence
                                    && pending.digest().ok().as_ref() == Some(frame_sha256)
                                    && &pending.cursor == cursor
                            });
                        if !valid {
                            status = Status::Invalid;
                        } else {
                            if let Some(subscription) = self.resource.source.checkpoint_scope {
                                let durable = (|| -> Result<()> {
                                    let pending =
                                        queue.frame.as_ref().expect("validated original frame");
                                    let checkpoint = host
                                        .store_local()
                                        .channel_checkpoint(&subscription, &self.resource.epoch)
                                        .map_err(|_| Error::Unknown)?;
                                    let ack = Response {
                                        call_id: request.call_id,
                                        request_sha256: digest,
                                        reference: request.reference,
                                        source_epoch: request.source_epoch,
                                        status: Status::Acked,
                                        frame: None,
                                        last_acked: *sequence,
                                        accepted_sequence: 0,
                                        resource_reclaimed: false,
                                    };
                                    #[cfg(feature = "fault-injection")]
                                    let mut commit_checks = 0u8;
                                    let mode = match self.resource.source_guard.lock().map_err(|_| Error::Unknown)?.as_ref() {
                                        Some(SourceGuard::Changes(state)) => state.checkpoint_mode,
                                        _ => morrow_core::changes_metadata::CheckpointMode::Independent,
                                    };
                                    host.store_local_mut()
                                        .commit_channel_ack_with_mode(
                                            &subscription,
                                            checkpoint.as_ref(),
                                            &pending.encode().map_err(|_| Error::Invalid)?,
                                            &request.encode().map_err(|_| Error::Invalid)?,
                                            &ack.encode().map_err(|_| Error::Invalid)?,
                                            mode,
                                            || {
                                                #[cfg(feature = "fault-injection")]
                                                {
                                                    commit_checks += 1;
                                                    if commit_checks == 2 {
                                                        let source = self
                                                            .resource
                                                            .source_guard
                                                            .lock()
                                                            .map_err(|_| {
                                                                morrow_core::Error::Invalid(
                                                                    "source guard",
                                                                )
                                                            })?
                                                            .clone();
                                                        if let Some(SourceGuard::Changes(state)) =
                                                            source
                                                        {
                                                            state.before_final_commit();
                                                        }
                                                    }
                                                }
                                                self.resource.commit_gate()
                                            },
                                        )
                                        .map_err(|_| Error::Unknown)?;
                                    Ok(())
                                })();
                                if durable.is_err() {
                                    // A new source's final guard can reject its actual
                                    // revocation/expiry after rows were written. Preserve
                                    // that cause; ordinary local Store failures stay Unknown.
                                    let source = self
                                        .resource
                                        .source_guard
                                        .lock()
                                        .map_err(|_| Error::Unknown)?
                                        .clone();
                                    let source_error =
                                        source.and_then(|source| source.check_authority().err());
                                    let error = source_error.unwrap_or(Error::Unknown);
                                    queue.cause.get_or_insert(match error {
                                        Error::Denied => Status::Revoked,
                                        Error::Expired => Status::Expired,
                                        _ => Status::Unknown,
                                    });
                                    self.resource.source_closed.store(true, Ordering::Release);
                                    queue.frame = None;
                                    queue.sent = None;
                                    self.resource.changed.notify_all();
                                    return Err(error);
                                }
                            }
                            queue.last_acked = *sequence;
                            queue.frame = None;
                            if queue.eof {
                                queue.cause = Some(Status::Closed);
                                self.resource.source_closed.store(true, Ordering::Release);
                                queue.sent = None;
                            }
                            self.resource.changed.notify_all();
                            status = Status::Acked;
                        }
                    }
                    Action::Send { sequence, bytes } => {
                        if !self.resource.source.duplex {
                            status = Status::Unsupported;
                        } else if queue.eof
                            || *sequence
                                != queue.accepted_sequence.checked_add(1).ok_or(Error::Limit)?
                        {
                            status = Status::Invalid;
                        } else if queue.sent.is_some()
                            || bytes.len() > self.resource.max_frame_bytes as usize
                        {
                            status = Status::Limit;
                        } else {
                            match self.context.reserve(1, bytes.len() as u64, false) {
                                Ok(()) => {
                                    self.resource.check_locked(&mut queue)?;
                                    queue.sent = Some((*sequence, bytes.clone()));
                                    queue.accepted_sequence = *sequence;
                                    status = Status::Accepted;
                                }
                                Err(_) => status = Status::Limit,
                            }
                        }
                    }
                    Action::Close | Action::Query => unreachable!("cleanup handled"),
                }
            }
            drop(queue);
            if self.resource.gate().is_err() {
                frame = None;
                status = self.snapshot().terminal_cause.unwrap_or(Status::Unknown);
            }
        }
        self.response(request, digest, status, frame)
    }
    fn response(
        &self,
        request: &Request,
        request_sha256: [u8; 32],
        status: Status,
        frame: Option<Frame>,
    ) -> Result<Response> {
        let snapshot = self.snapshot();
        Ok(Response {
            call_id: request.call_id,
            request_sha256,
            reference: request.reference,
            source_epoch: request.source_epoch,
            status,
            frame,
            last_acked: snapshot.last_acked,
            accepted_sequence: if status == Status::Accepted {
                snapshot.accepted_sequence
            } else {
                0
            },
            resource_reclaimed: snapshot.resource_reclaimed
                && matches!(
                    status,
                    Status::Closed | Status::Revoked | Status::Expired | Status::Unknown
                ),
        })
    }
}
