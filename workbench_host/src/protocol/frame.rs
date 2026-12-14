//! Validate the wire contract before dispatch and serialize one bounded response.
use super::{Result, digest, routing::is_history_delivery_action, text, wire};
#[cfg(not(target_arch = "wasm32"))]
use super::{blob_history_delivery, routing::is_scheduler_action};

use capnp::{
    message::{Builder, ReaderOptions},
    serialize,
};
use zeroize::{Zeroize, Zeroizing};

pub(super) trait ResponseTarget {
    fn response_budget(&self, _action: wire::Action) -> usize {
        128 * 1024
    }
    fn dispatch(
        &mut self,
        request: wire::request::Reader<'_>,
        out: wire::response::Builder<'_>,
    ) -> Result<()>;
    fn writable(&self) -> bool;
    fn warning(&self) -> Option<&str>;
    #[cfg(windows)]
    fn record_page_status(
        &self,
        request: wire::request::Reader<'_>,
    ) -> Option<crate::content_api::PageStatus> {
        // StateSlot can supply a different warning than its local owner.
        // Capture the outer status after reclaim, before borrowing the owner.
        // Staged requests select their own kind only once the frame is complete.
        let possible = matches!(request.get_action(), Ok(wire::Action::CommandFrameFinish))
            || crate::content_api::wants_page_records(request);
        possible.then(|| crate::content_api::PageStatus {
            read_only: !self.writable(),
            warning: self.warning().map(str::to_owned),
        })
    }
}

pub(super) fn respond_target(host: &mut impl ResponseTarget, bytes: &[u8]) -> Result<Vec<u8>> {
    let mut output = Builder::new_default();
    let mut response_budget = 128 * 1024;
    let failure = {
        let mut out = output.init_root::<wire::response::Builder>();
        out.set_version(1);
        out.set_digest(&digest());
        match handle(host, bytes, out.reborrow()) {
            Ok(budget) => {
                response_budget = budget;
                None
            }
            Err(error) => Some(error),
        }
    };
    if let Some(e) = failure {
        // Never serialize a partial success together with an error. In
        // particular, a one-time token must not survive in abandoned segments.
        wipe_sensitive_reply(&mut output)?;
        output = Builder::new_default();
        let mut out = output.init_root::<wire::response::Builder>();
        out.set_version(1);
        out.set_digest(&digest());
        #[cfg(not(target_arch = "wasm32"))]
        if let Some(access) = e.downcast_ref::<crate::io_tasks::AccessError>() {
            out.set_ui_code(match access {
                crate::io_tasks::AccessError::Busy => 110,
                crate::io_tasks::AccessError::RecoveryRequired => 111,
                crate::io_tasks::AccessError::OwnerUnavailable => 112,
                crate::io_tasks::AccessError::StaleTask => 113,
                crate::io_tasks::AccessError::UnacknowledgedTask => 114,
            });
        }
        #[cfg(not(target_arch = "wasm32"))]
        if let Some(prerequisite) = e.downcast_ref::<crate::channel_binding::Prerequisite>() {
            out.set_ui_code(prerequisite.ui_code());
        }
        if let Some(query) = e.downcast_ref::<crate::query_capture::QueryFailure>() {
            out.set_ui_code(match (query.capacity, query.terminal) {
                (true, true) => 101,
                (true, false) => 102,
                (false, true) => 100,
                (false, false) => 0,
            });
        }
        if e.downcast_ref::<crate::preferences_evidence::PreferencesRejected>()
            .is_some()
        {
            out.set_ui_code(120); // Validated rejection before preference submission.
        }
        if let Some(no_commit) = e.downcast_ref::<crate::tasks_content::VersionedNoCommit>() {
            // The marker is scoped to the exact direct edit request. A nested
            // command frame or any mismatched outer identity stays unknown.
            if let Ok(message) = validated_request(bytes, 128 * 1024)
                && let Ok(request) = message.get_root::<wire::request::Reader>()
                && matches!(
                    request.get_action(),
                    Ok(wire::Action::EditTasks | wire::Action::EditCard)
                )
                && text(request.get_id()).is_ok_and(|id| id == no_commit.card_id)
                && text(request.get_operation())
                    .is_ok_and(|operation| operation == no_commit.operation)
            {
                out.set_ui_code(crate::tasks_content::VERSIONED_NO_COMMIT_UI_CODE);
            }
        }
        out.set_error(e.to_string().as_str());
    }
    {
        let mut out = output.get_root::<wire::response::Builder>()?;
        out.set_read_only(!host.writable());
        if let Some(warning) = host.warning() {
            out.set_maintenance_warning(warning);
        }
    }
    // The CLI immediately takes ownership in another Zeroizing buffer. Keep
    // this intermediate owner protected too, including oversized replies.
    let mut bytes = Zeroizing::new(serialize::write_message_to_words(&output));
    wipe_sensitive_reply(&mut output)?;
    if bytes.len() > response_budget {
        // A fresh message contains neither partial payload nor hidden segments.
        // The request may already have executed; this is a delivery error only.
        let mut bounded = Builder::new_default();
        let mut error = bounded.init_root::<wire::response::Builder>();
        error.set_version(1);
        error.set_digest(&digest());
        error.set_read_only(!host.writable());
        error.set_error("response exceeds 128 KiB frame budget; no result delivered; verify any operation before retrying");
        return Ok(serialize::write_message_to_words(&bounded));
    }
    Ok(std::mem::take(&mut *bytes))
}
fn wipe_sensitive_reply(output: &mut Builder<capnp::message::HeapAllocator>) -> Result<()> {
    let mut out = output.get_root::<wire::response::Builder>()?;
    out.reborrow().get_issued_token()?.zeroize();
    // A nested business response can itself carry a one-time credential.
    out.reborrow().get_payload()?.zeroize();
    if out.has_blob_history_delivery_preview() {
        out.reborrow()
            .get_blob_history_delivery_preview()?
            .get_packet()?
            .zeroize();
    }
    if out.has_blob_history_delivery_receipt() {
        out.reborrow()
            .get_blob_history_delivery_receipt()?
            .get_output()?
            .zeroize();
    }
    if out.has_file_result() {
        out.reborrow().get_file_result()?.get_bytes()?.zeroize();
    }
    Ok(())
}
pub(super) fn validated_request(
    bytes: &[u8],
    max_bytes: usize,
) -> Result<capnp::message::Reader<serialize::BufferSegments<&[u8]>>> {
    if bytes.is_empty() || bytes.len() > max_bytes {
        return Err("host frame budget".into());
    }
    // Borrow the caller-owned frame; do not copy plaintext credential input into
    // a second owned segment allocation. The native input owner wipes its frame.
    let mut remaining = bytes;
    let message = serialize::read_message_from_flat_slice(
        &mut remaining,
        ReaderOptions {
            traversal_limit_in_words: Some(32768),
            nesting_limit: 20,
        },
    )?;
    if !remaining.is_empty() {
        return Err("trailing host bytes".into());
    }
    let r = message.get_root::<wire::request::Reader>()?;
    if r.get_version() != 1 || r.get_digest()? != digest() {
        return Err("host contract mismatch".into());
    }
    let action = r.get_action()?;
    let has_delivery = r.has_blob_history_delivery_request()
        || r.has_blob_history_delivery_approval()
        || r.has_blob_history_delivery_key()
        || r.has_blob_history_delivery_request_id();
    if !is_history_delivery_action(action) && has_delivery {
        return Err("history delivery envelope on another action".into());
    }
    if is_history_delivery_action(action) {
        #[cfg(not(target_arch = "wasm32"))]
        blob_history_delivery::validate(r)?;
        #[cfg(target_arch = "wasm32")]
        return Err("history delivery requires the native original owner".into());
    }
    Ok(message)
}

#[cfg(not(target_arch = "wasm32"))]
pub(super) fn validate_command_frame(bytes: &[u8]) -> Result<()> {
    let message = validated_request(bytes, 64 * 1024)?;
    if is_scheduler_action(message.get_root::<wire::request::Reader>()?.get_action()?) {
        return Err("scheduler actions require the outer application".into());
    }
    Ok(())
}

fn handle(
    host: &mut impl ResponseTarget,
    bytes: &[u8],
    out: wire::response::Builder<'_>,
) -> Result<usize> {
    let message = validated_request(bytes, 128 * 1024)?;
    let r = message.get_root::<wire::request::Reader>()?;
    let budget = host.response_budget(r.get_action()?);
    host.dispatch(r, out)?;
    Ok(budget)
}
