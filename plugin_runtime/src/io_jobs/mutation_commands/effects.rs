//! Apply or cancel a prepared operation on the original owner.
use super::*;

impl MutationDispatch<'_> {
    pub(super) fn execute(self, id: MutationSession) -> DispatchResult {
        let Self {
            manager,
            host,
            instance,
            binding,
            resources,
            mut gate,
        } = self;
        let resource = resources.current(id)?;
        if resource.plan_cancelled {
            return Err(file_target::Error::Persistence(
                morrow_core::Error::RevisionConflict,
            ));
        }
        let plan = resource
            .request
            .as_ref()
            .ok_or(file_target::Error::Missing)?;
        if let Some(guest) = resource.guest.as_ref() {
            if guest.lease.worker != id.worker
                || guest.lease.serial != id.serial
                || guest.lease.plan_sha256 != plan_sha256(plan)
                || guest.plan.container() != plan.container()
                || guest.plan.request() != plan.request()
            {
                return Err(file_target::Error::Mismatch);
            }
            if guest.permit_consumed {
                return Err(file_target::Error::AlreadyDispatched);
            }
            if !guest
                .issue_status
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .delivered
                || !guest.permit_status.as_ref().is_some_and(|status| {
                    status.lock().unwrap_or_else(|e| e.into_inner()).delivered
                })
            {
                return Err(file_target::Error::Busy);
            }
            if plan.request().disposition.writes_content() && !resource.durable {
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
            // One-way before Core's claim/OS boundary. A lost reply
            // or failed effect cannot manufacture a second permit.
            resource
                .guest
                .as_mut()
                .ok_or(file_target::Error::Missing)?
                .permit_consumed = true;
        }
        match plan.request().disposition {
            Disposition::Create => {
                if !resource.durable {
                    return Err(file_target::Error::Missing);
                }
                resource
                    .broker
                    .create_controlled(manager, host, instance, plan, &mut gate)
                    .map(MutationResponse::Created)
            }
            Disposition::Delete => resource
                .broker
                .delete_controlled(manager, host, instance, plan, &mut gate)
                .map(MutationResponse::Deleted),
            Disposition::Rename => resource
                .broker
                .rename_controlled(manager, host, instance, plan, &mut gate)
                .map(MutationResponse::Renamed),
            Disposition::Replace => resource
                .broker
                .replace_controlled(manager, host, instance, plan, &mut gate)
                .map(MutationResponse::Replaced),
        }
    }

    pub(super) fn cancel_plan(self, id: MutationSession) -> DispatchResult {
        let Self {
            manager,
            host,
            instance,
            binding,
            resources,
            mut gate,
        } = self;
        let control = gate.control;
        let resource = resources.current(id)?;
        let plan = resource
            .request
            .as_ref()
            .ok_or(file_target::Error::Missing)?;
        // History remains queryable after a spent target. Never use
        // its old handle/reference as renewed effect authority.
        gate.with(|now, cancelled| {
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
        // Lookup and append each verify history. Admit them as
        // sequential jobs, charging both reads without doubling the
        // per-job limit or retaining two concurrent job leases.
        let cost = plan.request().content_length;
        if cost > control.limits.max_job_bytes {
            return Err(file_target::Error::Limit);
        }
        let mut admit_read = || {
            control
                .charge(cost, &[], None)
                .map_err(|_| file_target::Error::Limit)?;
            gate.with(|now, cancelled| {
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
            })
        };
        let read_job = admit_read()?;
        let command = plan.command()?;
        let latest = host
            .store_local()
            .lookup_matching_io_intent(&command)?
            .ok_or(file_target::Error::Missing)?;
        let candidate = match latest.phase() {
            morrow_core::io_intent::Phase::Prepared => latest.propose_cancel_before_dispatch()?,
            morrow_core::io_intent::Phase::CancelledBeforeDispatch => latest,
            _ => return Err(file_target::Error::AlreadyDispatched),
        };
        drop(read_job);
        let _append_job = admit_read()?;
        let mut rejected = None;
        let stored = host
            .store_local_mut()
            .append_io_intent_local_authorized(&candidate, || {
                gate.with(|now, cancelled| {
                    binding.check_liveness(now)?;
                    if cancelled {
                        return Err(file_target::Error::CancelledBeforeDispatch);
                    }
                    Ok(())
                })
                .map_err(|error| {
                    rejected = Some(error);
                    morrow_core::Error::Invalid("inactive mutation plan cancellation")
                })
            })
            .map_err(|error| rejected.unwrap_or(file_target::Error::Persistence(error)))?;
        resource.plan_cancelled = true;
        resource.buffer = Zeroizing::new(Vec::new());
        // Durable history and staged evidence are retained. Only the
        // uncommitted spool is discarded; no filesystem effect runs.
        gate.with(|now, cancelled| {
            binding
                .check(manager, host, instance, now)
                .map_err(file_target::Error::CommittedButDeliveryDenied)?;
            if cancelled {
                return Err(file_target::Error::CommittedButDeliveryCancelled);
            }
            Ok(())
        })?;
        Ok(MutationResponse::PlanCancelled(stored))
    }
}
