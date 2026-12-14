//! Read persistent plan history with bounded cursor pages and delivery checks.
use super::*;

#[allow(clippy::too_many_arguments)]
fn read_discovery_page(
    manager: &Manager,
    host: &HostRuntime,
    instance: &ManagedInstance,
    binding: &IoBinding,
    control: &Control,
    gate: &mut CommandControl<'_>,
    cursor: &mut FileMutationPlanCursor,
    subject: &str,
    disposition: Disposition,
    scan_limit: u16,
) -> Result<MutationResponse, file_target::Error> {
    if !(1..=MAX_FILE_MUTATION_PLAN_SCAN_LIMIT).contains(&scan_limit) {
        return Err(file_target::Error::Limit);
    }
    let capability = disposition.capability();
    gate.with(|now, cancelled| {
        binding.validate_renewal_manager(manager, manager.revision())?;
        binding.preflight_capability(manager, host, instance, capability, now)?;
        if cancelled {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        Ok(())
    })?;
    // Include the bounded keyset lookahead in this conservative reservation.
    let cost = (u64::from(scan_limit) + 1)
        .checked_mul(MAX_FILE_MUTATION_PLAN_READ_BYTES_PER_CANDIDATE as u64)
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
        Ok(admit_history_read(
            binding, manager, host, instance, capability, cost, now,
        )?)
    })?;
    let mut rejection = None;
    let page = host
        .store_local()
        .read_file_mutation_plan_page(cursor, scan_limit, || {
            gate.with(|now, cancelled| {
                binding.validate_renewal_manager(manager, manager.revision())?;
                binding.check(manager, host, instance, now)?;
                if cancelled {
                    return Err(file_target::Error::CancelledBeforeDispatch);
                }
                Ok(())
            })
            .map_err(|error| {
                rejection = Some(error);
                morrow_core::Error::Invalid("inactive mutation discovery")
            })
        })
        .map_err(|error| rejection.unwrap_or(file_target::Error::Persistence(error)))?;
    if page.scanned > u32::from(scan_limit)
        || page.plans.len() > usize::from(scan_limit)
        || page.plans.iter().any(|plan| {
            let request = plan.request();
            request.subject != subject
                || request.package_sha256 != instance.package().package().digest()
                || request.disposition != disposition
        })
    {
        return Err(file_target::Error::Mismatch);
    }
    gate.with(|now, cancelled| {
        binding.validate_renewal_manager(manager, manager.revision())?;
        binding.check(manager, host, instance, now)?;
        if cancelled {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        Ok(())
    })?;
    Ok(MutationResponse::Plans {
        plans: page.plans,
        scanned: page.scanned,
        done: page.done,
        checkpoint: page.checkpoint,
    })
}

impl MutationDispatch<'_> {
    pub(super) fn open_discovery(
        self,
        id: MutationDiscoverySession,
        subject: String,
        disposition: Disposition,
        scan_limit: u16,
        checkpoint: Option<FileMutationPlanCheckpoint>,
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
        if id.worker != control.id || resources.discovery.is_some() {
            return Err(file_target::Error::Limit);
        }
        let package_sha256 = instance.package().package().digest();
        gate.with(|now, cancelled| {
            binding.validate_renewal_manager(manager, manager.revision())?;
            binding.preflight_capability(manager, host, instance, disposition.capability(), now)?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        // Core open holds no SQL snapshot. The first actual read is
        // charged and admitted by read_discovery_page before SQL.
        let mut cursor = match checkpoint {
            Some(checkpoint) => host.store_local().resume_file_mutation_plan_cursor(
                &checkpoint,
                &subject,
                package_sha256,
                disposition,
            )?,
            None => host.store_local().open_file_mutation_plan_cursor(
                &subject,
                package_sha256,
                disposition,
            )?,
        };
        let page = read_discovery_page(
            manager,
            host,
            instance,
            binding,
            control,
            &mut gate,
            &mut cursor,
            &subject,
            disposition,
            scan_limit,
        )?;
        if source.queued()?.lock().cancelled {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        resources.discovery = Some(DiscoveryResource {
            id,
            cursor,
            subject,
            disposition,
            package_sha256,
            page_status: Arc::clone(&source.queued()?.status),
        });
        Ok(page)
    }

    pub(super) fn next_discovery(
        self,
        id: MutationDiscoverySession,
        scan_limit: u16,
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
        let resource = resources
            .discovery
            .as_mut()
            .filter(|resource| resource.id == id)
            .ok_or(file_target::Error::Missing)?;
        let prior = resource
            .page_status
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        if !prior.delivered {
            return Err(file_target::Error::Busy);
        }
        drop(prior);
        if resource.package_sha256 != instance.package().package().digest() {
            resources.discovery = None;
            return Err(file_target::Error::Mismatch);
        }
        let result = read_discovery_page(
            manager,
            host,
            instance,
            binding,
            control,
            &mut gate,
            &mut resource.cursor,
            &resource.subject,
            resource.disposition,
            scan_limit,
        );
        match result {
            Ok(page) if !source.queued()?.lock().cancelled => {
                resource.page_status = Arc::clone(&source.queued()?.status);
                Ok(page)
            }
            Ok(_) => {
                resources.discovery = None;
                Err(file_target::Error::CancelledBeforeDispatch)
            }
            Err(error) => {
                resources.discovery = None;
                Err(error)
            }
        }
    }

    pub(super) fn close_discovery(self, id: MutationDiscoverySession) -> DispatchResult {
        let Self { resources, .. } = self;
        if resources
            .discovery
            .as_ref()
            .is_none_or(|resource| resource.id != id)
        {
            return Err(file_target::Error::Missing);
        }
        resources.discovery = None;
        Ok(MutationResponse::Released)
    }
}
