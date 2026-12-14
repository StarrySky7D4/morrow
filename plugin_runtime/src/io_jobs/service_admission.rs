//! Service lifetime, owner updates and admission of live and historical requests.
use super::*;

/// Trusted host administration, never exposed to guest imports. A missing
/// acknowledgement is not proof of rollback and must not trigger blind replay.
pub enum ServiceUpdate {
    Configuration {
        value: morrow_core::service_config::Config,
        expected_revision: u64,
    },
    Authority {
        value: morrow_core::service_authority::Record,
        expected_revision: u64,
    },
    Outbound {
        value: morrow_core::outbound_authority::Record,
        expected_revision: u64,
    },
}
pub struct ServiceUpdateHandle {
    receiver: Receiver<morrow_core::Result<()>>,
    consumed: bool,
}
impl ServiceUpdateHandle {
    pub fn read(&mut self) -> Result<Option<morrow_core::Result<()>>, JobError> {
        if self.consumed {
            return Err(JobError::Consumed);
        }
        match self.receiver.try_recv() {
            Ok(result) => {
                self.consumed = true;
                Ok(Some(result))
            }
            Err(mpsc::TryRecvError::Empty) => Ok(None),
            Err(mpsc::TryRecvError::Disconnected) => {
                self.consumed = true;
                Err(JobError::Unavailable)
            }
        }
    }
}

impl<O: HostOwner> IoWorker<O> {
    /// Diagnostic state of the original budgeted run; never a reusable grant.
    pub fn service_run_snapshot(&self) -> Option<ServiceRunSnapshot> {
        self.control
            .authority
            .as_ref()
            .and_then(|authority| authority.binding.service_run_snapshot())
    }

    /// Explicit trusted-host renewal of this same budgeted run. The original
    /// package's first-issuance time horizon and cumulative ceilings still apply.
    /// This does not renew per-request deadlines or independent publication,
    /// authentication, listener and outbound-resource authorizations.
    /// Store-resolved grants recheck their live authority; manually issued grants
    /// retain the trusted host's responsibility for explicit revocation.
    pub fn renew_service_run(
        &self,
        manager: &Manager,
        grant: &ServiceGrant,
        expected_registry_revision: u64,
        expected_run_revision: u64,
        expires: u64,
        budget: ServiceRunBudget,
    ) -> Result<ServiceRunSnapshot, BindingError> {
        self.control.renew_service_run(
            manager,
            grant,
            expected_registry_revision,
            expected_run_revision,
            expires,
            budget,
            || true,
        )
    }

    /// Original run ledger snapshot; reading diagnostics does not confer authority.
    pub fn service_run_usage(&self) -> Option<ServiceRunUsage> {
        self.control
            .authority
            .as_ref()
            .and_then(|authority| authority.binding.service_run_usage())
    }

    /// Enqueue a bounded CAS mutation on the original Store. Acceptance revokes
    /// matching resource dependencies immediately, before an in-flight router can
    /// deliver. A later conflict or storage failure never revives old grants.
    /// Reopening publication requires a fresh resolution and fresh grants.
    pub fn update_service(&self, update: ServiceUpdate) -> Result<ServiceUpdateHandle, JobError> {
        self.enqueue_service_update(update, false)
    }
    /// A reviewed account withdrawal may also stop a credential-dependent request
    /// while its one-shot worker is draining. Only an explicitly disabled account
    /// record can use this lane. CAS and persistence stay on the original Store.
    #[cfg(windows)]
    pub fn withdraw_windows_account(
        &self,
        value: morrow_core::outbound_authority::Record,
        expected_revision: u64,
    ) -> Result<ServiceUpdateHandle, JobError> {
        use morrow_core::outbound_authority::{WINDOWS_OAUTH_PROVIDER, proto::record::Kind};
        let v = value.value();
        if !v.disabled
            || expected_revision == 0
            || expected_revision.checked_add(1) != Some(v.revision)
            || !matches!(&v.kind, Some(Kind::Credential(c)) if c.provider == WINDOWS_OAUTH_PROVIDER)
        {
            return Err(JobError::InvalidOptions);
        }
        self.enqueue_service_update(
            ServiceUpdate::Outbound {
                value,
                expected_revision,
            },
            true,
        )
    }
    fn enqueue_service_update(
        &self,
        update: ServiceUpdate,
        allow_draining: bool,
    ) -> Result<ServiceUpdateHandle, JobError> {
        let mut state = self.control.lock();
        if state.phase != Phase::Running && !(allow_draining && state.phase == Phase::Draining) {
            return Err(JobError::Closed);
        }
        let (sender, receiver) = mpsc::sync_channel(1);
        use morrow_core::store::ServiceAuthorityResource;
        let resource = match &update {
            ServiceUpdate::Configuration { value, .. } => {
                ServiceAuthorityResource::Configuration(value.value().id.clone())
            }
            ServiceUpdate::Authority { value, .. } => {
                ServiceAuthorityResource::Inbound(value.reference())
            }
            ServiceUpdate::Outbound { value, .. } => {
                ServiceAuthorityResource::Outbound(value.reference())
            }
        };
        self.sender
            .try_send(Message::ServiceUpdate(Box::new(update), sender))
            .map_err(|error| match error {
                mpsc::TrySendError::Full(_) => JobError::Busy,
                mpsc::TrySendError::Disconnected(_) => JobError::Closed,
            })?;
        state.pending_service_updates += 1;
        self.service_authority.revoke_resource(&resource);
        drop(state);
        Ok(ServiceUpdateHandle {
            receiver,
            consumed: false,
        })
    }

    /// Validate a service route before native publication, without consuming any
    /// job/byte quota. The original grant already pins declaration and handler.
    pub fn check_service(&self, grant: &ServiceGrant) -> Result<(), JobError> {
        let authority = self
            .control
            .authority
            .as_ref()
            .ok_or(JobError::InvalidOptions)?;
        grant
            .validate_binding(&authority.binding)
            .map_err(|_| JobError::InvalidOptions)?;
        let state = self.control.lock();
        if state.phase != Phase::Running || self.control.revocation.is_revoked() {
            return Err(JobError::Closed);
        }
        authority
            .with_time(|now| {
                authority.binding.check_liveness(now)?;
                grant.check(now)
            })
            .map_err(|_| JobError::Closed)
    }
    /// Check a listener in this worker's original serialized clock domain.
    /// This neither claims the listener nor charges a job or byte reservation.
    pub fn check_listener(&self, grant: &ListenerGrant) -> Result<(), JobError> {
        let authority = self
            .control
            .authority
            .as_ref()
            .ok_or(JobError::InvalidOptions)?;
        grant
            .validate_binding(&authority.binding)
            .map_err(|_| JobError::InvalidOptions)?;
        let state = self.control.lock();
        if state.phase != Phase::Running || self.control.revocation.is_revoked() {
            return Err(JobError::Closed);
        }
        authority
            .with_time(|now| {
                authority.binding.check_liveness(now)?;
                grant.check(now)
            })
            .map_err(|_| JobError::Closed)
    }
    /// Submit a host-authenticated service invocation. This is the same bounded
    /// queue and actual managed instance; all guest IO still uses BrokerRouter.
    pub fn submit_service(
        &self,
        request: service::Request,
        grant: ServiceGrant,
        router: Box<dyn BrokerRouter>,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        let authority = self
            .control
            .authority
            .as_ref()
            .ok_or(JobError::InvalidOptions)?;
        grant
            .validate_job(&authority.binding, &request)
            .map_err(|_| JobError::InvalidOptions)?;
        self.submit_routed(
            request.bytes().to_vec(),
            JobRouter::Brokered(router),
            timeout,
            Some(Box::new(ServiceJob {
                request,
                grant,
                persistence: None,
                content: None,
            })),
        )
    }

    /// Same queue and live authority, with a durable single dispatch boundary.
    /// The host supplies a stable namespace and a bounded UTC clock. The key is
    /// scoped to the authenticated principal/service and is not authorization.
    #[allow(clippy::too_many_arguments)]
    pub fn submit_service_durable(
        &self,
        request: service::Request,
        grant: ServiceGrant,
        journal: ServiceJournal,
        key: &str,
        router: Box<dyn BrokerRouter>,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        self.submit_durable(request, grant, journal, key, None, Some(router), timeout)
    }

    /// Typed content access is only available on a durable service invocation.
    /// The effective content scope is part of its exact retained input.
    #[allow(clippy::too_many_arguments)]
    pub fn submit_service_content(
        &self,
        request: service::Request,
        grant: ServiceGrant,
        journal: ServiceJournal,
        key: &str,
        access: ServiceContentAccess,
        router: Box<dyn BrokerRouter>,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        self.submit_durable(
            request,
            grant,
            journal,
            key,
            Some(access),
            Some(router),
            timeout,
        )
    }

    /// Inspect a durable request without preparing, claiming, executing or
    /// reconciling it. The caller repeats the exact original invocation; the
    /// original principal/content scope and current grants must still match.
    /// Uses the original queue, Store, instance and shared budgets. No resource
    /// router can be provided, and a missing request stays missing.
    #[allow(clippy::too_many_arguments)]
    pub fn query_service_history(
        &self,
        request: service::Request,
        grant: ServiceGrant,
        journal: ServiceJournal,
        key: &str,
        access: Option<ServiceContentAccess>,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        self.submit_durable(request, grant, journal, key, access, None, timeout)
    }

    // A history query cannot carry an executable router. Derive both the
    // queue lane and the journal's read-only flag from that single choice.
    #[allow(clippy::too_many_arguments)]
    fn submit_durable(
        &self,
        request: service::Request,
        grant: ServiceGrant,
        journal: ServiceJournal,
        key: &str,
        access: Option<ServiceContentAccess>,
        router: Option<Box<dyn BrokerRouter>>,
        timeout: Duration,
    ) -> Result<JobHandle, JobError> {
        let authority = self
            .control
            .authority
            .as_ref()
            .ok_or(JobError::InvalidOptions)?;
        grant
            .validate_job(&authority.binding, &request)
            .map_err(|_| JobError::InvalidOptions)?;
        if let Some(access) = &access {
            access
                .validate_grant(&grant)
                .map_err(|_| JobError::InvalidOptions)?;
            access
                .validate_request(&request)
                .map_err(|_| JobError::InvalidOptions)?;
        }
        let expected =
            morrow_core::service_record::call_id(journal.policy(), key, request.invocation())
                .map_err(|_| JobError::InvalidOptions)?;
        if expected != request.call_id() {
            return Err(JobError::InvalidOptions);
        }
        let read_only = router.is_none();
        self.submit_routed(
            request.bytes().to_vec(),
            router.map_or(JobRouter::ReadOnly, JobRouter::Brokered),
            timeout,
            Some(Box::new(ServiceJob {
                request,
                grant,
                content: access,
                persistence: Some(ServicePersistence {
                    read_only,
                    journal,
                    key: key.into(),
                }),
            })),
        )
    }
    pub fn check_content_access(&self, access: &ServiceContentAccess) -> Result<(), JobError> {
        let authority = self
            .control
            .authority
            .as_ref()
            .ok_or(JobError::InvalidOptions)?;
        access
            .validate_binding(&authority.binding)
            .map_err(|_| JobError::InvalidOptions)?;
        authority
            .with_time(|now| {
                authority.binding.check_liveness(now)?;
                access.check_at(now)
            })
            .map_err(|_| JobError::Closed)
    }
}
