//! Trusted native registry-to-runtime entry. Changes revoke before durable publication.
//! A successful operation past its final authorization boundary is never promised rollback.
mod agent_session_exec;
mod agent_session_process;
use crate::{
    Cancellation, Fault, Limits, Report,
    dependency::{Dependency, Endpoint, Spec},
    io_binding::{IoBinding, IoContext, MutationBudget, ServiceRunBudget},
    package::{PreparedPackage, TaskReport},
};
pub use agent_session_exec::ManagedAgentSessionExecInstance;
pub use agent_session_process::ManagedAgentSessionProcessInstance;
use morrow_core::{
    Error,
    dispatch::{Connection, ConnectionBinding, HostRuntime},
    lifecycle::{GrantKind, Revocation},
    plugin_package::{
        Package,
        io::IoCapability,
        registry::{LockedDependency, Registry, Selection},
    },
};
use std::{
    collections::{BTreeMap, BTreeSet},
    sync::{
        Arc, Weak,
        atomic::{AtomicBool, Ordering},
    },
};

const MAX_INSTANCES: usize = 128;
#[derive(Debug)]
pub enum ManagerError {
    Core(Error),
    Prepare(Fault),
    Dependency(crate::dependency::Error),
    Io(crate::io_binding::Error),
}
impl std::fmt::Display for ManagerError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Core(e) => write!(f, "{e}"),
            Self::Prepare(e) => write!(f, "{e:?}"),
            Self::Dependency(e) => write!(f, "{e}"),
            Self::Io(e) => write!(f, "{e}"),
        }
    }
}
impl std::error::Error for ManagerError {}
impl From<Error> for ManagerError {
    fn from(value: Error) -> Self {
        Self::Core(value)
    }
}
impl From<Fault> for ManagerError {
    fn from(value: Fault) -> Self {
        Self::Prepare(value)
    }
}
pub type Result<T> = std::result::Result<T, ManagerError>;
/// An explicit host request to include one already approved optional slot.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OptionalDependency {
    pub caller: String,
    pub slot: String,
}
#[derive(Clone, Debug)]
pub struct PlannedPackage {
    pub id: String,
    pub digest: [u8; 32],
}
/// Read-only exact-selection snapshot, not permission to connect or restore object grants.
/// All execution paths must revalidate the current manager before consuming the plan.
#[derive(Clone)]
pub struct ActivationPlan {
    root: String,
    revision: u64,
    packages: Vec<PlannedPackage>,
    required: BTreeSet<String>,
    required_edges: Vec<(String, String)>,
    optionals: Vec<OptionalDependency>,
}
impl ActivationPlan {
    pub fn root(&self) -> &str {
        &self.root
    }
    pub fn revision(&self) -> u64 {
        self.revision
    }
    /// Providers precede dependents along required edges only, with deterministic ID tie-breaking.
    pub fn packages(&self) -> &[PlannedPackage] {
        &self.packages
    }
    /// Root and packages reachable from it using required edges exclusively.
    pub fn required(&self) -> &BTreeSet<String> {
        &self.required
    }
    /// (caller, provider) required edges among all selected plan nodes, including optional subtrees.
    pub fn required_edges(&self) -> &[(String, String)] {
        &self.required_edges
    }
    pub fn optionals(&self) -> &[OptionalDependency] {
        &self.optionals
    }
}
pub(crate) struct Control {
    binding: ConnectionBinding,
    pub(crate) io: Option<Arc<IoContext>>,
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    pub(crate) channel: Option<Arc<crate::channel::ChannelContext>>,
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    channel_compatibility_budget: Option<std::sync::atomic::AtomicBool>,
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    pub(crate) blob_upload: Option<Arc<crate::blob_upload_binding::UploadContext>>,
    revocation: Revocation,
    cancel: Cancellation,
}
impl Control {
    // Changes sources already carry the immutable earliest monotonic deadline.
    // Their final Store guard must never reacquire the cancellation clock mutex.
    pub(crate) fn changes_active(&self) -> bool {
        !self.revocation.is_revoked() && !self.cancel.signal.load(Ordering::Acquire)
    }
    pub(crate) fn active(&self) -> bool {
        !self.revocation.is_revoked() && self.cancel.fault().is_none()
    }
    fn signal_stop(&self) {
        self.revocation.revoke();
        self.cancel.cancel();
    }
    fn stop(&self) {
        // Host read and commit boundaries see revocation before cooperative guest cancellation.
        self.revocation.revoke();
        self.cancel.cancel();
        #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
        if let Some(context) = &self.channel {
            context.revoke();
        }
    }
}
/// Owns preparation and the approved connection. This stays valid only while its control is live.
/// References are trusted host adapters, never guest-facing administrative APIs.
pub struct ManagedInstance {
    package: PreparedPackage,
    connection: Connection,
    control: Arc<Control>,
}
/// A one-way stop signal for the original instance. It neither owns the
/// connection nor proves closure; an expired weak reference is not a receipt.
#[derive(Clone)]
pub struct InstanceStopHandle(Weak<Control>);
impl InstanceStopHandle {
    pub fn request_stop(&self) {
        if let Some(control) = self.0.upgrade() {
            control.signal_stop();
        }
    }
}
impl ManagedInstance {
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    pub(crate) fn consume_channel_compatibility_budget(&self) -> bool {
        self.control
            .channel_compatibility_budget
            .as_ref()
            .is_none_or(|approval| approval.swap(false, Ordering::AcqRel))
    }

    pub fn stop_handle(&self) -> InstanceStopHandle {
        InstanceStopHandle(Arc::downgrade(&self.control))
    }
    pub(crate) fn io_control(&self) -> &Arc<Control> {
        &self.control
    }
    fn binding_matches(&self) -> bool {
        self.connection.binding() == self.control.binding
    }
    pub fn package(&self) -> &PreparedPackage {
        &self.package
    }
    pub fn connection(&self) -> &Connection {
        &self.connection
    }
    /// Allows trusted object grant setup without separating package and connection ownership.
    pub fn parts_mut(&mut self) -> (&PreparedPackage, &mut Connection) {
        (&self.package, &mut self.connection)
    }
    pub(crate) fn cancellation(&self) -> Cancellation {
        self.control.cancel.clone()
    }
    /// Revoke the original instance immediately without waiting for queue/storage locks.
    /// The original worker and cleanup owner retain responsibility for actual reclamation.
    pub fn request_stop(&self) {
        self.control.signal_stop();
    }
    pub fn stop(&self) {
        self.control.stop();
    }
    /// Release the host's bounded instance record. Stop still applies if a wrong host is supplied.
    pub fn close(&self, host: &mut HostRuntime) -> morrow_core::Result<()> {
        self.stop();
        if !self.binding_matches() {
            return Err(Error::Invalid("replaced managed connection"));
        }
        host.disconnect(&self.connection)
    }
    pub fn run(&self, host: &mut HostRuntime, clock: impl FnMut() -> u64) -> Report {
        if !self.binding_matches() {
            return Report {
                outcome: Err(Fault::PackageBinding),
                host_calls: 0,
                fuel_remaining: self.package.limits().fuel,
            };
        }
        self.package
            .run(host, &self.connection, clock, self.control.cancel.clone())
    }
    pub fn run_task(
        &self,
        host: &mut HostRuntime,
        input: &morrow_core::task::Invocation,
        clock: impl FnMut() -> u64,
    ) -> TaskReport {
        if !self.binding_matches() {
            return TaskReport {
                execution: Report {
                    outcome: Err(Fault::PackageBinding),
                    host_calls: 0,
                    fuel_remaining: self.package.limits().fuel,
                },
                response: None,
                output: None,
                failure: None,
            };
        }
        self.package.run_task(
            host,
            &self.connection,
            input,
            clock,
            self.control.cancel.clone(),
        )
    }
}
impl Drop for ManagedInstance {
    fn drop(&mut self) {
        self.stop();
    }
}
#[derive(Clone, Copy)]
enum ConnectionProfile {
    Default,
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    BlobUpload(Limits),
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    ChannelCompatibility {
        digest: [u8; 32],
        revision: u64,
    },
}

/// One manager owns registry mutation. No mutable registry or unchecked connection factory escapes.
/// Existing low-level trusted APIs remain available; this is not isolation from the trusted host.
pub struct Manager {
    identity: Arc<()>,
    // Invalidate before any selected-registry mutation; old approvals never revive.
    changes_revision: Arc<AtomicBool>,
    #[cfg(windows)]
    account_revision_stop: Option<Weak<dyn Fn() + Send + Sync>>,
    registry: Registry,
    limits: Limits,
    instances: BTreeMap<String, Vec<Weak<Control>>>,
    // Same original controls; only the new exec profile has a registry-wide revision fence.
    agent_session_exec_controls: Vec<Weak<Control>>,
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    channel_cleanup: Vec<Arc<crate::channel::ChannelContext>>,
}
/// Valid only while the original selection owner and registry revision are live.
#[derive(Clone)]
pub struct SelectionRevision {
    owner: Weak<()>,
    revision: Weak<AtomicBool>,
}
impl SelectionRevision {
    pub fn is_current(&self) -> bool {
        self.owner.upgrade().is_some()
            && self.revision.upgrade()
                .is_some_and(|changed| !changed.load(Ordering::Acquire))
    }
}
#[cfg(windows)]
pub type AccountRevision = SelectionRevision;

impl Manager {
    pub fn new(registry: Registry, limits: Limits) -> Self {
        Self {
            identity: Arc::new(()),
            changes_revision: Arc::new(AtomicBool::new(false)),
            #[cfg(windows)]
            account_revision_stop: None,
            registry,
            limits,
            instances: BTreeMap::new(),
            agent_session_exec_controls: Vec::new(),
            #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
            channel_cleanup: Vec::new(),
        }
    }
    pub(crate) fn identity(&self) -> Weak<()> {
        Arc::downgrade(&self.identity)
    }
    pub(crate) fn changes_revision_guard(&self) -> Arc<AtomicBool> {
        Arc::clone(&self.changes_revision)
    }
    pub fn selection_revision(&self) -> SelectionRevision {
        SelectionRevision {
            owner: self.identity(),
            revision: Arc::downgrade(&self.changes_revision),
        }
    }
    #[cfg(windows)]
    pub fn account_revision(&self) -> AccountRevision {
        self.selection_revision()
    }
    /// One original account worker may wait on the selected registry revision.
    /// Replacing any selection cancels it before registry changes are published.
    #[cfg(windows)]
    pub fn watch_account_revision(
        &mut self,
        revision: u64,
        stop: &Arc<dyn Fn() + Send + Sync>,
    ) -> Result<()> {
        if self.revision() != revision
            || self
                .account_revision_stop
                .as_ref()
                .and_then(Weak::upgrade)
                .is_some()
        {
            return Err(Error::RevisionConflict.into());
        }
        self.account_revision_stop = Some(Arc::downgrade(stop));
        Ok(())
    }
    #[cfg(windows)]
    fn stop_account_revision(&mut self) {
        if let Some(stop) = self.account_revision_stop.take().and_then(|s| s.upgrade()) {
            stop();
        }
    }
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    pub(crate) fn upload_revision_guard(&self) -> Arc<AtomicBool> {
        // Shared invalidation signal only; no channel permission is inherited.
        Arc::clone(&self.changes_revision)
    }
    /// Reap original managed channel resources without granting new source authority.
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    pub fn reap_channels(&mut self) -> usize {
        self.channel_cleanup
            .retain(|context| context.reap() != 0 || Arc::strong_count(context) > 1);
        self.channel_cleanup
            .iter()
            .map(|context| context.reap())
            .sum()
    }
    pub fn revision(&self) -> u64 {
        self.registry.revision()
    }
    /// Store immutable bytes without selecting, approving, or stopping a live instance.
    pub fn install_package(&self, archive: &[u8]) -> Result<[u8; 32]> {
        Ok(self.registry.install_package(archive)?)
    }
    pub fn installed_package(&self, digest: [u8; 32]) -> Result<Package> {
        Ok(self.registry.installed_package(digest)?)
    }
    pub fn persisted_snapshot(&self) -> Result<Option<Vec<u8>>> {
        Ok(self.registry.persisted_snapshot()?)
    }
    /// Revalidate installed bytes before using their identity for revocation.
    pub fn select_digest(&mut self, digest: [u8; 32], revision: u64) -> Result<()> {
        self.check_revision(revision)?;
        let package = self.registry.installed_package(digest)?;
        self.select(&package, revision)
    }
    pub fn selection(&self, id: &str) -> Option<&Selection> {
        self.registry.selection(id)
    }
    pub fn selections(&self) -> impl Iterator<Item = &Selection> {
        self.registry.selections()
    }
    /// Plan only: validates approved immutable selections without connecting, enabling or writing.
    /// Optional requests are followed only after their caller becomes reachable from the root.
    pub fn activation_plan(
        &self,
        root: &str,
        optional: &[OptionalDependency],
        expected_revision: u64,
    ) -> Result<ActivationPlan> {
        self.check_revision(expected_revision)?;
        let valid_identity = |value: &str| {
            !value.is_empty()
                && value.len() <= 256
                && !value
                    .chars()
                    .any(|c| c.is_control() || matches!(c, '/' | ':' | '\\'))
        };
        if !valid_identity(root) {
            return Err(Error::Invalid("activation root").into());
        }
        // At most 64 packages, each declaring at most 16 slots; reject before copying requests.
        if optional.len() > 64 * morrow_core::plugin_package::MAX_DEPENDENCIES {
            return Err(Error::Limit.into());
        }
        let mut requests = BTreeSet::new();
        for request in optional {
            if !valid_identity(&request.caller)
                || !valid_identity(&request.slot)
                || !requests.insert((request.caller.clone(), request.slot.clone()))
            {
                return Err(Error::Invalid("invalid or duplicate optional dependency").into());
            }
        }
        let mut pending = BTreeSet::from([root.to_owned()]);
        let mut packages = BTreeMap::new();
        let mut edges = BTreeSet::new();
        let mut followed = BTreeSet::new();
        while let Some(id) = pending.pop_first() {
            if packages.contains_key(&id) {
                continue;
            }
            if packages.len() >= 64 {
                return Err(Error::Limit.into());
            }
            let (package, selection) = self.registry.resolve_enabled(&id)?;
            if package.manifest().guest_abi_version != 2 {
                return Err(Error::UnsupportedVersion.into());
            }
            packages.insert(id.clone(), selection.digest);
            for declaration in &package.manifest().dependencies {
                let key = (id.clone(), declaration.slot.clone());
                if requests.contains(&key) {
                    if !declaration.optional {
                        return Err(Error::Invalid("explicit slot is not optional").into());
                    }
                    followed.insert(key);
                } else if declaration.optional {
                    continue;
                }
                let (lock, provider, provider_selection) =
                    self.registry.resolve_dependency(&id, &declaration.slot)?;
                // resolve_dependency checks both current digests, declarations and provider closure.
                if lock.caller_digest != package.digest()
                    || lock.provider_digest != provider.digest()
                    || lock.provider_digest != provider_selection.digest
                {
                    return Err(Error::RevisionConflict.into());
                }
                if !declaration.optional {
                    edges.insert((id.clone(), lock.provider_id.clone()));
                }
                if !packages.contains_key(&lock.provider_id) {
                    pending.insert(lock.provider_id);
                }
            }
            if packages.len() + pending.len() > 64 {
                return Err(Error::Limit.into());
            }
        }
        if followed != requests {
            return Err(Error::Invalid("optional slot caller unreachable or undeclared").into());
        }
        let mut required = BTreeSet::from([root.to_owned()]);
        let mut frontier = vec![root.to_owned()];
        while let Some(caller) = frontier.pop() {
            for (_, provider) in edges.iter().filter(|(from, _)| from == &caller) {
                if required.insert(provider.clone()) {
                    frontier.push(provider.clone());
                }
            }
        }
        let mut remaining: BTreeMap<String, usize> =
            packages.keys().map(|id| (id.clone(), 0)).collect();
        let mut dependents: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();
        for (caller, provider) in &edges {
            *remaining.get_mut(caller).expect("included caller") += 1;
            dependents
                .entry(provider.clone())
                .or_default()
                .insert(caller.clone());
        }
        let mut ready: BTreeSet<_> = remaining
            .iter()
            .filter(|(_, count)| **count == 0)
            .map(|(id, _)| id.clone())
            .collect();
        let mut ordered = Vec::new();
        while let Some(id) = ready.pop_first() {
            ordered.push(PlannedPackage {
                id: id.clone(),
                digest: packages[&id],
            });
            if let Some(callers) = dependents.get(&id) {
                for caller in callers {
                    let count = remaining.get_mut(caller).expect("included dependent");
                    *count -= 1;
                    if *count == 0 {
                        ready.insert(caller.clone());
                    }
                }
            }
        }
        if ordered.len() != packages.len() {
            return Err(Error::Invalid("required activation cycle").into());
        }
        Ok(ActivationPlan {
            root: root.into(),
            revision: expected_revision,
            packages: ordered,
            required,
            required_edges: edges.into_iter().collect(),
            optionals: optional.to_vec(),
        })
    }
    fn check_revision(&self, revision: u64) -> Result<()> {
        self.registry.ensure_ready()?;
        if revision != self.revision() {
            return Err(Error::RevisionConflict.into());
        }
        Ok(())
    }
    pub fn checked_selection(
        &self,
        id: &str,
        digest: [u8; 32],
        revision: u64,
    ) -> Result<&Selection> {
        self.check_revision(revision)?;
        let selection = self.selection(id).ok_or(Error::NotFound)?;
        if selection.digest != digest {
            return Err(Error::RevisionConflict.into());
        }
        Ok(selection)
    }
    fn revoke(&mut self, id: &str) {
        if let Some(controls) = self.instances.remove(id) {
            for control in controls.into_iter().filter_map(|w| w.upgrade()) {
                control.stop();
            }
        }
    }
    fn revoke_required_tree(&mut self, id: &str) {
        // Revoke new exec grants before any selected-registry publication, including failure.
        // Existing ordinary and process-profile revocation behavior remains below.
        for control in self
            .agent_session_exec_controls
            .drain(..)
            .filter_map(|control| control.upgrade())
        {
            control.stop();
        }
        #[cfg(windows)]
        self.stop_account_revision();
        self.changes_revision.store(true, Ordering::Release);
        self.changes_revision = Arc::new(AtomicBool::new(false));
        // Snapshot the old graph before registry mutation removes or replaces its edges.
        let callers = self.registry.required_dependents(id);
        for caller in callers {
            self.revoke(&caller);
        }
        self.revoke(id);
    }
    fn owns(&self, instance: &ManagedInstance) -> bool {
        instance.binding_matches()
            && self
                .instances
                .get(&instance.package.package().manifest().package_id)
                .is_some_and(|controls| {
                    controls
                        .iter()
                        .filter_map(Weak::upgrade)
                        .any(|control| Arc::ptr_eq(&control, &instance.control))
                })
    }
    pub(crate) fn validate_instance(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
    ) -> Result<()> {
        if !self.owns(instance)
            || host.connection_phase(instance.connection())
                != Ok(morrow_core::lifecycle::InstancePhase::Ready)
        {
            return Err(Error::Invalid("inactive managed instance").into());
        }
        let (package, _) = self
            .registry
            .resolve_enabled(&instance.package.package().manifest().package_id)?;
        if package.digest() != instance.package.package().digest() {
            return Err(Error::Invalid("stale managed package").into());
        }
        Ok(())
    }
    /// Validate an already authenticated worker's original instance after its owner moved.
    /// This does not create a connection or change any stored capability approval.
    #[allow(clippy::too_many_arguments)]
    pub(crate) fn validate_io_renewal(
        &self,
        id: &str,
        digest: [u8; 32],
        control: &Arc<Control>,
        connection: ConnectionBinding,
        capabilities: &BTreeSet<IoCapability>,
        revision: u64,
    ) -> Result<()> {
        self.check_revision(revision)?;
        if !control.active()
            || control.binding != connection
            || !self.instances.get(id).is_some_and(|controls| {
                controls
                    .iter()
                    .any(|registered| Weak::ptr_eq(registered, &Arc::downgrade(control)))
            })
        {
            return Err(Error::Invalid("inactive managed renewal").into());
        }
        let (package, selection) = self.registry.resolve_enabled(id)?;
        if package.digest() != digest
            || selection.digest != digest
            || capabilities.is_empty()
            || !capabilities.is_subset(package.io_capabilities())
            || !capabilities.is_subset(&selection.approved_io)
        {
            return Err(Error::Invalid("unapproved service renewal").into());
        }
        Ok(())
    }
    fn prune(&mut self) -> usize {
        self.instances.retain(|_, controls| {
            controls.retain(|w| w.strong_count() != 0);
            !controls.is_empty()
        });
        self.instances.values().map(Vec::len).sum()
    }
    /// A validated package supplies the ID before revocation; Registry re-loads the installed digest.
    /// Failed validation/publication can leave old instances stopped while durable selection is intact.
    pub fn select(&mut self, package: &Package, revision: u64) -> Result<()> {
        self.check_revision(revision)?;
        let id = &package.manifest().package_id;
        if self
            .selection(id)
            .is_some_and(|s| s.digest == package.digest())
        {
            return Ok(());
        }
        self.revoke_required_tree(id);
        self.registry.select(package.digest(), revision)?;
        Ok(())
    }
    pub fn approve(
        &mut self,
        id: &str,
        digest: [u8; 32],
        approved: BTreeSet<GrantKind>,
        revision: u64,
    ) -> Result<()> {
        let selection = self.checked_selection(id, digest, revision)?;
        if selection.approved == approved {
            return Ok(());
        }
        // Even widening approvals requires a fresh connection, never mutating a live ceiling.
        self.revoke_required_tree(id);
        self.registry.approve(id, digest, approved, revision)?;
        Ok(())
    }
    /// Validate before revoking; even broader approval needs a new actual connection.
    pub fn approve_io(
        &mut self,
        id: &str,
        digest: [u8; 32],
        approved: BTreeSet<IoCapability>,
        revision: u64,
    ) -> Result<()> {
        self.registry
            .validate_io_approval(id, digest, &approved, revision)?;
        if self
            .selection(id)
            .is_some_and(|s| s.approved_io == approved)
        {
            return Ok(());
        }
        self.revoke_required_tree(id);
        self.registry.approve_io(id, digest, approved, revision)?;
        Ok(())
    }
    #[cfg(windows)]
    pub fn set_oauth_services(
        &mut self,
        id: &str,
        digest: [u8; 32],
        revision: u64,
        services: Vec<morrow_core::plugin_package::registry::ApprovedOAuthService>,
    ) -> Result<()> {
        self.registry
            .validate_oauth_services(id, digest, revision, &services)?;
        if self
            .selection(id)
            .is_some_and(|s| s.oauth_services == services)
        {
            return Ok(());
        }
        self.revoke_required_tree(id);
        Ok(self
            .registry
            .set_oauth_services(id, digest, revision, services)?)
    }
    /// Independent exact-package ceiling. A live upload operation requires a separate original-owner binding.
    pub fn approve_blob_upload(
        &mut self,
        id: &str,
        digest: [u8; 32],
        approved: bool,
        revision: u64,
    ) -> Result<()> {
        self.registry
            .validate_blob_upload_approval(id, digest, approved, revision)?;
        if self
            .selection(id)
            .is_some_and(|s| s.approved_blob_upload == approved)
        {
            return Ok(());
        }
        self.revoke_required_tree(id);
        self.registry
            .approve_blob_upload(id, digest, approved, revision)?;
        Ok(())
    }
    /// Independent exact-package watch ceiling; no live path or observation is restored.
    pub fn approve_fs_watch(
        &mut self,
        id: &str,
        digest: [u8; 32],
        approved: bool,
        revision: u64,
    ) -> Result<()> {
        self.registry
            .validate_fs_watch_approval(id, digest, approved, revision)?;
        if self
            .selection(id)
            .is_some_and(|s| s.approved_fs_watch == approved)
        {
            return Ok(());
        }
        self.revoke_required_tree(id);
        self.registry
            .approve_fs_watch(id, digest, approved, revision)?;
        Ok(())
    }
    /// Bind a previously approved ceiling to this exact live host/instance. This does
    /// not grant an origin, filesystem path, credential or listener address.
    #[allow(clippy::too_many_arguments)]
    pub fn bind_io(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
        expected_digest: [u8; 32],
        expected_revision: u64,
        requested: &BTreeSet<IoCapability>,
        expires: u64,
        now: u64,
    ) -> Result<IoBinding> {
        self.bind_io_kind(
            host,
            instance,
            expected_digest,
            expected_revision,
            requested,
            expires,
            now,
            false,
            None,
            None,
            false,
        )
    }
    /// Explicit trusted-host approval of one fixed service run on this exact instance.
    /// The package profile is only a ceiling. This does not grant a listener address,
    /// remote principal, content access or outbound endpoint, nor restore a persisted approval.
    /// Rebinding/renewal on the same instance is rejected even after all handles are dropped.
    #[allow(clippy::too_many_arguments)]
    pub fn bind_service_run(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
        expected_digest: [u8; 32],
        expected_revision: u64,
        requested: &BTreeSet<IoCapability>,
        expires: u64,
        now: u64,
    ) -> Result<IoBinding> {
        if !requested.contains(&IoCapability::HttpListen)
            || !requested.contains(&IoCapability::HttpPublish)
        {
            return Err(Error::Invalid("service run requires listen and publish").into());
        }
        self.bind_io_kind(
            host,
            instance,
            expected_digest,
            expected_revision,
            requested,
            expires,
            now,
            true,
            None,
            None,
            false,
        )
    }
    /// Explicit initial run approval with cumulative task and byte ceilings.
    /// Only packages declaring the budget feature are accepted; no implicit defaults.
    /// Rebinding stays forbidden. A managed worker can explicitly renew this run
    /// within its original package horizon and totals without resetting its ledger.
    #[allow(clippy::too_many_arguments)]
    pub fn bind_budgeted_service_run(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
        expected_digest: [u8; 32],
        expected_revision: u64,
        requested: &BTreeSet<IoCapability>,
        expires: u64,
        now: u64,
        budget: ServiceRunBudget,
    ) -> Result<IoBinding> {
        if !requested.contains(&IoCapability::HttpListen)
            || !requested.contains(&IoCapability::HttpPublish)
        {
            return Err(Error::Invalid("service run requires listen and publish").into());
        }
        self.bind_io_kind(
            host,
            instance,
            expected_digest,
            expected_revision,
            requested,
            expires,
            now,
            true,
            Some(budget),
            None,
            false,
        )
    }
    /// Explicit host approval for one mutation-only budget on this exact live
    /// instance. The package declaration is a ceiling, never permission.
    /// A second binding cannot reset the instance's cumulative ledger.
    #[allow(clippy::too_many_arguments)]
    pub fn bind_budgeted_mutation(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
        expected_digest: [u8; 32],
        expected_revision: u64,
        requested: &BTreeSet<IoCapability>,
        expires: u64,
        now: u64,
        budget: MutationBudget,
    ) -> Result<IoBinding> {
        if requested.is_empty()
            || requested.iter().any(|cap| {
                !matches!(
                    cap,
                    IoCapability::FileCreate
                        | IoCapability::FileReplace
                        | IoCapability::FileDelete
                        | IoCapability::FileRename
                )
            })
        {
            return Err(
                Error::Invalid("mutation budget requires create, replace or delete").into(),
            );
        }
        self.bind_io_kind(
            host,
            instance,
            expected_digest,
            expected_revision,
            requested,
            expires,
            now,
            false,
            None,
            Some(budget),
            false,
        )
    }
    /// Bind only bounded original-plan discovery and reconciliation on a live
    /// mutation-budget package. This uses its ordinary IO declaration; a
    /// published extended ceiling never becomes approved execution authority.
    #[allow(clippy::too_many_arguments)]
    pub fn bind_mutation_history(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
        expected_digest: [u8; 32],
        expected_revision: u64,
        requested: &BTreeSet<IoCapability>,
        expires: u64,
        now: u64,
    ) -> Result<IoBinding> {
        if requested.len() != 1
            || !requested.iter().all(|cap| {
                matches!(
                    cap,
                    IoCapability::FileCreate
                        | IoCapability::FileReplace
                        | IoCapability::FileDelete
                        | IoCapability::FileRename
                )
            })
            || !instance.package.package().mutation_enabled()
            || instance.package.package().mutation_budget().is_none()
        {
            return Err(
                Error::Invalid("mutation history requires a budgeted mutation package").into(),
            );
        }
        self.bind_io_kind(
            host,
            instance,
            expected_digest,
            expected_revision,
            requested,
            expires,
            now,
            false,
            None,
            None,
            true,
        )
    }
    #[allow(clippy::too_many_arguments)]
    fn bind_io_kind(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
        expected_digest: [u8; 32],
        expected_revision: u64,
        requested: &BTreeSet<IoCapability>,
        expires: u64,
        now: u64,
        service_run: bool,
        run_budget: Option<ServiceRunBudget>,
        mutation_budget: Option<MutationBudget>,
        mutation_history: bool,
    ) -> Result<IoBinding> {
        let package = instance.package.package();
        let selection = self.checked_selection(
            &package.manifest().package_id,
            expected_digest,
            expected_revision,
        )?;
        self.validate_instance(host, instance)?;
        if !instance.control.active()
            || package.digest() != expected_digest
            || instance.connection().package_digest() != Some(expected_digest)
            || requested.is_empty()
            || !requested.is_subset(package.io_capabilities())
            || !requested.is_subset(&selection.approved_io)
            || package.mutation_budget().is_some()
                != (mutation_budget.is_some() || mutation_history)
            || mutation_history && !package.mutation_enabled()
        {
            return Err(Error::Invalid("unapproved IO binding").into());
        }
        IoBinding::new(
            self,
            host,
            instance,
            requested.clone(),
            expires,
            now,
            service_run,
            run_budget,
            mutation_budget,
            mutation_history,
        )
        .map_err(ManagerError::Io)
    }
    /// Explicit trusted-host grant of a host-selected local source on this exact live instance.
    /// The package declaration supplies ceilings only; no IO or content grant is created.
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    #[allow(clippy::too_many_arguments)]
    pub fn bind_channel(
        &self,
        host: &HostRuntime,
        instance: &ManagedInstance,
        expected_digest: [u8; 32],
        expected_revision: u64,
        source: crate::channel::Source,
        budget: morrow_core::channel::Budget,
        expires: u64,
        now: u64,
    ) -> Result<crate::channel::ChannelBroker> {
        self.checked_selection(
            &instance.package.package().manifest().package_id,
            expected_digest,
            expected_revision,
        )?;
        self.validate_instance(host, instance)?;
        let package = instance.package.package();
        let declaration = package
            .channel_declaration()
            .ok_or(Error::Invalid("channel profile not declared"))?;
        let number = match source.kind {
            morrow_core::channel::Kind::ByteStream => 1,
            morrow_core::channel::Kind::Events => 2,
        };
        if !instance.control.active()
            || package.digest() != expected_digest
            || instance.connection().package_digest() != Some(expected_digest)
            || !declaration.kinds.contains(&number)
        {
            return Err(Error::Invalid("unapproved channel binding").into());
        }
        crate::channel::ChannelBroker::bind(self, host, instance, source, budget, expires, now)
            .map_err(|_| ManagerError::Core(Error::Invalid("channel binding denied")))
    }
    pub fn set_enabled(
        &mut self,
        id: &str,
        digest: [u8; 32],
        enabled: bool,
        revision: u64,
    ) -> Result<()> {
        let selection = self.checked_selection(id, digest, revision)?;
        let peers = if enabled {
            self.registry.exclusive_peers(id, digest, revision)?
        } else {
            vec![]
        };
        if selection.enabled == enabled && peers.is_empty() {
            return Ok(());
        }
        self.revoke_required_tree(id);
        for peer in peers {
            self.revoke_required_tree(&peer);
        }
        self.registry.set_enabled(id, digest, enabled, revision)?;
        Ok(())
    }
    pub fn remove(&mut self, id: &str, revision: u64) -> Result<()> {
        self.check_revision(revision)?;
        if self.selection(id).is_none() {
            return Err(Error::NotFound.into());
        }
        self.revoke_required_tree(id);
        self.registry.remove(id, revision)?;
        Ok(())
    }
    pub fn dependency(&self, caller: &str, slot: &str) -> Option<&LockedDependency> {
        self.registry.dependency(caller, slot)
    }
    /// Explicit host approval of an immutable provider for a declared caller slot.
    /// Approval stores no scope, expiry, process identity or reusable execution authority.
    #[allow(clippy::too_many_arguments)]
    pub fn approve_dependency(
        &mut self,
        caller: &str,
        caller_digest: [u8; 32],
        slot: &str,
        provider: &str,
        provider_digest: [u8; 32],
        revision: u64,
    ) -> Result<()> {
        self.checked_selection(caller, caller_digest, revision)?;
        self.checked_selection(provider, provider_digest, revision)?;
        if self.registry.dependency(caller, slot).is_some_and(|lock| {
            lock.caller_digest == caller_digest
                && lock.provider_id == provider
                && lock.provider_digest == provider_digest
        }) {
            return Ok(());
        }
        self.revoke_required_tree(caller);
        self.registry.approve_dependency(
            caller,
            caller_digest,
            slot,
            provider,
            provider_digest,
            revision,
        )?;
        Ok(())
    }
    pub fn remove_dependency(&mut self, caller: &str, slot: &str, revision: u64) -> Result<()> {
        self.check_revision(revision)?;
        if self.registry.dependency(caller, slot).is_none() {
            return Err(Error::NotFound.into());
        }
        self.revoke_required_tree(caller);
        self.registry.remove_dependency(caller, slot, revision)?;
        Ok(())
    }
    /// Restored records select immutable code only. A fresh live route requires actual managed
    /// endpoints from this manager and a new trusted scope/deadline in the current host.
    #[allow(clippy::too_many_arguments)]
    pub fn bind_locked_dependency(
        &self,
        host: &HostRuntime,
        caller: &ManagedInstance,
        provider: &ManagedInstance,
        slot: &str,
        scope: &str,
        expires: u64,
        now: u64,
    ) -> Result<Dependency> {
        if !self.owns(caller) || !self.owns(provider) {
            return Err(Error::Invalid("foreign managed dependency instance").into());
        }
        let caller_package = caller.package.package();
        let provider_package = provider.package.package();
        let (lock, _, _) = self
            .registry
            .resolve_dependency(&caller_package.manifest().package_id, slot)?;
        if lock.caller_digest != caller_package.digest()
            || lock.provider_digest != provider_package.digest()
            || lock.provider_id != provider_package.manifest().package_id
        {
            return Err(Error::RevisionConflict.into());
        }
        let required = caller_package.dependency(slot)?;
        Dependency::bind(
            host,
            Endpoint {
                package: &caller.package,
                connection: &caller.connection,
            },
            Endpoint {
                package: &provider.package,
                connection: &provider.connection,
            },
            Spec {
                handler: &required.handler,
                input_type: &required.input_type,
                output_type: &required.output_type,
                scope,
                expires,
            },
            now,
        )
        .map_err(ManagerError::Dependency)
    }
    /// Validate current enabled state and package bytes, then bind the stored approved ceiling.
    pub fn connect(&mut self, id: &str, host: &mut HostRuntime) -> Result<ManagedInstance> {
        self.connect_profile(id, host, ConnectionProfile::Default)
    }
    /// Pure preparation check using this Manager's actual policy. No HostRuntime
    /// or connection factory is supplied, so a refusal has not allocated a host
    /// instance. Success reserves nothing: connect must independently revalidate.
    pub fn validate_preparation(&self, id: &str, digest: [u8; 32], revision: u64) -> Result<()> {
        self.check_revision(revision)?;
        let (package, selection) = self.registry.resolve_enabled(id)?;
        if selection.digest != digest {
            return Err(Error::RevisionConflict.into());
        }
        PreparedPackage::new(package, self.limits)?;
        Ok(())
    }
    /// Explicit trusted-host budget for the independent upload profile only.
    /// This does not approve the package or nominate an object. Ordinary connect
    /// keeps the Manager's original policy, including its original call/fuel limits.
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    pub fn connect_blob_upload(
        &mut self,
        id: &str,
        host: &mut HostRuntime,
        limits: Limits,
    ) -> Result<ManagedInstance> {
        self.connect_profile(id, host, ConnectionProfile::BlobUpload(limits))
    }

    /// A trusted host may approve one channel invocation at the compatibility
    /// ceiling for the exact enabled package and registry revision it reviewed.
    /// Package declarations still cap execution, and the approval is spent
    /// before entering Wasm, including when starting the guest fails.
    #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
    pub fn connect_channel_with_compatibility_budget(
        &mut self,
        id: &str,
        digest: [u8; 32],
        revision: u64,
        host: &mut HostRuntime,
    ) -> Result<ManagedInstance> {
        self.check_revision(revision)?;
        self.connect_profile(
            id,
            host,
            ConnectionProfile::ChannelCompatibility { digest, revision },
        )
    }

    fn connect_profile(
        &mut self,
        id: &str,
        host: &mut HostRuntime,
        profile: ConnectionProfile,
    ) -> Result<ManagedInstance> {
        #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
        {
            self.reap_channels();
            if self.channel_cleanup.len() >= MAX_INSTANCES {
                return Err(Error::Limit.into());
            }
        }
        if self.prune() >= MAX_INSTANCES {
            return Err(Error::Limit.into());
        }
        let (package, selection) = self.registry.resolve_enabled(id)?;
        let limits = match profile {
            ConnectionProfile::Default => self.limits,
            #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
            ConnectionProfile::BlobUpload(limits) => {
                if package.blob_upload_declaration().is_none() || !selection.approved_blob_upload {
                    return Err(Error::Invalid("independent upload approval required").into());
                }
                limits
            }
            #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
            ConnectionProfile::ChannelCompatibility { digest, revision } => {
                self.check_revision(revision)?;
                if selection.digest != digest {
                    return Err(Error::RevisionConflict.into());
                }
                if package.channel_declaration().is_none() || !package.capabilities().is_empty() {
                    return Err(Error::Invalid(
                        "compatibility budget requires a source-only channel",
                    )
                    .into());
                }
                Limits {
                    fuel: 100_000_000,
                    memory_bytes: self.limits.memory_bytes.min(Limits::default().memory_bytes),
                    host_calls: 256,
                }
            }
        };
        let package = PreparedPackage::new(package, limits)?;
        let connection = package.connect_approved(host, &selection.approved)?;
        let revocation = match host.revocation(&connection) {
            Ok(v) => v,
            Err(e) => {
                let _ = host.disconnect(&connection);
                return Err(e.into());
            }
        };
        let control = Arc::new(Control {
            binding: connection.binding(),
            io: package.package().io_declaration().and_then(|d| {
                d.budget.as_ref().map(|b| {
                    Arc::new(IoContext::new(
                        b,
                        package
                            .package()
                            .mutation_budget()
                            .map(|budget| MutationBudget {
                                max_resources: budget.max_resources,
                                max_job_bytes: budget.max_job_bytes,
                                max_bytes: budget.max_bytes,
                            }),
                        d.service_run.as_ref().map(|run| run.max_duration_ms),
                        d.service_run
                            .as_ref()
                            .and_then(|run| run.budget.as_ref())
                            .map(|budget| ServiceRunBudget {
                                max_jobs: budget.max_jobs,
                                max_bytes: budget.max_bytes,
                            }),
                    ))
                })
            }),
            #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
            channel: package
                .package()
                .channel_declaration()
                .and_then(|declaration| {
                    declaration
                        .budget
                        .as_ref()
                        .and_then(|budget| morrow_core::channel::Budget::from_proto(budget).ok())
                        .map(|budget| Arc::new(crate::channel::ChannelContext::new(budget)))
                }),
            #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
            channel_compatibility_budget: matches!(
                profile,
                ConnectionProfile::ChannelCompatibility { .. }
            )
            .then(|| std::sync::atomic::AtomicBool::new(true)),
            revocation,
            cancel: Cancellation::default(),
            #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
            blob_upload: package
                .package()
                .blob_upload_declaration()
                .map(|declaration| {
                    Arc::new(crate::blob_upload_binding::UploadContext::new(
                        declaration,
                        package.limits(),
                    ))
                }),
        });
        self.instances
            .entry(id.into())
            .or_default()
            .push(Arc::downgrade(&control));
        #[cfg(all(feature = "packages", not(target_arch = "wasm32")))]
        if let Some(context) = &control.channel {
            self.channel_cleanup.push(context.clone());
        }
        Ok(ManagedInstance {
            package,
            connection,
            control,
        })
    }
}
impl Drop for Manager {
    fn drop(&mut self) {
        #[cfg(windows)]
        self.stop_account_revision();
        for controls in self.instances.values() {
            for control in controls.iter().filter_map(Weak::upgrade) {
                control.stop();
            }
        }
    }
}
