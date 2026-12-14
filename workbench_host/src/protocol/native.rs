//! Route original-owner operations before handing business requests to local state.
use super::{
    Result, Workbench, blob_history_delivery, blob_plan, blob_upload,
    business::handle_business,
    channel_task, file_task,
    frame::ResponseTarget,
    io::{http_start_request, io_result_reply},
    io_state_reply, is_service_run_action,
    routing::{
        is_command_frame, is_history_delivery_action, is_scheduler_action, requires_writable_state,
    },
    service_run, wire,
};
#[cfg(windows)]
use super::{directory_task, fs_watch, guest_mutation, mutation_task, oauth};

impl ResponseTarget for Workbench {
    fn response_budget(&self, action: wire::Action) -> usize {
        if action == wire::Action::CommandRead {
            256 * 1024
        } else {
            128 * 1024
        }
    }
    fn writable(&self) -> bool {
        Workbench::writable(self)
    }
    fn warning(&self) -> Option<&str> {
        self.maintenance_warning()
    }
    fn dispatch(
        &mut self,
        r: wire::request::Reader<'_>,
        mut out: wire::response::Builder<'_>,
    ) -> Result<()> {
        let action = r.get_action()?;
        #[cfg(windows)]
        if action == wire::Action::OauthControl {
            return oauth::handle(self, r, out);
        }
        if channel_task::is_action(action) {
            return channel_task::handle(self, r, out);
        }
        if is_command_frame(action) {
            return Err("frame staging requires the original owner command lane".into());
        }
        if is_history_delivery_action(action) {
            return blob_history_delivery::handle(self, r, out);
        }
        // History reads must not poll, join or persist the current live task.
        if blob_upload::is_history_action(action) || blob_upload::is_metadata_action(action) {
            return blob_upload::handle(self, r, out);
        }
        // Parse and validate first. Only an actually completed worker can return
        // the original state; malformed frames do not trigger recovery work.
        let _ = self.state.try_reclaim();
        if !is_scheduler_action(action) {
            #[cfg(windows)]
            let page_status = self.record_page_status(r);
            // Keep this gate outside service error redaction so Busy/RecoveryRequired survive.
            let state = if requires_writable_state(action) {
                self.local_state_mut()?
            } else {
                self.state.local_mut()?
            };
            return handle_business(
                state,
                r,
                out,
                #[cfg(windows)]
                page_status,
            );
        }
        if is_service_run_action(action) {
            return service_run::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::BlobPlanStart
                | wire::Action::BlobPlanStatus
                | wire::Action::BlobPlanRead
                | wire::Action::BlobPlanCancel
                | wire::Action::BlobPlanAcknowledge
                | wire::Action::BlobPlanApprove
                | wire::Action::BlobPlanDiscover
        ) {
            return blob_plan::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::FsWatchStart | wire::Action::FsWatchStatus | wire::Action::FsWatchRead
        ) {
            #[cfg(windows)]
            return fs_watch::handle(self, r, out);
            #[cfg(not(windows))]
            return Err("directory observation is unavailable on this platform".into());
        }
        if blob_upload::is_action(action) {
            return blob_upload::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::DirectoryPick
                | wire::Action::DirectoryStart
                | wire::Action::DirectoryRead
                | wire::Action::DirectoryRunGuest
                | wire::Action::DirectoryReadGuest
                | wire::Action::DirectoryFinish
        ) {
            #[cfg(windows)]
            {
                return directory_task::handle(self, r, out);
            }
            #[cfg(not(windows))]
            {
                return Err("selected directories are unavailable on this platform".into());
            }
        }
        if matches!(
            action,
            wire::Action::FileStart
                | wire::Action::FileChunk
                | wire::Action::FileFinish
                | wire::Action::FileRead
        ) {
            return file_task::handle(self, r, out);
        }
        if matches!(
            action,
            wire::Action::MutationDiscover
                | wire::Action::MutationReconcile
                | wire::Action::MutationStart
                | wire::Action::MutationSubmit
                | wire::Action::MutationStatus
                | wire::Action::MutationRead
                | wire::Action::MutationCancelCommand
        ) {
            #[cfg(windows)]
            {
                return mutation_task::handle(self, r, out);
            }
            #[cfg(not(windows))]
            {
                return Err("file mutation adapter is unavailable on this platform".into());
            }
        }
        if matches!(
            action,
            wire::Action::GuestMutationStart
                | wire::Action::GuestMutationSubmit
                | wire::Action::GuestMutationStatus
                | wire::Action::GuestMutationRead
                | wire::Action::GuestMutationCancelCommand
        ) {
            #[cfg(windows)]
            {
                return guest_mutation::handle(self, r, out);
            }
            #[cfg(not(windows))]
            {
                return Err("guest mutation adapter is unavailable on this platform".into());
            }
        }
        let host = self;
        if action == wire::Action::HttpStart {
            host.local_state_mut()?;
        }
        match action {
            wire::Action::HttpStart => {
                host.start_http(http_start_request(r)?)?;
                io_state_reply(
                    &host.io_status(),
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            wire::Action::IoStatus => {
                io_state_reply(
                    &host.io_status(),
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            wire::Action::IoPoll
            | wire::Action::IoCancel
            | wire::Action::IoRepair
            | wire::Action::IoAcknowledge => {
                let key = crate::io_tasks::TaskKey::from_bytes(r.get_io_key()?)?;
                let status = match action {
                    wire::Action::IoCancel => host.cancel_io(key)?,
                    wire::Action::IoRepair => host.repair_io(key)?,
                    wire::Action::IoAcknowledge => {
                        host.acknowledge_io(key)?;
                        host.clear_sse_preview(key);
                        host.io_status()
                    }
                    _ => host.poll_io(key)?,
                };
                if action == wire::Action::IoPoll
                    && r.get_operation()?.to_str()? == "morrow.sse.preview.v1"
                {
                    out.set_payload(&host.sse_preview(key, r.get_offset().try_into()?));
                }
                io_state_reply(
                    &status,
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            wire::Action::IoRead => {
                let key = crate::io_tasks::TaskKey::from_bytes(r.get_io_key()?)?;
                // Worker-owned reports are bounded; expose only the single HTTP
                // outcome, never duplicate guest completion or unbounded diagnostics.
                let report = host.read_io(key, 4 * 1024 * 1024)?;
                if let Some(report) = report {
                    io_result_reply(&report, out.reborrow().init_io_result())?;
                }
                io_state_reply(
                    &host.io_status(),
                    host.http_submission(),
                    out.reborrow().init_io_state(),
                );
            }
            _ => return Err("not a scheduler action".into()),
        }
        Ok(())
    }
}
