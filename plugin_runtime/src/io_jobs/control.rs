//! Shared worker state, lock ordering, cancellation and cumulative charges.
use super::*;

fn binding_fault(error: BindingError) -> Fault {
    match error {
        BindingError::Expired => Fault::Deadline,
        BindingError::Limit => Fault::Limits,
        BindingError::Denied => Fault::InactiveConnection,
        BindingError::Clock => Fault::TaskProtocol,
    }
}

fn execution_fault(error: io_execution::Error) -> Fault {
    match error {
        io_execution::Error::Expired => Fault::Deadline,
        io_execution::Error::Cancelled => Fault::Cancelled,
        io_execution::Error::Clock => Fault::TaskProtocol,
        io_execution::Error::Limit => Fault::Limits,
        _ => Fault::InactiveConnection,
    }
}

impl Control {
    // Both external-manager and original-owner commands use this single CAS
    // path. `permitted` is private cancellation state, sampled under admission's
    // lock so cancellation winning that lock cannot race into a later renewal.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn renew_service_run(
        &self,
        manager: &Manager,
        grant: &ServiceGrant,
        expected_registry_revision: u64,
        expected_run_revision: u64,
        expires: u64,
        budget: ServiceRunBudget,
        permitted: impl FnOnce() -> bool,
    ) -> Result<ServiceRunSnapshot, BindingError> {
        let authority = self.authority.as_ref().ok_or(BindingError::Denied)?;
        // Foreign identities must not sample or poison the original clock.
        authority
            .binding
            .validate_renewal_manager(manager, expected_registry_revision)?;
        grant.validate_binding(&authority.binding)?;
        let state = self.lock();
        if state.phase != Phase::Running
            || self.revocation.is_revoked()
            || authority.cancellation.fault().is_some()
            || !permitted()
        {
            return Err(BindingError::Denied);
        }
        // Preserve state -> ticket (above) -> clock -> IO context ordering.
        // The original grant also rechecks configuration, publication and any
        // listener authority before the same original run's mutation.
        authority.with_time(|now| {
            grant.check(now)?;
            authority.binding.renew_service_run(
                manager,
                expected_registry_revision,
                expected_run_revision,
                expires,
                budget,
                now,
            )
        })
    }

    pub(super) fn lock(&self) -> std::sync::MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(|e| e.into_inner())
    }
    pub(super) fn fault(&self, cancel: &Cancellation) -> Option<Fault> {
        self.job_fault(cancel, None, &[], None)
    }
    pub(super) fn job_fault(
        &self,
        cancel: &Cancellation,
        service: Option<&ServiceGrant>,
        http: &[crate::http_io::HttpCallGuard],
        content: Option<&ServiceContentAccess>,
    ) -> Option<Fault> {
        cancel
            .fault()
            .or_else(|| self.revocation.is_revoked().then_some(Fault::Cancelled))
            .or_else(|| {
                self.authority.as_ref().and_then(|authority| {
                    authority
                        .with_execution_time(|now| {
                            authority.binding.check_liveness(now)?;
                            if let Some(grant) = service {
                                grant.check(now)?;
                            }
                            if let Some(content) = content {
                                content.check_at(now)?;
                            }
                            crate::http_io::HttpCallGuard::check_all_at(http, now)
                        })
                        .err()
                        .map(execution_fault)
                })
            })
    }
    pub(super) fn operation_fault(&self, grant: Option<&OperationHistoryGrant>) -> Option<Fault> {
        let grant = grant?;
        let Some(authority) = &self.authority else {
            return Some(Fault::InactiveConnection);
        };
        authority
            .with_execution_time(|now| {
                authority.binding.check_liveness(now)?;
                grant.check_at(now)
            })
            .err()
            .map(execution_fault)
    }
    pub(super) fn refresh(&self, slot: &mut Slot) {
        if let Some(fault) = self
            .job_fault(
                &slot.cancel,
                slot.service_grant.as_ref(),
                &slot.http_guards,
                slot.service_content.as_ref(),
            )
            .or_else(|| self.operation_fault(slot.operation_history.as_ref()))
            && let Some(report) = &mut slot.report
        {
            suppress(report, fault);
        } else if let Some(report) = &mut slot.report
            && let Some(validity) = &report.service_validity
            && let Err(error) = validity.check()
        {
            suppress(report, Fault::Deadline);
            report.service_persistence = Some(if error == io_execution::Error::Expired {
                ServicePersistenceStatus::Expired
            } else {
                ServicePersistenceStatus::Unavailable
            });
        }
    }
    pub(super) fn stop(&self) {
        self.revocation.revoke();
        let mut state = self.lock();
        if !matches!(state.phase, Phase::Stopped | Phase::Failed) {
            state.phase = Phase::Stopping;
        }
        owner_commands::clear_sensitive(&mut state);
        for slot in state.jobs.values_mut() {
            slot.cancel.cancel();
            self.refresh(slot);
        }
    }
    pub(super) fn cancel(&self, serial: u64) {
        let mut state = self.lock();
        if let Some(slot) = state.jobs.get_mut(&serial) {
            slot.cancel.cancel();
            self.refresh(slot);
        }
    }
    pub(super) fn abandon(&self, serial: u64) {
        let mut state = self.lock();
        if let Some(slot) = state.jobs.get_mut(&serial) {
            slot.cancel.cancel();
            if slot.report.is_some() || matches!(state.phase, Phase::Stopped | Phase::Failed) {
                state.jobs.remove(&serial);
            } else if let Some(slot) = state.jobs.get_mut(&serial) {
                slot.abandoned = true;
            }
        }
    }
    /// Cumulative byte admission is never refunded, even after cancellation.
    pub(super) fn charge(
        &self,
        amount: u64,
        capabilities: &[IoCapability],
        lease: Option<&IoJobLease>,
    ) -> Result<(), Fault> {
        let mut state = self.lock();
        let next = state
            .bytes
            .checked_add(amount)
            .filter(|n| *n <= self.limits.max_total_bytes)
            .ok_or(Fault::Limits)?;
        if let (Some(lease), Some(authority)) = (lease, &self.authority) {
            authority
                .with_time(|now| lease.charge(capabilities, amount, now))
                .map_err(binding_fault)?;
        }
        state.bytes = next;
        Ok(())
    }
}
