//! Retain the selected native target only after the owner accepts the command.
use super::*;

impl Resources {
    fn retain_selection(
        &mut self,
        source: DispatchSource<'_>,
        id: MutationSession,
        broker: TargetBroker,
        scope: SelectionScope,
        reference: [u8; 32],
        expected_identity: Option<[u8; 32]>,
    ) -> DispatchResult {
        if source.queued()?.lock().cancelled {
            return Err(file_target::Error::CancelledBeforeDispatch);
        }
        self.selections.insert(
            id.serial,
            Resource {
                broker,
                reference,
                scope,
                selection_status: Arc::clone(&source.queued()?.status),
                request: None,
                buffer: Zeroizing::new(Vec::new()),
                durable: false,
                commit_attempted: false,
                plan_cancelled: false,
                guest: None,
            },
        );

        Ok(MutationResponse::Selected {
            reference,
            expected_identity,
        })
    }
}

impl MutationDispatch<'_> {
    pub(super) fn select_existing(
        self,
        id: MutationSession,
        path: PathBuf,
        destination: Option<RelativeFilePath>,
        scope: SelectionScope,
        secret: [u8; 32],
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
        if id.worker != control.id || resources.selections.len() >= MAX_MUTATION_SESSIONS {
            return Err(file_target::Error::Limit);
        }
        let mut broker = TargetBroker::new(secret)?;
        let selected = match destination {
            Some(name) => broker.select_rename_controlled(
                manager,
                host,
                instance,
                binding,
                &path,
                &name,
                scope.clone(),
                &mut gate,
            )?,
            None => broker.select_existing_controlled(
                manager,
                host,
                instance,
                binding,
                &path,
                scope.clone(),
                &mut gate,
            )?,
        };
        resources.retain_selection(
            source,
            id,
            broker,
            scope,
            selected.reference,
            Some(selected.expected_identity),
        )
    }

    pub(super) fn select_create(
        self,
        id: MutationSession,
        root: PathBuf,
        relative: RelativeFilePath,
        scope: SelectionScope,
        secret: [u8; 32],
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
        if id.worker != control.id || resources.selections.len() >= MAX_MUTATION_SESSIONS {
            return Err(file_target::Error::Limit);
        }
        let mut broker = TargetBroker::new(secret)?;
        let selected = broker.select_create_controlled(
            manager,
            host,
            instance,
            binding,
            &root,
            &relative,
            scope.clone(),
            &mut gate,
        )?;
        resources.retain_selection(source, id, broker, scope, selected.reference, None)
    }

    pub(super) fn build_plan(
        self,
        id: MutationSession,
        operation_id: String,
        content_length: u64,
        content_sha256: Option<[u8; 32]>,
    ) -> DispatchResult {
        let Self {
            manager,
            host,
            instance,
            resources,
            mut gate,
            ..
        } = self;
        let resource = resources.current(id)?;
        if resource.plan_cancelled {
            return Err(file_target::Error::Persistence(
                morrow_core::Error::RevisionConflict,
            ));
        }
        let plan = resource.broker.build_request_controlled(
            manager,
            host,
            instance,
            resource.reference,
            operation_id,
            content_length,
            content_sha256,
            &mut gate,
        )?;
        same_request(resource, &plan)?;
        Ok(MutationResponse::Planned(plan))
    }

    pub(super) fn release(self, id: MutationSession) -> DispatchResult {
        let Self {
            manager,
            host,
            instance,
            binding,
            resources,
            mut gate,
        } = self;
        let resource = resources.current(id)?;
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
        match resource.broker.release_controlled(
            manager,
            host,
            instance,
            resource.reference,
            &mut gate,
        ) {
            Ok(()) | Err(file_target::Error::Missing) => {} // spent after a one-shot effect
            Err(error) => return Err(error),
        }
        resources.selections.remove(&id.serial);
        Ok(MutationResponse::Released)
    }
}
