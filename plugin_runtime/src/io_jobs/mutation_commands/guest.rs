//! Correlate guest submissions and retain bounded exact replies for later retrieval.
use super::*;

/// Called synchronously at a paused mutation import on the original owner.
/// The typed callback is installed only by managed mutation-job admission.
#[allow(clippy::too_many_arguments)]
pub(in crate::io_jobs::owner_commands) fn dispatch_guest<O: ManagedHostOwner>(
    owner: &mut dyn std::any::Any,
    instance: Option<&ManagedInstance>,
    control: &Control,
    resources: &mut Resources,
    cancel: &Cancellation,
    deadline: std::time::Instant,
    mode: MutationGuestJobMode,
    request: &guest_wire::Request,
) -> Result<guest_wire::Response, file_target::Error> {
    if control.mutation_history {
        return Err(file_target::Error::Admission(io_binding::Error::Denied));
    }
    let owner = owner
        .downcast_mut::<O>()
        .ok_or(file_target::Error::InvalidSelection)?;
    let instance = instance.ok_or(file_target::Error::InvalidSelection)?;
    let lease = mode.lease();
    if lease.worker != control.id
        || request.reference != lease.reference
        || request.operation_id.is_empty()
    {
        return Err(file_target::Error::Mismatch);
    }
    let semantic = {
        let mut normalized = request.clone();
        normalized.call_id = 1;
        Sha256::digest(normalized.encode()?).into()
    };
    if let Some((old_semantic, original_deadline, saved)) =
        resources.submissions.get(&request.submission)
    {
        if *old_semantic != semantic {
            return Err(file_target::Error::Mismatch);
        }
        if std::time::Instant::now() > *original_deadline {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        if !mode.permits(&request.action) {
            return Err(file_target::Error::InvalidSelection);
        }
        // Cached receipts are still subject to current worker, package and
        // registry authority. Release is the only retrievable receipt after
        // its selected resource is removed.
        let authority = control
            .authority
            .as_ref()
            .ok_or(file_target::Error::Admission(io_binding::Error::Denied))?;
        if control.fault(cancel).is_some() {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        owner
            .with_managed_runtime(|manager, host| {
                if host.binding() != control.host {
                    return Err(file_target::Error::Mismatch);
                }
                authority
                    .with_time(|now| {
                        authority
                            .binding
                            .validate_renewal_manager(manager, manager.revision())?;
                        authority.binding.preflight_capability(
                            manager,
                            host,
                            instance,
                            lease.capability,
                            now,
                        )?;
                        Ok(())
                    })
                    .map_err(file_target::Error::Admission)
            })
            .ok_or(file_target::Error::InvalidSelection)??;
        if let Some(resource) = resources.selections.get(&lease.serial) {
            let guest = resource.guest.as_ref().ok_or(file_target::Error::Missing)?;
            if guest.lease != lease
                || !guest
                    .issue_status
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .delivered
                || matches!(mode, MutationGuestJobMode::Execute(_))
                    && !guest.permit_status.as_ref().is_some_and(|status| {
                        status.lock().unwrap_or_else(|e| e.into_inner()).delivered
                    })
            {
                return Err(file_target::Error::Missing);
            }
        } else if !matches!(request.action, guest_wire::Action::Release)
            || !resources.issued_references.contains(&lease.reference)
            || saved
                .as_ref()
                .is_none_or(|reply| reply.kind != guest_wire::Kind::Release)
        {
            return Err(file_target::Error::Missing);
        }
        let mut response = saved.clone().ok_or(file_target::Error::AlreadyDispatched)?;
        response.call_id = request.call_id;
        return Ok(response);
    }
    if resources.submissions.len() >= MAX_GUEST_SUBMISSIONS {
        return Err(file_target::Error::Limit);
    }
    let resource = resources
        .selections
        .get(&lease.serial)
        .ok_or(file_target::Error::Missing)?;
    let guest = resource.guest.as_ref().ok_or(file_target::Error::Missing)?;
    if guest.lease != lease
        || !guest
            .issue_status
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .delivered
        || matches!(mode, MutationGuestJobMode::Execute(_))
            && !guest
                .permit_status
                .as_ref()
                .is_some_and(|status| status.lock().unwrap_or_else(|e| e.into_inner()).delivered)
        || guest.plan.request().operation_id != request.operation_id
        || plan_sha256(&guest.plan) != lease.plan_sha256
        || resource.plan_cancelled
            && !matches!(
                request.action,
                guest_wire::Action::Query | guest_wire::Action::Release
            )
    {
        return Err(file_target::Error::Mismatch);
    }
    if !mode.permits(&request.action) {
        return Err(file_target::Error::InvalidSelection);
    }
    let plan = guest.plan.clone();
    let id = MutationSession {
        worker: lease.worker,
        serial: lease.serial,
    };
    let (command, bytes) = match &request.action {
        guest_wire::Action::Create {
            content_length,
            content_sha256,
        } if plan.request().disposition == Disposition::Create
            && plan.request().content_length == *content_length
            && plan.request().content_sha256 == Some(*content_sha256) =>
        {
            (
                Request::Prepare {
                    id,
                    request: plan.clone(),
                },
                None,
            )
        }
        guest_wire::Action::Replace {
            content_length,
            content_sha256,
        } if plan.request().disposition == Disposition::Replace
            && plan.request().content_length == *content_length
            && plan.request().content_sha256 == Some(*content_sha256) =>
        {
            (
                Request::Prepare {
                    id,
                    request: plan.clone(),
                },
                None,
            )
        }
        guest_wire::Action::Rename { destination }
            if plan.request().disposition == Disposition::Rename
                && plan
                    .request()
                    .target
                    .relative_path
                    .as_ref()
                    .is_some_and(|p| p.as_str() == destination) =>
        {
            (
                Request::Prepare {
                    id,
                    request: plan.clone(),
                },
                None,
            )
        }
        guest_wire::Action::Delete if plan.request().disposition == Disposition::Delete => (
            Request::Prepare {
                id,
                request: plan.clone(),
            },
            None,
        ),
        guest_wire::Action::Chunk { offset, bytes }
            if plan.request().disposition.writes_content() =>
        {
            (
                Request::Chunk {
                    id,
                    offset: *offset,
                    len: bytes.len(),
                    capacity: bytes.len(),
                },
                Some(Zeroizing::new(bytes.clone())),
            )
        }
        guest_wire::Action::Commit if plan.request().disposition.writes_content() => {
            (Request::Commit { id }, None)
        }
        guest_wire::Action::Execute => (Request::Execute { id }, None),
        guest_wire::Action::Query => (Request::Query { id }, None),
        guest_wire::Action::CancelPlan => (Request::CancelPlan { id }, None),
        guest_wire::Action::Release => (Request::Release { id }, None),
        _ => return Err(file_target::Error::Mismatch),
    };
    resources
        .submissions
        .insert(request.submission, (semantic, deadline, None));
    let result = dispatch_with_source(
        owner,
        Some(instance),
        control,
        DispatchSource::Guest(cancel),
        resources,
        command,
        bytes,
    );
    let mut response = guest_wire::Response::for_request(
        request,
        guest_wire::Status::Completed,
        guest_wire::Phase::None,
        guest_wire::Effect::Unspecified,
    );
    match result {
        Ok(MutationResponse::Prepared(_)) => response.phase = guest_wire::Phase::Prepared,
        Ok(MutationResponse::Staged { bytes, durable }) => {
            response.phase = guest_wire::Phase::Prepared;
            response.staged_bytes = bytes;
            response.durable_content = durable;
        }
        Ok(MutationResponse::Created(outcome)) => {
            response.phase = guest_wire::Phase::Observed;
            response.effect = match outcome.result() {
                morrow_core::file_effect::CreateResult::Created => guest_wire::Effect::OsSucceeded,
                morrow_core::file_effect::CreateResult::OsRejected { .. } => {
                    guest_wire::Effect::OsRejected
                }
            };
            response.staged_bytes = plan.request().content_length;
            response.durable_content = true;
        }
        Ok(MutationResponse::Replaced(outcome)) => {
            response.phase = guest_wire::Phase::Observed;
            response.effect = match outcome.result() {
                morrow_core::file_effect::ReplaceResult::Replaced => {
                    guest_wire::Effect::OsSucceeded
                }
                morrow_core::file_effect::ReplaceResult::OsRejected { .. } => {
                    guest_wire::Effect::OsRejected
                }
            };
            response.staged_bytes = plan.request().content_length;
            response.durable_content = true;
        }
        Ok(MutationResponse::Renamed(outcome)) => {
            response.phase = guest_wire::Phase::Observed;
            response.effect = match outcome.result() {
                morrow_core::file_effect::RenameResult::Renamed => guest_wire::Effect::OsSucceeded,
                morrow_core::file_effect::RenameResult::OsRejected { .. } => {
                    guest_wire::Effect::OsRejected
                }
            };
        }
        Ok(MutationResponse::Deleted(outcome)) => {
            response.phase = guest_wire::Phase::Observed;
            response.effect = match outcome.result() {
                morrow_core::file_effect::DeleteResult::Deleted => guest_wire::Effect::OsSucceeded,
                morrow_core::file_effect::DeleteResult::OsRejected { .. } => {
                    guest_wire::Effect::OsRejected
                }
            };
        }
        Ok(MutationResponse::PlanCancelled(_)) => {
            response.phase = guest_wire::Phase::CancelledBeforeDispatch;
        }
        Ok(MutationResponse::History {
            record,
            staged_bytes,
            durable_content,
        }) => {
            response.phase = match record.as_ref().map(Record::phase) {
                None => guest_wire::Phase::Absent,
                Some(IntentPhase::Prepared) => guest_wire::Phase::Prepared,
                Some(IntentPhase::OutcomeUnknown) => guest_wire::Phase::OutcomeUnknown,
                Some(IntentPhase::Observed) => guest_wire::Phase::Observed,
                Some(IntentPhase::CancelledBeforeDispatch) => {
                    guest_wire::Phase::CancelledBeforeDispatch
                }
                Some(IntentPhase::InvalidPhase) => return Err(file_target::Error::Mismatch),
            };
            if matches!(
                response.phase,
                guest_wire::Phase::Prepared | guest_wire::Phase::OutcomeUnknown
            ) {
                response.staged_bytes = staged_bytes;
                response.durable_content = durable_content;
            }
            if response.phase == guest_wire::Phase::Observed {
                let reconciled = dispatch_with_source(
                    owner,
                    Some(instance),
                    control,
                    DispatchSource::Guest(cancel),
                    resources,
                    Request::Reconcile {
                        request: plan.clone(),
                    },
                    None,
                )?;
                response.effect = match reconciled {
                    MutationResponse::Reconciled {
                        outcome: Some(outcome),
                        ..
                    } => match *outcome {
                        MutationOutcome::Created(value) => match value.result() {
                            morrow_core::file_effect::CreateResult::Created => {
                                guest_wire::Effect::OsSucceeded
                            }
                            morrow_core::file_effect::CreateResult::OsRejected { .. } => {
                                guest_wire::Effect::OsRejected
                            }
                        },
                        MutationOutcome::Renamed(value) => match value.result() {
                            morrow_core::file_effect::RenameResult::Renamed => {
                                guest_wire::Effect::OsSucceeded
                            }
                            morrow_core::file_effect::RenameResult::OsRejected { .. } => {
                                guest_wire::Effect::OsRejected
                            }
                        },
                        MutationOutcome::Deleted(value) => match value.result() {
                            morrow_core::file_effect::DeleteResult::Deleted => {
                                guest_wire::Effect::OsSucceeded
                            }
                            morrow_core::file_effect::DeleteResult::OsRejected { .. } => {
                                guest_wire::Effect::OsRejected
                            }
                        },
                        MutationOutcome::Replaced(value) => match value.result() {
                            morrow_core::file_effect::ReplaceResult::Replaced => {
                                guest_wire::Effect::OsSucceeded
                            }
                            morrow_core::file_effect::ReplaceResult::OsRejected { .. } => {
                                guest_wire::Effect::OsRejected
                            }
                        },
                    },
                    _ => return Err(file_target::Error::Missing),
                };
            }
        }
        Ok(MutationResponse::Released) => {}
        Ok(_) => return Err(file_target::Error::InvalidSelection),
        Err(error) => {
            if matches!(
                error,
                file_target::Error::CommittedButDeliveryDenied(_)
                    | file_target::Error::CommittedButDeliveryCancelled
            ) && !matches!(request.action, guest_wire::Action::Execute)
            {
                // Preparation or content commit may be durable, while this
                // wire kind cannot encode OutcomeUnknown. Preserve transport
                // uncertainty and require an explicit history query.
                return Err(error);
            }
            response.status = match error {
                file_target::Error::OutcomeUnknown | file_target::Error::AlreadyDispatched
                    if matches!(
                        request.action,
                        guest_wire::Action::Execute | guest_wire::Action::Query
                    ) =>
                {
                    guest_wire::Status::OutcomeUnknown
                }
                file_target::Error::CommittedButDeliveryDenied(_)
                | file_target::Error::CommittedButDeliveryCancelled
                    if matches!(request.action, guest_wire::Action::Execute) =>
                {
                    guest_wire::Status::OutcomeUnknown
                }
                file_target::Error::Admission(_) => guest_wire::Status::Revoked,
                file_target::Error::CancelledBeforeDispatch => guest_wire::Status::Cancelled,
                file_target::Error::Limit => guest_wire::Status::Quota,
                file_target::Error::Missing => guest_wire::Status::NotFound,
                file_target::Error::Mismatch
                | file_target::Error::Changed
                | file_target::Error::AlreadyDispatched => guest_wire::Status::Conflict,
                file_target::Error::UnsupportedConditionalReplacement => {
                    guest_wire::Status::Unsupported
                }
                _ => guest_wire::Status::Failed,
            };
            response.phase = if response.status == guest_wire::Status::OutcomeUnknown {
                guest_wire::Phase::OutcomeUnknown
            } else {
                guest_wire::Phase::None
            };
        }
    }
    response.validate(request)?;
    resources.submissions.insert(
        request.submission,
        (semantic, deadline, Some(response.clone())),
    );
    Ok(response)
}
