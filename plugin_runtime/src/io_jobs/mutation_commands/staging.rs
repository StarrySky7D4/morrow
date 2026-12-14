//! Prepare the durable intent and stage bounded content before execution.
use super::*;

impl MutationDispatch<'_> {
    pub(super) fn prepare(self, id: MutationSession, request: RequestRecord) -> DispatchResult {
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
        same_request(resource, &request)?;
        if request.request().content_length > MAX_MUTATION_CONTENT {
            return Err(file_target::Error::Limit);
        }
        resource
            .broker
            .validate_request_controlled(manager, host, instance, &request, &mut gate)?;
        let content_bytes = request.request().content_length;
        if content_bytes != 0 {
            if content_bytes > control.limits.max_job_bytes {
                return Err(file_target::Error::Limit);
            }
            control
                .charge(content_bytes, &[], None)
                .map_err(|_| file_target::Error::Limit)?;
            // The matching-history path may decode a previously
            // staged body. Reserve its size before entering Store,
            // then release the concurrent slot before preparation.
            let memory_job = gate.with(|now, cancelled| {
                if cancelled {
                    return Err(file_target::Error::CancelledBeforeDispatch);
                }
                Ok(binding.admit(
                    manager,
                    host,
                    instance,
                    request.request().disposition.capability(),
                    0,
                    content_bytes,
                    now,
                )?)
            })?;
            drop(memory_job);
        }
        // Bind before Store commit. A lost preparation reply can query
        // the exact original plan without guessing whether it committed.
        if resource.request.is_none() {
            resource.request = Some(request.clone());
        }
        let record = resource
            .broker
            .prepare_request_controlled(manager, host, instance, &request, &mut gate)?;
        Ok(MutationResponse::Prepared(record))
    }

    pub(super) fn stage_chunk(
        self,
        id: MutationSession,
        offset: u64,
        len: usize,
        capacity: usize,
        input: Option<Zeroizing<Vec<u8>>>,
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
        let bytes = input.ok_or(file_target::Error::InvalidSelection)?;
        if bytes.len() != len || bytes.capacity() != capacity || capacity > MAX_MUTATION_CHUNK {
            return Err(file_target::Error::Limit);
        }
        let total = resources.spool_capacity();
        let resource = resources.current(id)?;
        let plan = resource
            .request
            .as_ref()
            .ok_or(file_target::Error::Missing)?;
        let expected = plan.request().content_length;
        if !matches!(
            plan.request().disposition,
            Disposition::Create | Disposition::Replace
        ) || expected > MAX_MUTATION_CONTENT
            || resource.durable
            || resource.plan_cancelled
            || resource.commit_attempted
            || offset != resource.buffer.len() as u64
            || offset
                .checked_add(len as u64)
                .is_none_or(|end| end > expected)
        {
            return Err(file_target::Error::Mismatch);
        }
        resource
            .broker
            .validate_request_controlled(manager, host, instance, plan, &mut gate)?;
        if resource.buffer.capacity() == 0 && expected != 0 {
            let expected = usize::try_from(expected).map_err(|_| file_target::Error::Limit)?;
            if total
                .checked_add(expected)
                .is_none_or(|n| n > MAX_SPOOL_BYTES)
            {
                return Err(file_target::Error::Limit);
            }
            if expected as u64 > control.limits.max_job_bytes {
                return Err(file_target::Error::Limit);
            }
            control
                .charge(expected as u64, &[], None)
                .map_err(|_| file_target::Error::Limit)?;
            // Reserve original-instance bytes before allocating the full
            // expected resident spool. Core staging later charges its own
            // separate durable material cost.
            let _memory_job = gate.with(|now, cancelled| {
                if cancelled {
                    return Err(file_target::Error::CancelledBeforeDispatch);
                }
                Ok(binding.admit(
                    manager,
                    host,
                    instance,
                    plan.request().disposition.capability(),
                    0,
                    expected as u64,
                    now,
                )?)
            })?;
            resource
                .buffer
                .try_reserve_exact(expected)
                .map_err(|_| file_target::Error::Limit)?;
            if total
                .checked_add(resource.buffer.capacity())
                .is_none_or(|n| n > MAX_SPOOL_BYTES)
            {
                resource.buffer = Zeroizing::new(Vec::new());
                return Err(file_target::Error::Limit);
            }
        }
        resource.buffer.extend_from_slice(&bytes);
        gate.with(|now, cancelled| {
            binding.check(manager, host, instance, now)?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        Ok(MutationResponse::Staged {
            bytes: resource.buffer.len() as u64,
            durable: false,
        })
    }

    pub(super) fn commit(self, id: MutationSession) -> DispatchResult {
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
        if !matches!(
            plan.request().disposition,
            Disposition::Create | Disposition::Replace
        ) {
            return Err(file_target::Error::Mismatch);
        }
        if resource.durable {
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
                binding.check(manager, host, instance, now)?;
                Ok(())
            })?;
            return Ok(MutationResponse::Staged {
                bytes: plan.request().content_length,
                durable: true,
            });
        }
        if resource.commit_attempted {
            return Err(file_target::Error::OutcomeUnknown);
        }
        if resource.buffer.len() as u64 != plan.request().content_length {
            return Err(file_target::Error::Mismatch);
        }
        resource.commit_attempted = true;
        resource.broker.stage_content_controlled(
            manager,
            host,
            instance,
            plan,
            &resource.buffer,
            &mut gate,
        )?;
        resource.durable = true;
        resource.buffer = Zeroizing::new(Vec::new());
        Ok(MutationResponse::Staged {
            bytes: plan.request().content_length,
            durable: true,
        })
    }
}
