//! Package selection, capability decisions, and the channel stop fence.
use super::{CHANNEL_ROUTE_ISSUE, io_capability};
use crate::{Result, Workbench, WorkbenchState};
use morrow_core::{
    lifecycle::GrantKind,
    plugin_package::{Package, io::IoCapability, registry::Selection},
};
use morrow_plugin_runtime::{Limits, package::PreparedPackage};
use std::collections::BTreeSet;

fn io_approval(values: &[String]) -> Result<BTreeSet<IoCapability>> {
    if values.len() > morrow_core::plugin_package::io::MAX_CAPABILITIES {
        return Err("IO capability decision budget".into());
    }
    let mut set = BTreeSet::new();
    for value in values {
        let kind = (1..=morrow_core::plugin_package::io::MAX_CAPABILITIES as i32)
            .filter_map(|n| IoCapability::from_number(n).ok())
            .find(|&kind| io_capability(kind) == value)
            .ok_or("unknown IO capability")?;
        if !set.insert(kind) {
            return Err("duplicate IO capability".into());
        }
    }
    Ok(set)
}
fn approval(values: &[String]) -> Result<BTreeSet<GrantKind>> {
    let mut set = BTreeSet::new();
    for value in values {
        let kind = match value.as_str() {
            "rename" => GrantKind::Rename,
            "summary" => GrantKind::ReadSummary,
            "operation" => GrantKind::QueryOperation,
            "attachment" => GrantKind::ReadAttachment,
            "create-content" => GrantKind::CreateContent,
            "edit-content" => GrantKind::EditContent,
            "read-content" => GrantKind::ReadContent,
            _ => return Err(format!("未知插件权限：{value}").into()),
        };
        if !set.insert(kind) {
            return Err("权限重复。".into());
        }
    }
    Ok(set)
}

impl WorkbenchState {
    // Disabling and removing revoke authority even when the installed file is
    // unavailable. Still reject stale selections and uncertain registry writes.
    fn external_selection(&self, id: &str, digest: &[u8], revision: u64) -> Result<&Selection> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置工作台插件请使用原设置入口。".into());
        }
        let manager = self.manager.as_ref().ok_or("插件目录不可用。")?;
        let selected = manager.selection(id).ok_or("插件未选择或已移除。")?;
        if digest != selected.digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        Ok(manager.checked_selection(id, selected.digest, revision)?)
    }

    pub(crate) fn external_package(
        &self,
        id: &str,
        digest: &[u8],
        revision: u64,
    ) -> Result<Package> {
        let selected = self.external_selection(id, digest, revision)?;
        Ok(self
            .manager
            .as_ref()
            .ok_or("插件目录不可用。")?
            .installed_package(selected.digest)?)
    }

    fn checked_approval(
        &self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
        enable: bool,
    ) -> Result<([u8; 32], BTreeSet<GrantKind>)> {
        let selected = self.external_selection(id, digest, revision)?;
        let allowed = approval(approved)?;
        if !enable && selected.approved != allowed {
            return Err("停用不能同时修改权限；请保留当前批准。".into());
        }
        Ok((selected.digest, allowed))
    }

    /// Category approval only: no endpoint, path, credential, object grant or enable decision.
    pub fn configure_external_blob_upload(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置插件需要专用设置入口。".into());
        }
        let manager = self.manager.as_mut().ok_or("插件目录不可用。")?;
        let selection = manager.selection(id).ok_or("插件未选择。")?;
        if digest != selection.digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        let exact = selection.digest;
        let result = manager.approve_blob_upload(id, exact, approved, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    /// Independent category ceiling; grants no directory or observation window.
    #[cfg(windows)]
    pub fn configure_external_fs_watch(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("内置插件需要专用设置入口。".into());
        }
        let manager = self.manager.as_mut().ok_or("插件目录不可用。")?;
        let selection = manager.selection(id).ok_or("插件未选择。")?;
        if digest != selection.digest {
            return Err("插件摘要已变化，请重新确认。".into());
        }
        let exact = selection.digest;
        let result = manager.approve_fs_watch(id, exact, approved, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    /// Category approval only: no endpoint, path, credential, object grant or enable decision.
    pub fn configure_external_io(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
    ) -> Result<()> {
        self.catalog_revision(Some(revision))?;
        if self.builtin_id(id) {
            return Err("built-in plugin requires its dedicated settings".into());
        }
        let allowed = io_approval(approved)?;
        let selection = self
            .manager
            .as_ref()
            .unwrap()
            .selection(id)
            .ok_or("plugin is not selected")?;
        if digest != selection.digest {
            return Err("plugin digest changed".into());
        }
        let exact_digest = selection.digest;
        // Manager preflights the verified declaration before revoking. Empty approval
        // can clear a missing package; expansions still require its original bytes.
        let result = self
            .manager
            .as_mut()
            .unwrap()
            .approve_io(id, exact_digest, allowed, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    pub fn configure_external(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
        enable: bool,
    ) -> Result<()> {
        let (exact_digest, allowed) =
            self.checked_approval(id, digest, revision, approved, enable)?;
        if enable {
            let p = self.external_package(id, digest, revision)?;
            if p.channel_declaration().is_some() && !self.channel_route_ready(&p) {
                return Err(CHANNEL_ROUTE_ISSUE.into());
            }
            #[cfg(target_arch = "wasm32")]
            super::validate_browser_theme(&p)?;
            if !allowed.is_subset(p.capabilities()) {
                return Err("批准权限必须属于当前包声明。".into());
            }
            if p.manifest().dependencies.iter().any(|d| !d.optional) {
                return Err("此插件需要依赖批准，当前界面尚不支持配置依赖。".into());
            }
            PreparedPackage::new(p, Limits::default())
                .map_err(|e| format!("插件准备失败：{e:?}"))?;
        }
        let manager = self.manager.as_mut().unwrap();
        let result = if enable {
            manager
                .approve(id, exact_digest, allowed, revision)
                .and_then(|_| manager.set_enabled(id, exact_digest, true, manager.revision()))
        } else {
            manager.set_enabled(id, exact_digest, false, revision)
        };
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
    pub fn remove_external(&mut self, id: &str, digest: &[u8], revision: u64) -> Result<()> {
        self.external_selection(id, digest, revision)?;
        let result = self.manager.as_mut().unwrap().remove(id, revision);
        let cleanup = self.maintain_external();
        result?;
        cleanup
    }
}

impl Workbench {
    pub fn configure_external_io(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
    ) -> Result<()> {
        self.local_state_mut()?
            .configure_external_io(id, digest, revision, approved)
    }
    #[cfg(not(target_arch = "wasm32"))]
    pub fn configure_external_blob_upload(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.local_state_mut()?
            .configure_external_blob_upload(id, digest, revision, approved)
    }
    #[cfg(windows)]
    pub fn configure_external_fs_watch(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: bool,
    ) -> Result<()> {
        self.local_state_mut()?
            .configure_external_fs_watch(id, digest, revision, approved)
    }
    pub fn configure_external(
        &mut self,
        id: &str,
        digest: &[u8],
        revision: u64,
        approved: &[String],
        enable: bool,
    ) -> Result<()> {
        #[cfg(not(target_arch = "wasm32"))]
        if !enable {
            match self.state.local() {
                Ok(owner) => {
                    owner.checked_approval(id, digest, revision, approved, false)?;
                }
                // While a worker holds the owner only a matching source-only
                // channel may be stopped. Its approval set must be empty.
                Err(error) if !approved.is_empty() => return Err(error),
                Err(_) => {}
            }
            self.channel_tasks
                .fence_catalog_stop(id, digest, revision)?;
        }
        self.local_state_mut()?
            .configure_external(id, digest, revision, approved, enable)?;
        #[cfg(not(target_arch = "wasm32"))]
        self.channel_tasks.clear_catalog_fence(id, digest, revision);
        Ok(())
    }
    pub fn remove_external(&mut self, id: &str, digest: &[u8], revision: u64) -> Result<()> {
        #[cfg(not(target_arch = "wasm32"))]
        {
            if let Ok(owner) = self.state.local() {
                owner.external_selection(id, digest, revision)?;
            }
            self.channel_tasks
                .fence_catalog_stop(id, digest, revision)?;
        }
        self.local_state_mut()?
            .remove_external(id, digest, revision)?;
        #[cfg(not(target_arch = "wasm32"))]
        self.channel_tasks.clear_catalog_fence(id, digest, revision);
        Ok(())
    }
}
