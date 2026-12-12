//! One explicit review on the original library, with a shared wait and run deadline.
use super::{Outcome, Request, RunControl, Session, budget, handler, page_budget, run_reviewed};
use crate::{Result, err};
use morrow_core::{
    changes_metadata::{BookmarkState, ChangesCursor},
    dispatch::HostRuntime,
    plugin_package::{Package, registry::Registry},
    store::ChangesStoreBinding,
};
use serde::Serialize;
use std::time::{Duration, Instant};

pub(crate) const WAIT_START: &str = "plugin_changes_wait_start";
pub(crate) const WAIT_STATUS: &str = "plugin_changes_wait_status";
pub(crate) const WAIT_CANCEL: &str = "plugin_changes_wait_cancel";
pub(crate) const WAIT_CLAIM: &str = "plugin_changes_wait_claim";
const MAX_WAIT_MS: u64 = 30_000;

pub(crate) fn wait_limit_ms(package: &Package) -> Option<u64> {
    handler(package)?;
    Some(MAX_WAIT_MS.min(budget(package).ok()?.max_duration_ms))
}

#[derive(Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
enum Phase {
    Waiting,
    Available,
    Cancelled,
    Expired,
    Changed,
    Claimed,
    Unconfirmed,
}

#[derive(Serialize)]
pub(crate) struct Status {
    submission: String,
    phase: Phase,
}

struct Grant {
    request: Request,
    id: String,
    digest: [u8; 32],
    revision: u64,
    cards: Vec<String>,
    head: Option<ChangesCursor>,
    binding: ChangesStoreBinding,
    deadline: Instant,
}

pub(super) struct Wait {
    submission: String,
    phase: Phase,
    grant: Option<Grant>,
}

impl Wait {
    pub(super) fn active(&self) -> bool {
        self.grant
            .as_ref()
            .is_some_and(|grant| Instant::now() < grant.deadline)
    }

    fn status(&self) -> Status {
        Status {
            submission: self.submission.clone(),
            phase: self.phase,
        }
    }

    fn refresh(&mut self, host: &HostRuntime, registry: &Registry, cancel: bool) {
        let Some(grant) = &self.grant else {
            return;
        };
        let store = host.store_local();
        self.phase = if cancel {
            Phase::Cancelled
        } else if Instant::now() >= grant.deadline {
            Phase::Expired
        } else if registry.revision() != grant.revision
            || registry
                .selection(&grant.id)
                .is_none_or(|selected| !selected.enabled || selected.digest != grant.digest)
            || store
                .validate_changes_store_binding(&grant.binding)
                .is_err()
        {
            Phase::Changed
        } else {
            match store.inspect_reviewed_changes(grant.digest, &grant.cards, grant.head) {
                Ok(progress) if progress.latest != grant.head => Phase::Changed,
                Ok(progress) if progress.pending => Phase::Available,
                Ok(_) => Phase::Waiting,
                Err(_) => Phase::Unconfirmed,
            }
        };
        if !matches!(self.phase, Phase::Waiting | Phase::Available) {
            self.grant = None;
        }
    }
}

pub(crate) struct ClaimedPage {
    pub(crate) id: String,
    pub(crate) digest: [u8; 32],
    pub(crate) revision: u64,
    pub(crate) cards: Vec<String>,
    pub(crate) outcome: Outcome,
}

impl Session {
    #[allow(clippy::too_many_arguments)]
    pub(crate) fn start_wait(
        &mut self,
        host: &HostRuntime,
        package: &Package,
        revision: u64,
        request: Request,
        cards: Vec<String>,
        bookmark: Option<ChangesCursor>,
        wait_ms: u64,
    ) -> Result<Status> {
        let started = Instant::now();
        let budget = page_budget(package, request.page_size)?;
        self.validate_submission(&request.submission)?;
        if !(1..=MAX_WAIT_MS.min(budget.max_duration_ms)).contains(&wait_ms) {
            return Err("PluginChangesWaitLimit".into());
        }
        let deadline = started + Duration::from_millis(wait_ms);
        let digest = package.digest();
        let store = host.store_local();
        let progress = store
            .inspect_reviewed_changes(digest, &cards, bookmark)
            .map_err(err)?;
        if !matches!(
            progress.bookmark,
            BookmarkState::NotSupplied | BookmarkState::Current
        ) {
            return Err("PluginChangesBookmarkChanged".into());
        }
        let binding = store.changes_store_binding().map_err(err)?;
        if Instant::now() >= deadline {
            return Err("PluginChangesWaitExpired".into());
        }
        let wait = Wait {
            submission: request.submission.clone(),
            phase: if progress.pending {
                Phase::Available
            } else {
                Phase::Waiting
            },
            grant: Some(Grant {
                request,
                id: package.manifest().package_id.clone(),
                digest,
                revision,
                cards,
                head: progress.latest,
                binding,
                deadline,
            }),
        };
        self.seen.insert(wait.submission.clone());
        let status = wait.status();
        self.wait = Some(wait);
        Ok(status)
    }

    pub(crate) fn wait_status(
        &mut self,
        host: &HostRuntime,
        registry: &Registry,
        submission: &str,
        cancel: bool,
    ) -> Status {
        let Some(wait) = self
            .wait
            .as_mut()
            .filter(|wait| wait.submission == submission)
        else {
            return Status {
                submission: submission.to_owned(),
                phase: Phase::Unconfirmed,
            };
        };
        wait.refresh(host, registry, cancel);
        wait.status()
    }

    pub(crate) fn claim_wait(
        &mut self,
        host: &mut HostRuntime,
        registry: &Registry,
        submission: &str,
        effect: &mut &'static str,
        control: &RunControl,
    ) -> Result<ClaimedPage> {
        let Some(wait) = self
            .wait
            .as_mut()
            .filter(|wait| wait.submission == submission)
        else {
            return Err("PluginChangesWaitUnavailable".into());
        };
        wait.refresh(host, registry, false);
        if wait.phase != Phase::Available {
            return Err(match wait.phase {
                Phase::Expired => "PluginChangesWaitExpired",
                Phase::Changed => "PluginChangesSelectionChanged",
                _ => "PluginChangesWaitUnavailable",
            }
            .into());
        }
        let grant = wait.grant.take().ok_or("PluginChangesWaitUnavailable")?;
        wait.phase = Phase::Claimed;
        let (package, selection) = registry.resolve_enabled(&grant.id).map_err(err)?;
        if selection.digest != grant.digest {
            return Err("PluginChangesSelectionChanged".into());
        }
        let outcome = run_reviewed(
            host,
            package,
            grant.request,
            &grant.cards,
            grant.head,
            Some(grant.deadline),
            effect,
            control,
            |_| {},
        )?;
        Ok(ClaimedPage {
            id: grant.id,
            digest: grant.digest,
            revision: grant.revision,
            cards: grant.cards,
            outcome,
        })
    }
}
