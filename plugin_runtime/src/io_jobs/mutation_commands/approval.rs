//! Issue a guest lease and authorize one exact, delivered execution plan.
use super::*;

impl MutationDispatch<'_> {
    pub(super) fn issue_guest(
        self,
        id: MutationSession,
        plan: &RequestRecord,
        guest_reference: [u8; 32],
    ) -> DispatchResult {
        let Self {
            manager,
            host,
            instance,
            binding,
            resources,
            mut gate,
        } = self;
        let control = gate.control;
        let source = gate.source;
        if id.worker != control.id
            || guest_reference == [0; 32]
            || resources.issued_references.contains(&guest_reference)
            || resources.issued_references.len() >= MAX_MUTATION_SESSIONS
        {
            return Err(file_target::Error::Limit);
        }
        let used_submissions = resources.submissions.len();
        let resource = resources.current(id)?;
        if resource.guest.is_some()
            || resource.request.is_some()
            || resource.plan_cancelled
            || guest_reference == resource.reference
        {
            return Err(file_target::Error::AlreadyDispatched);
        }
        if !resource
            .selection_status
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .delivered
        {
            return Err(file_target::Error::Busy);
        }
        if plan.request().content_length > MAX_MUTATION_CONTENT {
            return Err(file_target::Error::Limit);
        }
        gate.with(|now, cancelled| {
            binding.validate_renewal_manager(manager, manager.revision())?;
            binding.preflight_capability(
                manager,
                host,
                instance,
                resource.scope.disposition.capability(),
                now,
            )?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        let canonical = resource.broker.build_request_controlled(
            manager,
            host,
            instance,
            resource.reference,
            plan.request().operation_id.clone(),
            plan.request().content_length,
            plan.request().content_sha256,
            &mut gate,
        )?;
        same_request(resource, plan)?;
        if canonical.container() != plan.container() || canonical.request() != plan.request() {
            return Err(file_target::Error::Mismatch);
        }
        // A mutation-budget package promises a complete standard
        // recipe only when both current cumulative ledgers have a
        // conservative snapshot of room. This is no reservation:
        // every later admission still checks live authority,
        // cancellation, and exact available bytes.
        if let Some(budget) = binding.mutation_budget() {
            let estimate = MutationBudgetEstimate::for_plan(&canonical)
                .map_err(|_| file_target::Error::Limit)?;
            if used_submissions
                .checked_add(usize::from(estimate.submissions))
                .is_none_or(|n| n > MAX_GUEST_SUBMISSIONS)
                || estimate.max_admission_bytes > control.limits.max_job_bytes
                || estimate.max_admission_bytes > budget.max_job_bytes
            {
                return Err(file_target::Error::Limit);
            }
            let worker_used = control.lock().bytes;
            let (instance_used, instance_ceiling) = binding
                .mutation_budget_usage()
                .ok_or(file_target::Error::Admission(io_binding::Error::Denied))?;
            if worker_used
                .checked_add(estimate.worker_bytes)
                .is_none_or(|n| n > control.limits.max_total_bytes)
                || instance_used
                    .checked_add(estimate.instance_bytes)
                    .is_none_or(|n| n > instance_ceiling)
            {
                return Err(file_target::Error::Limit);
            }
        }
        if source.queued()?.lock().cancelled {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        let lease = MutationGuestLease {
            worker: id.worker,
            serial: id.serial,
            reference: guest_reference,
            plan_sha256: plan_sha256(&canonical),
            capability: canonical.request().disposition.capability(),
        };
        resource.guest = Some(GuestApproval {
            plan: canonical,
            lease,
            issue_status: Arc::clone(&source.queued()?.status),
            permit_status: None,
            permit_consumed: false,
        });
        resources.issued_references.insert(guest_reference);
        Ok(MutationResponse::GuestApproved(lease))
    }

    pub(super) fn authorize_guest_execution(
        self,
        id: MutationSession,
        plan_sha256: [u8; 32],
    ) -> DispatchResult {
        let Self {
            manager,
            host,
            instance,
            binding,
            resources,
            mut gate,
        } = self;
        let control = gate.control;
        let source = gate.source;
        let resource = resources.current(id)?;
        let guest = resource.guest.as_ref().ok_or(file_target::Error::Missing)?;
        if guest.lease.worker != id.worker
            || guest.lease.serial != id.serial
            || guest.lease.plan_sha256 != plan_sha256
        {
            return Err(file_target::Error::Mismatch);
        }
        if !guest
            .issue_status
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .delivered
        {
            return Err(file_target::Error::Busy);
        }
        if guest.permit_status.is_some() || guest.permit_consumed {
            return Err(file_target::Error::AlreadyDispatched);
        }
        let plan = resource
            .request
            .as_ref()
            .ok_or(file_target::Error::Missing)?;
        same_request(resource, plan)?;
        if resource.plan_cancelled
            || (plan.request().disposition.writes_content() && !resource.durable)
        {
            return Err(file_target::Error::Missing);
        }
        gate.with(|now, cancelled| {
            binding.validate_renewal_manager(manager, manager.revision())?;
            binding.preflight_capability(
                manager,
                host,
                instance,
                plan.request().disposition.capability(),
                now,
            )?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        resource
            .broker
            .validate_request_controlled(manager, host, instance, plan, &mut gate)?;
        let cost = plan
            .request()
            .content_length
            .checked_add(plan.container().len() as u64)
            .ok_or(file_target::Error::Limit)?;
        if cost > control.limits.max_job_bytes {
            return Err(file_target::Error::Limit);
        }
        control
            .charge(cost, &[], None)
            .map_err(|_| file_target::Error::Limit)?;
        let _read_job = gate.with(|now, cancelled| {
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(binding.admit(
                manager,
                host,
                instance,
                plan.request().disposition.capability(),
                0,
                cost,
                now,
            )?)
        })?;
        let command = plan.command()?;
        let record = host
            .store_local()
            .lookup_matching_io_intent(&command)?
            .ok_or(file_target::Error::Missing)?;
        if record.phase() != IntentPhase::Prepared {
            return Err(file_target::Error::AlreadyDispatched);
        }
        if plan.request().disposition.writes_content() {
            let mut rejected = None;
            let content = host
                .store_local()
                .file_mutation_content_local_authorized(
                    &plan.request().subject,
                    &plan.request().operation_id,
                    || {
                        gate.with(|now, cancelled| {
                            binding.check_liveness(now)?;
                            if cancelled {
                                return Err(file_target::Error::CancelledBeforeDispatch);
                            }
                            Ok(())
                        })
                        .map_err(|error| {
                            rejected = Some(error);
                            morrow_core::Error::Invalid("inactive guest content review")
                        })
                    },
                )
                .map_err(|error| rejected.unwrap_or(file_target::Error::Persistence(error)))?
                .ok_or(file_target::Error::Missing)?;
            if content.request_sha256() != command.request_sha256
                || content.content_sha256() != plan.request().content_sha256.unwrap_or([0; 32])
                || content.content().len() as u64 != plan.request().content_length
            {
                return Err(file_target::Error::Mismatch);
            }
        }
        gate.with(|now, cancelled| {
            binding.check(manager, host, instance, now)?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        if source.queued()?.lock().cancelled {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        let guest = resource.guest.as_mut().ok_or(file_target::Error::Missing)?;
        guest.permit_status = Some(Arc::clone(&source.queued()?.status));
        Ok(MutationResponse::GuestExecutionAuthorized(
            MutationGuestExecutionPermit { lease: guest.lease },
        ))
    }
}
