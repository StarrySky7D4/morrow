//! One-request adapters for draft devices and selected theme archives.
use super::{
    Result, Workbench, WorkbenchState, frame::ResponseTarget, plugins::plugin_catalog_reply,
    respond_target, text, wire,
};

/// A draft selection is scoped to this one control request. Its bytes never
/// enter the control frame, an operating-system path or a global file table.
#[cfg(target_arch = "wasm32")]
pub enum DraftDevice<'a> {
    Input(u64, &'a mut dyn std::io::Read),
    Output(&'a mut dyn std::io::Write),
}

#[cfg(target_arch = "wasm32")]
pub fn respond_draft_device(
    host: &mut Workbench,
    frame: &[u8],
    token: &str,
    device: DraftDevice<'_>,
) -> Result<Vec<u8>> {
    struct DraftTarget<'a, 'b> {
        state: &'a mut WorkbenchState,
        token: &'a str,
        device: Option<DraftDevice<'b>>,
    }
    impl ResponseTarget for DraftTarget<'_, '_> {
        fn writable(&self) -> bool {
            self.state.writable()
        }
        fn warning(&self) -> Option<&str> {
            self.state.maintenance_warning()
        }
        fn dispatch(
            &mut self,
            r: wire::request::Reader<'_>,
            out: wire::response::Builder<'_>,
        ) -> Result<()> {
            let device = self
                .device
                .take()
                .ok_or("draft selection already consumed")?;
            if !self.token.starts_with("draft-blob-")
                || self.token.len() != 47
                || !self
                    .token
                    .bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b == b'-')
                || text(r.get_selected_path())? != self.token
                || !matches!(
                    (r.get_action()?, &device),
                    (
                        wire::Action::CompleteEditorDraftImport,
                        DraftDevice::Input(..)
                    ) | (
                        wire::Action::ExportEditorDraftImport,
                        DraftDevice::Output(_)
                    )
                )
            {
                return Err("invalid draft device selection".into());
            }
            crate::editor_draft_staging_api::handle_selected(self.state, r, out, Some(device))
        }
    }
    respond_target(
        &mut DraftTarget {
            state: host.local_state_mut()?,
            token,
            device: Some(device),
        },
        frame,
    )
}

/// The selected device Blob is separate from the bounded control frame.
/// Reuse the normal reply/error envelope and the authoritative registry owner.
pub fn respond_theme_package(
    host: &mut Workbench,
    frame: &[u8],
    archive: Result<Vec<u8>>,
) -> Result<Vec<u8>> {
    struct ThemeTarget<'a> {
        state: &'a mut WorkbenchState,
        archive: Option<Result<Vec<u8>>>,
    }
    impl ResponseTarget for ThemeTarget<'_> {
        fn writable(&self) -> bool {
            self.state.writable()
        }
        fn warning(&self) -> Option<&str> {
            self.state.maintenance_warning()
        }
        fn dispatch(
            &mut self,
            r: wire::request::Reader<'_>,
            mut out: wire::response::Builder<'_>,
        ) -> Result<()> {
            let action = r.get_action()?;
            if !matches!(
                action,
                wire::Action::PluginInspect | wire::Action::PluginImport
            ) || !text(r.get_selected_path())?.is_empty()
                || !r.get_payload()?.is_empty()
            {
                return Err("invalid theme package request".into());
            }
            let archive = self
                .archive
                .take()
                .ok_or("theme request already consumed")??;
            if archive.is_empty() || archive.len() > morrow_core::plugin_package::MAX_PACKAGE_BYTES
            {
                return Err("theme package size limit".into());
            }
            let package = morrow_core::plugin_package::Package::decode(&archive)?;
            crate::plugin_catalog::validate_browser_theme(&package)?;
            match action {
                wire::Action::PluginInspect => {
                    plugin_catalog_reply(
                        self.state.inspect_plugin_bytes(&archive)?,
                        out.reborrow(),
                    );
                }
                wire::Action::PluginImport => {
                    self.state
                        .import_plugin_bytes(&archive, r.get_sha256()?, r.get_revision())?;
                }
                _ => unreachable!(),
            }
            Ok(())
        }
    }
    respond_target(
        &mut ThemeTarget {
            state: host.local_state_mut()?,
            archive: Some(archive),
        },
        frame,
    )
}
