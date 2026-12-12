//! A reviewed, finite Events source on the workbench's original Rust owner.
use std::{
    collections::{BTreeMap, BTreeSet},
    time::Instant,
};

use morrow_core::{
    Error,
    changes_metadata::{self, ChangesCursor, CheckpointMode, reviewed_subscription},
    channel::{
        Action, Budget, Directory, Endpoint, Frame, Kind, Request as ChannelRequest, Response,
        Status,
    },
    dispatch::{Connection, HostRuntime},
    lifecycle::InstancePhase,
    plugin_package::{Package, proto::TransformHandler},
    store::{ChangesBudget, ChangesStoreBinding, ChannelCheckpoint, ChannelCommit},
    task::{Invocation, Transform, TransformOutput},
};
use serde::Deserialize;

use crate::{Result, err, pure_transform::Runtime};

mod waiting;
pub(crate) use waiting::{WAIT_CANCEL, WAIT_CLAIM, WAIT_START, WAIT_STATUS, wait_limit_ms};

pub(crate) const RUN: &str = "plugin_changes_run_page";
pub(crate) const HANDLER: &str = "changes.metadata";
const DIRECTORY_INPUT: &str = "morrow.channel.directory.v1";
const MAX_PAGE_SIZE: u16 = 64;
const MAX_SUBMISSIONS: usize = 64;
const MAX_CALLS_PER_PAGE: u64 = 512;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub(crate) struct Request {
    pub(crate) submission: String,
    pub(crate) page_size: u16,
}

pub(crate) fn handler(package: &Package) -> Option<&TransformHandler> {
    let manifest = package.manifest();
    if !package.is_changes_metadata()
        || !manifest
            .channel_declaration
            .as_ref()?
            .handlers
            .iter()
            .any(|id| id == HANDLER)
    {
        return None;
    }
    manifest
        .transform_handlers
        .iter()
        .find(|item| item.handler == HANDLER && item.input_type == DIRECTORY_INPUT)
}

pub(crate) fn limit(package: &Package) -> Option<u16> {
    handler(package)?;
    let budget = package
        .manifest()
        .channel_declaration
        .as_ref()?
        .budget
        .as_ref()?;
    Some(budget.max_messages.min(u64::from(MAX_PAGE_SIZE)) as u16)
}

fn budget(package: &Package) -> Result<Budget> {
    let manifest = package.manifest();
    let declared = manifest
        .channel_declaration
        .as_ref()
        .and_then(|value| value.budget.as_ref())
        .ok_or("PluginChangesChannelRequired")?;
    let execution = manifest
        .budget
        .as_ref()
        .ok_or("PluginChangesChannelRequired")?;
    let mut budget = Budget::from_proto(declared).map_err(err)?;
    budget.max_channels = 1;
    budget.max_frame_bytes = budget
        .max_frame_bytes
        .min(changes_metadata::MAX_PAYLOAD_BYTES as u32);
    budget.max_messages = budget.max_messages.min(u64::from(MAX_PAGE_SIZE));
    budget.max_bytes = budget
        .max_bytes
        .min(u64::from(budget.max_frame_bytes) * budget.max_messages);
    budget.max_requests = budget
        .max_requests
        .min(u64::from(execution.host_calls))
        .min(MAX_CALLS_PER_PAGE);
    budget.max_duration_ms = budget.max_duration_ms.min(60_000);
    budget.validate().map_err(err)?;
    Ok(budget)
}

fn token() -> Result<[u8; 32]> {
    let mut token = [0; 32];
    getrandom::fill(&mut token).map_err(|_| "PluginChangesIdentityUnavailable")?;
    if token == [0; 32] {
        return Err("PluginChangesIdentityUnavailable".into());
    }
    Ok(token)
}

#[derive(Default)]
pub(crate) struct Session {
    seen: BTreeSet<String>,
    wait: Option<waiting::Wait>,
}

pub(crate) struct Outcome {
    pub(crate) offered: u64,
    pub(crate) acknowledged: u64,
    pub(crate) latest: Option<ChangesCursor>,
    pub(crate) guest: Option<TransformOutput>,
    pub(crate) complete: bool,
}

impl Session {
    fn validate_submission(&self, submission: &str) -> Result<()> {
        if submission.len() != 32
            || submission
                .bytes()
                .any(|byte| !byte.is_ascii_hexdigit() || byte.is_ascii_uppercase())
            || submission == "00000000000000000000000000000000"
        {
            return Err("PluginChangesSubmissionInvalid".into());
        }
        if self.seen.contains(submission) {
            return Err("PluginChangesSubmissionUsed".into());
        }
        if self.seen.len() >= MAX_SUBMISSIONS {
            return Err("PluginChangesSessionLimit".into());
        }
        if self.wait.as_ref().is_some_and(waiting::Wait::active) {
            return Err("PluginChangesWaitBusy".into());
        }
        Ok(())
    }

    pub(crate) fn run(
        &mut self,
        host: &mut HostRuntime,
        package: Package,
        request: Request,
        cards: &[String],
        bookmark: Option<ChangesCursor>,
        effect: &mut &'static str,
    ) -> Result<Outcome> {
        page_budget(&package, request.page_size)?;
        self.validate_submission(&request.submission)?;
        run_reviewed(
            host,
            package,
            request,
            cards,
            bookmark,
            None,
            effect,
            |key| {
                self.seen.insert(key.to_owned());
            },
        )
    }
}

fn page_budget(package: &Package, page_size: u16) -> Result<Budget> {
    handler(package).ok_or("PluginChangesChannelRequired")?;
    let budget = budget(package)?;
    if page_size == 0 || u64::from(page_size) > budget.max_messages {
        return Err("PluginChangesPageLimit".into());
    }
    Ok(budget)
}

#[allow(clippy::too_many_arguments)]
fn run_reviewed(
    host: &mut HostRuntime,
    package: Package,
    request: Request,
    cards: &[String],
    bookmark: Option<ChangesCursor>,
    wait_deadline: Option<Instant>,
    effect: &mut &'static str,
    on_admitted: impl FnOnce(&str),
) -> Result<Outcome> {
    let handler = handler(&package)
        .ok_or("PluginChangesChannelRequired")?
        .clone();
    let budget = page_budget(&package, request.page_size)?;
    if wait_deadline.is_some_and(|deadline| Instant::now() >= deadline) {
        return Err("PluginChangesWaitExpired".into());
    }
    let runtime = Runtime::new_changes(package)?;
    let connection = host
        .connect_package_approved(runtime.package(), &BTreeSet::new())
        .map_err(err)?;
    on_admitted(&request.submission);
    let result = run_bound(
        host,
        &connection,
        &runtime,
        &handler,
        request,
        budget,
        cards,
        bookmark,
        wait_deadline,
        effect,
    );
    let disconnected = host.disconnect(&connection).map_err(err);
    let result = result?;
    disconnected?;
    Ok(result)
}

#[allow(clippy::too_many_arguments)]
fn run_bound(
    host: &mut HostRuntime,
    connection: &Connection,
    runtime: &Runtime,
    handler: &TransformHandler,
    request: Request,
    mut budget: Budget,
    cards: &[String],
    bookmark: Option<ChangesCursor>,
    wait_deadline: Option<Instant>,
    effect: &mut &'static str,
) -> Result<Outcome> {
    let package = runtime.package().digest();
    if let Some(deadline) = wait_deadline {
        let remaining = deadline
            .saturating_duration_since(Instant::now())
            .as_millis() as u64;
        budget.max_duration_ms = budget.max_duration_ms.min(remaining);
        if budget.max_duration_ms == 0 {
            return Err("PluginChangesWaitExpired".into());
        }
    }
    let endpoint = Endpoint {
        reference: token()?,
        source_epoch: token()?,
        kind: Kind::Events,
        budget,
    };
    let store = host.store_local();
    let binding = store.changes_store_binding().map_err(err)?;
    let (parent, start) = store
        .reviewed_changes_page_start(package, cards, bookmark)
        .map_err(|error| match error {
            Error::Invalid("changes bookmark changed") => "PluginChangesBookmarkChanged".into(),
            other => err(other),
        })?;
    // Waiting pins an empty head as well as a confirmed ACK.
    if wait_deadline.is_some() && parent != bookmark {
        return Err("PluginChangesBookmarkChanged".into());
    }
    let authorize = || {
        if let Some(deadline) = wait_deadline {
            check_time(deadline)?;
        }
        binding.check_live()
    };
    let read_budget = ChangesBudget {
        max_duration_ms: budget.max_duration_ms,
        ..ChangesBudget::default()
    };
    let window = store
        .open_changes_page(
            package,
            cards,
            start,
            read_budget,
            Some(request.page_size),
            authorize,
        )
        .map_err(err)?;
    let batch = store
        .materialize_changes_window(window, authorize)
        .map_err(err)?;
    store
        .validate_changes_batch(&batch, package, cards)
        .map_err(err)?;
    let scope = batch.scope_digest();
    let deadline =
        wait_deadline.map_or(batch.deadline(), |deadline| deadline.min(batch.deadline()));
    let mut frames = Vec::with_capacity(batch.changes().len());
    let mut bytes = 0u64;
    for metadata in batch.into_metadata(endpoint.source_epoch).map_err(err)? {
        let payload = metadata.encode().map_err(err)?;
        bytes += payload.len() as u64;
        if payload.len() > budget.max_frame_bytes as usize || bytes > budget.max_bytes {
            return Err("PluginChangesPageLimit".into());
        }
        frames.push(Frame {
            sequence: frames.len() as u64 + 1,
            source_epoch: endpoint.source_epoch,
            bytes: payload,
            cursor: metadata.cursor().map_err(err)?.to_vec(),
        });
    }
    let input = Directory {
        scope_sha256: scope,
        channels: vec![endpoint.clone()],
    }
    .encode()
    .map_err(err)?;
    if input.len() > handler.max_input_bytes as usize {
        return Err("PluginChangesPageLimit".into());
    }
    let invocation = Invocation::new_transform(
        &request.submission,
        Transform {
            handler: handler.handler.clone(),
            input_type: handler.input_type.clone(),
            output_type: handler.output_type.clone(),
            input,
        },
    )
    .map_err(err)?;
    let mut page = Page {
        host,
        connection,
        binding,
        endpoint,
        deadline,
        subscription: reviewed_subscription(scope),
        parent,
        frames,
        checkpoint: None,
        calls: BTreeMap::new(),
        attempts: 0,
        delivered: false,
        closed: false,
        effect,
    };
    let guest = runtime
        .run_changes(&invocation, &mut |bytes| page.exchange(bytes))
        .ok()
        .filter(|output| output.bytes.len() <= handler.max_output_bytes as usize);
    let offered = page.frames.len() as u64;
    let cursor = page.verified_cursor()?;
    let acknowledged = cursor.map_or(0, |last| last.sequence);
    let complete = guest.is_some() && acknowledged == offered && Instant::now() < deadline;
    Ok(Outcome {
        offered,
        acknowledged,
        latest: cursor.or(parent),
        guest,
        complete,
    })
}

struct Page<'owner> {
    host: &'owner mut HostRuntime,
    connection: &'owner Connection,
    binding: ChangesStoreBinding,
    endpoint: Endpoint,
    deadline: Instant,
    subscription: [u8; 32],
    parent: Option<ChangesCursor>,
    frames: Vec<Frame>,
    checkpoint: Option<ChannelCheckpoint>,
    calls: BTreeMap<[u8; 32], ([u8; 32], Vec<u8>)>,
    attempts: u64,
    delivered: bool,
    closed: bool,
    effect: &'owner mut &'static str,
}

fn check_time(deadline: Instant) -> morrow_core::Result<()> {
    if Instant::now() >= deadline {
        return Err(Error::Invalid("expired changes page"));
    }
    Ok(())
}

impl Page<'_> {
    fn sequence(&self) -> u64 {
        self.checkpoint
            .as_ref()
            .map_or(0, |checkpoint| checkpoint.sequence)
    }

    fn exchange(&mut self, wire: &[u8]) -> Result<Vec<u8>> {
        check_time(self.deadline).map_err(err)?;
        if self.attempts >= self.endpoint.budget.max_requests {
            return Err("PluginChangesPageLimit".into());
        }
        self.attempts += 1;
        self.host
            .store_local()
            .validate_changes_store_binding(&self.binding)
            .map_err(err)?;
        if self.host.connection_phase(self.connection) != Ok(InstancePhase::Ready) {
            return Err("PluginChangesConnectionClosed".into());
        }
        let request = ChannelRequest::decode(wire).map_err(err)?;
        if request.reference != self.endpoint.reference
            || request.source_epoch != self.endpoint.source_epoch
        {
            return Err("PluginChangesChannelChanged".into());
        }
        let digest = request.digest().map_err(err)?;
        if let Some((original, reply)) = self.calls.get(&request.call_id) {
            if original != &digest {
                return Err("PluginChangesCallChanged".into());
            }
            if !self.closed {
                return Ok(reply.clone());
            }
        }
        let sequence = self.sequence();
        let mut response = Response {
            call_id: request.call_id,
            request_sha256: digest,
            reference: request.reference,
            source_epoch: request.source_epoch,
            status: Status::Ready,
            frame: None,
            last_acked: sequence,
            accepted_sequence: 0,
            resource_reclaimed: false,
        };
        if self.closed {
            response.status = Status::Closed;
        } else {
            match &request.action {
                Action::Receive { last_acked, .. } if *last_acked != sequence => {
                    response.status = Status::Invalid
                }
                Action::Receive { credit_bytes, .. } => match self.frames.get(sequence as usize) {
                    Some(frame) if frame.bytes.len() > *credit_bytes as usize => {
                        response.status = Status::Limit
                    }
                    Some(frame) => {
                        response.status = Status::Frame;
                        response.frame = Some(frame.clone());
                        self.delivered = true;
                    }
                    None => {
                        self.closed = true;
                        response.status = Status::Closed;
                    }
                },
                Action::Ack {
                    sequence: acknowledged,
                    frame_sha256,
                    cursor,
                } => {
                    if let Some(frame) = self.frames.get(sequence as usize).cloned()
                        && self.delivered
                        && frame.sequence == *acknowledged
                        && frame.cursor == *cursor
                        && frame.digest().map_err(err)? == *frame_sha256
                    {
                        response.status = Status::Acked;
                        response.last_acked = *acknowledged;
                        self.commit(&request, &frame, &response)?;
                        self.delivered = false;
                    } else {
                        response.status = Status::Invalid;
                    }
                }
                Action::Close => {
                    self.closed = true;
                    response.status = Status::Closed;
                }
                Action::Query => {}
                Action::Send { .. } => response.status = Status::Unsupported,
            }
        }
        response.resource_reclaimed = self.closed;
        response.validate_for(&request).map_err(err)?;
        let bytes = response.encode().map_err(err)?;
        self.calls.insert(request.call_id, (digest, bytes.clone()));
        Ok(bytes)
    }

    fn commit(
        &mut self,
        request: &ChannelRequest,
        frame: &Frame,
        response: &Response,
    ) -> Result<()> {
        let frame_wire = frame.encode().map_err(err)?;
        let request_wire = request.encode().map_err(err)?;
        let response_wire = response.encode().map_err(err)?;
        let effect = *self.effect;
        *self.effect = "unknown";
        let outcome = self.host.store_local_mut().commit_channel_ack_with_mode(
            &self.subscription,
            self.checkpoint.as_ref(),
            &frame_wire,
            &request_wire,
            &response_wire,
            CheckpointMode::Reviewed {
                parent: self.parent,
            },
            || {
                check_time(self.deadline)?;
                self.binding.check_live()
            },
        );
        match outcome {
            Ok(ChannelCommit::Committed(next) | ChannelCommit::Duplicate(next)) => {
                self.checkpoint = Some(next);
                *self.effect = "committed";
                Ok(())
            }
            Err(Error::CommitUnknown) => Err("PluginChangesReceiptUnknown".into()),
            Err(error) => {
                *self.effect = effect;
                Err(err(error))
            }
        }
    }

    fn verified_cursor(&mut self) -> Result<Option<ChangesCursor>> {
        let store = self.host.store_local();
        let last = store
            .channel_checkpoint(&self.subscription, &self.endpoint.source_epoch)
            .map_err(|_| "PluginChangesReceiptUnknown")?;
        let Some(last) = last else {
            return Ok(None);
        };
        let frame = self
            .frames
            .get(last.sequence as usize - 1)
            .ok_or("PluginChangesReceiptUnknown")?;
        let receipt = store
            .channel_ack_receipt(&self.subscription, &last.source_epoch, last.sequence)
            .map_err(|_| "PluginChangesReceiptUnknown")?
            .ok_or("PluginChangesReceiptUnknown")?;
        if receipt.checkpoint != last || receipt.frame_wire != frame.encode().map_err(err)? {
            return Err("PluginChangesReceiptUnknown".into());
        }
        let cursor = ChangesCursor {
            epoch: last.source_epoch,
            sequence: last.sequence,
            metadata: last
                .cursor
                .as_slice()
                .try_into()
                .map_err(|_| "PluginChangesReceiptUnknown")?,
        };
        if store
            .reviewed_changes_cursor(&self.subscription)
            .map_err(err)?
            != Some(cursor)
        {
            return Err("PluginChangesReceiptUnknown".into());
        }
        *self.effect = "committed";
        Ok(Some(cursor))
    }
}
