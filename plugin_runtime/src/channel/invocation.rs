//! Bound the guest exchange, wait on channel readiness and account for task completion.

use super::{ChannelBroker, Error, ProducerState, Result};
use crate::{
    Fault, Report, TaskRun,
    continuation::Kind as CallKind,
    manager::{ManagedInstance, Manager},
    monotonic::Instant,
};
use morrow_core::{
    channel::{Action, Request, Response, Status},
    dispatch::HostRuntime,
};
use std::time::Duration;

impl ChannelBroker {
    pub fn exchange(
        &self,
        manager: &Manager,
        host: &mut HostRuntime,
        instance: &ManagedInstance,
        bytes: &[u8],
        now: u64,
    ) -> Result<Vec<u8>> {
        self.owner(manager, host, instance)?;
        let request = match Request::decode(bytes) {
            Ok(request) => request,
            Err(_) => {
                self.gate(manager, host, instance, now)?;
                self.context.reserve(0, 0, true)?;
                return Err(Error::Invalid);
            }
        };
        let response = self.dispatch(manager, host, instance, &request, now)?;
        response
            .validate_for(&request)
            .map_err(|_| Error::Invalid)?;
        response.encode().map_err(|_| Error::Invalid)
    }
    // Scheduling occurs while the original Wasm import is suspended, before the
    // single callback dispatch. It neither retries an action nor resets credit/budgets.
    fn wait_ready(
        &self,
        manager: &Manager,
        host: &HostRuntime,
        instance: &ManagedInstance,
        request: &Request,
        clock: &mut impl FnMut() -> u64,
    ) -> Result<()> {
        loop {
            self.gate(manager, host, instance, clock())?;
            if request.reference != self.resource.reference
                || request.source_epoch != self.resource.epoch
            {
                return Ok(()); // the one dispatch rejects the original mismatched request
            }
            let usage = self
                .context
                .ledger
                .lock()
                .map_err(|_| Error::Unknown)?
                .usage;
            if usage.requests >= self.budget.max_requests {
                return Ok(());
            }
            let queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
            if queue.cause.is_some() || queue.producer_state == ProducerState::NoProducer {
                return Ok(());
            }
            let ready = match &request.action {
                Action::Receive { last_acked, .. } => {
                    *last_acked != queue.last_acked || queue.frame.is_some() || queue.eof
                }
                Action::Send { sequence, bytes } => {
                    !self.resource.source.duplex
                        || queue.eof
                        || *sequence
                            != queue.accepted_sequence.checked_add(1).ok_or(Error::Limit)?
                        || bytes.len() > self.resource.max_frame_bytes as usize
                        || usage.messages >= self.budget.max_messages
                        || usage
                            .bytes
                            .checked_add(bytes.len() as u64)
                            .is_none_or(|bytes| bytes > self.budget.max_bytes)
                        || queue.sent.is_none()
                }
                _ => true,
            };
            if ready {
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
    // Synchronize only the admitted send with the trusted source's actual queue read.
    // This is continuation-driver scheduling outside dispatch/exchange. Accepted
    // still means admission, not peer business success; unknown waits are not replayed.
    fn wait_sent_read(
        &self,
        manager: &Manager,
        host: &HostRuntime,
        instance: &ManagedInstance,
        sequence: u64,
        clock: &mut impl FnMut() -> u64,
    ) -> Result<()> {
        loop {
            self.gate(manager, host, instance, clock())?;
            let queue = self.resource.queues.lock().map_err(|_| Error::Unknown)?;
            if queue.observed_sequence >= sequence {
                return Ok(());
            }
            if queue.cause.is_some() {
                return Err(Error::Unknown);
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
    /// Execute only through an authentic managed binding. Core calls retain their own host grants.
    pub fn run_task(
        &self,
        manager: &Manager,
        host: &mut HostRuntime,
        instance: &ManagedInstance,
        input: &[u8],
        mut clock: impl FnMut() -> u64,
    ) -> TaskRun {
        let fail = |fault| TaskRun {
            report: Report {
                outcome: Err(fault),
                host_calls: 0,
                fuel_remaining: instance.package().limits().fuel,
            },
            completion: None,
        };
        if self.gate(manager, host, instance, clock()).is_err() {
            return fail(Fault::PackageBinding);
        }
        if !instance.consume_channel_compatibility_budget() {
            return fail(Fault::TaskProtocol);
        }
        let cancel = instance.cancellation();
        let mut execution = match instance.package().start_channel(input, cancel) {
            Ok(execution) => execution,
            Err(fault) => return fail(fault),
        };
        while let Some(call) = execution.pending() {
            let token = call.token.clone();
            let readiness = if call.kind == CallKind::Channel {
                match Request::decode(&call.bytes) {
                    Ok(request) => self.wait_ready(manager, host, instance, &request, &mut clock),
                    Err(_) => Ok(()),
                }
            } else {
                Ok(())
            };
            let response =
                if readiness.is_err() || self.gate(manager, host, instance, clock()).is_err() {
                    Err(())
                } else {
                    match call.kind {
                        CallKind::Channel => self
                            .exchange(manager, host, instance, &call.bytes, clock())
                            .map_err(|_| ()),
                        CallKind::Core => host
                            .dispatch(instance.connection(), &call.bytes, &mut clock)
                            .map_err(|_| ()),
                        _ => Err(()),
                    }
                };
            let response = if self.gate(manager, host, instance, clock()).is_err() {
                Err(())
            } else {
                response
            };
            if call.kind == CallKind::Channel
                && let Ok(bytes) = &response
                && let Ok(reply) = Response::decode(bytes)
                && reply.status == Status::Accepted
                && let Err(error) = self.wait_sent_read(
                    manager,
                    host,
                    instance,
                    reply.accepted_sequence,
                    &mut clock,
                )
            {
                execution.abort(match error {
                    Error::Expired => Fault::Deadline,
                    Error::Denied => Fault::Cancelled,
                    _ => Fault::TaskProtocol,
                });
                break;
            }
            execution
                .resume(&token, response)
                .expect("original managed channel call");
        }
        let mut run = execution.finish();
        if let Err(error) = self.gate(manager, host, instance, clock()) {
            run.completion = None;
            run.report.outcome = Err(if error == Error::Expired {
                Fault::Deadline
            } else {
                Fault::InactiveConnection
            });
        }
        run
    }
    /// Validate the existing TaskInput/TaskResult envelope on the separate channel handler path.
    /// Channel handlers cannot enter the ordinary pure-transform capture/replay path.
    pub fn run_invocation(
        &self,
        manager: &Manager,
        host: &mut HostRuntime,
        instance: &ManagedInstance,
        input: &morrow_core::task::Invocation,
        clock: impl FnMut() -> u64,
    ) -> crate::package::TaskReport {
        // Revocation belongs only to this authentic broker/host/manager and
        // its original instance. A caller-supplied foreign instance must not be
        // stopped merely because its task receives a rejected report here.
        let original_owner = self.owner(manager, host, instance).is_ok();
        let registration = input
            .transform()
            .and_then(|transform| instance.package().package().channel_handler(transform).ok());
        let Some(registration) = registration else {
            return self.finish_invocation(
                instance,
                original_owner,
                crate::package::TaskReport {
                    execution: Report {
                        outcome: Err(Fault::TaskProtocol),
                        host_calls: 0,
                        fuel_remaining: instance.package().limits().fuel,
                    },
                    response: None,
                    output: None,
                    failure: None,
                },
            );
        };
        let mut run = self.run_task(manager, host, instance, input.bytes(), clock);
        let mut output = None;
        let mut failure = None;
        if run.report.outcome.is_ok() {
            match run
                .completion
                .as_deref()
                .and_then(|bytes| input.verify_transform_result(bytes).ok())
            {
                Some(morrow_core::task::TransformResult::Output(value))
                    if value.bytes.len() <= registration.max_output_bytes as usize =>
                {
                    output = Some(value)
                }
                Some(morrow_core::task::TransformResult::Failure(value)) => failure = Some(value),
                _ => run.report.outcome = Err(Fault::TaskProtocol),
            }
        }
        self.finish_invocation(
            instance,
            original_owner,
            crate::package::TaskReport {
                execution: run.report,
                response: None,
                output,
                failure,
            },
        )
    }
    fn finish_invocation(
        &self,
        instance: &ManagedInstance,
        original_owner: bool,
        report: crate::package::TaskReport,
    ) -> crate::package::TaskReport {
        if original_owner
            && (report.execution.outcome.is_err()
                || report.failure.is_some()
                || report.output.is_none())
        {
            // First finalize the owned report, then revoke the exact original
            // shared Control. Its fault/completion is not rewritten as cancel,
            // Close, rollback or successful resource reclamation.
            instance.request_stop();
            self.resource.changed.notify_all();
        }
        report
    }
}
