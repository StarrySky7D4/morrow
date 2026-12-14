//! Reconcile persistent evidence and refresh the original selection after a query.
use super::*;

impl MutationDispatch<'_> {
    pub(super) fn reconcile(self, request: &RequestRecord) -> DispatchResult {
        let Self {
            manager,
            host,
            instance,
            binding,
            mut gate,
            ..
        } = self;
        let control = gate.control;
        // The request has no package ID or registry revision field.
        // Its digest must identify this instance's package, and the
        // existing binding must still be approved at the manager's
        // current registry revision when this command runs.
        if request.request().package_sha256 != instance.package().package().digest() {
            return Err(file_target::Error::Mismatch);
        }
        gate.with(|now, cancelled| {
            binding.validate_renewal_manager(manager, manager.revision())?;
            binding.preflight_capability(
                manager,
                host,
                instance,
                request.request().disposition.capability(),
                now,
            )?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        // Matching-history verification can decode the original
        // staged body, request material, and response. Bound and
        // charge their combined size before entering Store.
        if request.request().content_length > MAX_MUTATION_CONTENT {
            return Err(file_target::Error::Limit);
        }
        if binding
            .mutation_history_content_ceiling()
            .is_some_and(|limit| request.request().content_length > limit)
        {
            return Err(file_target::Error::Limit);
        }
        let cost = request
            .request()
            .content_length
            .checked_add(request.container().len() as u64)
            .and_then(|n| n.checked_add(morrow_core::file_mutation::MAX_RESPONSE_BYTES))
            .ok_or(file_target::Error::Limit)?;
        if cost > control.limits.max_job_bytes {
            return Err(file_target::Error::Limit);
        }
        control
            .charge(cost, &[], None)
            .map_err(|_| file_target::Error::Limit)?;
        let read_job = gate.with(|now, cancelled| {
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(admit_history_read(
                binding,
                manager,
                host,
                instance,
                request.request().disposition.capability(),
                cost,
                now,
            )?)
        })?;
        let command = request.command()?;
        let record = host.store_local().lookup_matching_io_intent(&command)?;
        drop(read_job);
        let outcome = if let Some(observed) = record
            .as_ref()
            .filter(|r| r.phase() == IntentPhase::Observed)
        {
            // io_material verifies the full history again, including
            // the protected content. Charge this second read too.
            control
                .charge(cost, &[], None)
                .map_err(|_| file_target::Error::Limit)?;
            let _material_job = gate.with(|now, cancelled| {
                if cancelled {
                    return Err(file_target::Error::CancelledBeforeDispatch);
                }
                Ok(admit_history_read(
                    binding,
                    manager,
                    host,
                    instance,
                    request.request().disposition.capability(),
                    cost,
                    now,
                )?)
            })?;
            let material = host
                .store_local()
                .io_material(
                    &request.request().subject,
                    &request.request().operation_id,
                    Kind::Response,
                )?
                .ok_or(file_target::Error::Missing)?;
            if material.digest().as_slice() != observed.data().observation_sha256 {
                return Err(file_target::Error::Mismatch);
            }
            Some(match request.request().disposition {
                Disposition::Create => {
                    MutationOutcome::Created(CreateOutcome::decode(material.payload())?)
                }
                Disposition::Replace => {
                    MutationOutcome::Replaced(ReplaceOutcome::decode(material.payload())?)
                }
                Disposition::Rename => {
                    MutationOutcome::Renamed(RenameOutcome::decode(material.payload())?)
                }
                Disposition::Delete => {
                    MutationOutcome::Deleted(DeleteOutcome::decode(material.payload())?)
                }
            })
        } else {
            None
        };
        gate.with(|now, cancelled| {
            binding.validate_renewal_manager(manager, manager.revision())?;
            binding.check(manager, host, instance, now)?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        Ok(MutationResponse::Reconciled {
            record,
            outcome: outcome.map(Box::new),
        })
    }

    pub(super) fn query(self, id: MutationSession) -> DispatchResult {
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
        let Some(plan) = resource.request.as_ref() else {
            gate.with(|now, cancelled| {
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
            gate.with(|now, cancelled| {
                binding.check(manager, host, instance, now)?;
                if cancelled {
                    return Err(file_target::Error::CancelledBeforeDispatch);
                }
                Ok(())
            })?;
            return Ok(MutationResponse::History {
                record: None,
                staged_bytes: 0,
                durable_content: false,
            });
        };
        // The target can already be consumed. Use original live binding,
        // never the old selection reference as fresh effect authority.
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
        let content_bytes = plan.request().content_length;
        if content_bytes > control.limits.max_job_bytes {
            return Err(file_target::Error::Limit);
        }
        let _read_job = if content_bytes == 0 {
            None
        } else {
            control
                .charge(content_bytes, &[], None)
                .map_err(|_| file_target::Error::Limit)?;
            Some(gate.with(|now, cancelled| {
                if cancelled {
                    return Err(file_target::Error::CancelledBeforeDispatch);
                }
                Ok(binding.admit(
                    manager,
                    host,
                    instance,
                    plan.request().disposition.capability(),
                    0,
                    content_bytes,
                    now,
                )?)
            })?)
        };
        // lookup_io_intent validates the full history and may read the
        // staged body, so both host and instance admission precede it.
        let command = plan.command()?;
        let record = host.store_local().lookup_matching_io_intent(&command)?;
        // Unknown/Observed already ran require_for_dispatch within
        // matching-history verification, binding exact content and
        // receipt. Only Prepared/Cancelled can have optional staged
        // bytes, so read those once. Delete has no staged content.
        let terminal_content = plan.request().disposition.writes_content()
            && record.as_ref().is_some_and(|record| {
                matches!(
                    record.phase(),
                    morrow_core::io_intent::Phase::OutcomeUnknown
                        | morrow_core::io_intent::Phase::Observed
                )
            });
        let content =
            if !plan.request().disposition.writes_content() || terminal_content || record.is_none()
            {
                None
            } else {
                let mut rejected = None;
                host.store_local()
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
                                morrow_core::Error::Invalid("inactive file mutation history")
                            })
                        },
                    )
                    .map_err(|error| rejected.unwrap_or(file_target::Error::Persistence(error)))?
            };
        if let Some(value) = &content
            && (record.is_none()
                || value.request_sha256() != command.request_sha256
                || value.content_sha256() != plan.request().content_sha256.unwrap_or([0; 32])
                || value.content().len() as u64 != plan.request().content_length)
        {
            return Err(file_target::Error::Mismatch);
        }
        gate.with(|now, cancelled| {
            binding.check(manager, host, instance, now)?;
            if cancelled {
                return Err(file_target::Error::CancelledBeforeDispatch);
            }
            Ok(())
        })?;
        if record.as_ref().is_some_and(|record| {
            record.phase() == morrow_core::io_intent::Phase::CancelledBeforeDispatch
        }) {
            resource.plan_cancelled = true;
            resource.buffer = Zeroizing::new(Vec::new());
        }
        let durable_content = terminal_content || content.is_some();
        if durable_content {
            resource.durable = true;
            resource.buffer = Zeroizing::new(Vec::new());
        } else {
            resource.durable = false;
        }
        if !durable_content
            && record
                .as_ref()
                .is_some_and(|record| record.phase() == morrow_core::io_intent::Phase::Prepared)
        {
            // A deliberate query found no committed content while the
            // exact plan is still Prepared. An explicit later commit may
            // retry the same retained buffer; never resend automatically.
            resource.commit_attempted = false;
        }
        let staged_bytes = if terminal_content {
            plan.request().content_length
        } else {
            content
                .as_ref()
                .map_or(resource.buffer.len() as u64, |value| {
                    value.content().len() as u64
                })
        };
        Ok(MutationResponse::History {
            record,
            staged_bytes,
            durable_content,
        })
    }
}
