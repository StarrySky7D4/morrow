//! Bound caller inputs and queue only commands tied to this worker.
use super::*;

impl<O: ManagedHostOwner> IoWorker<O> {
    pub fn select_mutation_existing(
        &self,
        path: PathBuf,
        scope: SelectionScope,
        secret: [u8; 32],
    ) -> Result<(MutationSession, MutationHandle), OwnerCommandError> {
        self.select_mutation_entry(path, None, scope, secret)
    }
    pub fn select_mutation_rename(
        &self,
        path: PathBuf,
        destination: RelativeFilePath,
        scope: SelectionScope,
        secret: [u8; 32],
    ) -> Result<(MutationSession, MutationHandle), OwnerCommandError> {
        if destination.as_str().len() > 4 * 255 {
            return Err(OwnerCommandError::Limit);
        }
        self.select_mutation_entry(path, Some(destination), scope, secret)
    }
    fn select_mutation_entry(
        &self,
        path: PathBuf,
        destination: Option<RelativeFilePath>,
        scope: SelectionScope,
        secret: [u8; 32],
    ) -> Result<(MutationSession, MutationHandle), OwnerCommandError> {
        let path_len = path.as_os_str().len();
        if path_len > 32_760 || scope.subject.len() > 256 {
            return Err(OwnerCommandError::Limit);
        }
        // Copy only the validated spelling. A trusted caller may pass a tiny
        // PathBuf/String whose excess capacity would otherwise occupy the queue.
        let path = PathBuf::from(path.as_os_str());
        let mut scope = scope;
        scope.subject = scope.subject.as_str().to_owned();
        let retained_bytes =
            path.capacity() + destination.as_ref().map_or(0, |name| name.as_str().len());
        self.select_mutation(
            Request::SelectExisting {
                id: self.next_mutation_id()?,
                path,
                destination,
                scope,
                secret,
            },
            retained_bytes,
        )
    }
    pub fn select_mutation_create(
        &self,
        root: PathBuf,
        relative: RelativeFilePath,
        scope: SelectionScope,
        secret: [u8; 32],
    ) -> Result<(MutationSession, MutationHandle), OwnerCommandError> {
        let length = root.as_os_str().len() + relative.as_str().len();
        if length > 32_760 || scope.subject.len() > 256 {
            return Err(OwnerCommandError::Limit);
        }
        let root = PathBuf::from(root.as_os_str());
        let relative =
            RelativeFilePath::parse(relative.as_str()).map_err(|_| OwnerCommandError::Limit)?;
        let mut scope = scope;
        scope.subject = scope.subject.as_str().to_owned();
        let retained_bytes = root.capacity() + relative.as_str().len();
        self.select_mutation(
            Request::SelectCreate {
                id: self.next_mutation_id()?,
                root,
                relative,
                scope,
                secret,
            },
            retained_bytes,
        )
    }
    fn next_mutation_id(&self) -> Result<MutationSession, OwnerCommandError> {
        if self.control.authority.is_none() {
            return Err(OwnerCommandError::Closed);
        }
        let serial = NEXT_MUTATION
            .fetch_update(Ordering::Relaxed, Ordering::Relaxed, |n| n.checked_add(1))
            .map_err(|_| OwnerCommandError::Limit)?;
        Ok(MutationSession {
            worker: self.control.id,
            serial,
        })
    }
    fn select_mutation(
        &self,
        request: Request,
        path_len: usize,
    ) -> Result<(MutationSession, MutationHandle), OwnerCommandError> {
        let id = match &request {
            Request::SelectExisting { id, .. } | Request::SelectCreate { id, .. } => *id,
            _ => unreachable!(),
        };
        let input_bytes = size_of::<Request>()
            + path_len
            + match &request {
                Request::SelectExisting { scope, .. } | Request::SelectCreate { scope, .. } => {
                    scope.subject.capacity()
                }
                _ => 0,
            };
        let handle = self.mutation_command(request, input_bytes, None)?;
        Ok((id, handle))
    }
    pub fn prepare_mutation(
        &self,
        id: MutationSession,
        request: RequestRecord,
    ) -> Result<MutationHandle, OwnerCommandError> {
        if id.worker != self.control.id {
            return Err(OwnerCommandError::Closed);
        }
        let request =
            RequestRecord::decode(request.container()).map_err(|_| OwnerCommandError::Limit)?;
        let bytes = size_of::<Request>()
            + request.container().len()
            + request.request().operation_id.len()
            + request.request().subject.len()
            + request
                .request()
                .target
                .relative_path
                .as_ref()
                .map_or(0, |path| path.as_str().len());
        self.mutation_command(Request::Prepare { id, request }, bytes, None)
    }
    /// Construct the exact draft plan under the original selected owner.
    /// This does not persist preparation or change a filesystem target.
    pub fn build_mutation_plan(
        &self,
        id: MutationSession,
        operation_id: String,
        content_length: u64,
        content_sha256: Option<[u8; 32]>,
    ) -> Result<MutationHandle, OwnerCommandError> {
        if id.worker != self.control.id {
            return Err(OwnerCommandError::Closed);
        }
        if operation_id.is_empty()
            || operation_id.len() > 256
            || operation_id
                .chars()
                .any(|c| c.is_control() || matches!(c, '/' | '\\' | ':'))
            || content_length > MAX_MUTATION_CONTENT
            || content_length > self.control.limits.max_job_bytes
            || (content_length != 0 && content_sha256.is_none())
            || content_sha256 == Some([0; 32])
            || (content_length == 0
                && content_sha256.is_some()
                && content_sha256 != Some(Sha256::digest([]).into()))
        {
            return Err(OwnerCommandError::Limit);
        }
        // Copy into a bounded allocation before queuing: the caller may pass
        // a small String with arbitrarily large retained capacity.
        let operation_id = operation_id.as_str().to_owned();
        let bytes = size_of::<Request>() + operation_id.capacity();
        self.mutation_command(
            Request::BuildPlan {
                id,
                operation_id,
                content_length,
                content_sha256,
            },
            bytes,
            None,
        )
    }
    /// Bind a trusted host-reviewed canonical Create/Delete plan to the
    /// original selected owner. No persistence or file effect occurs here.
    /// The lease is inactive until the caller reads its successful receipt.
    pub fn issue_mutation_guest(
        &self,
        id: MutationSession,
        plan: RequestRecord,
        guest_reference: [u8; 32],
    ) -> Result<MutationHandle, OwnerCommandError> {
        if id.worker != self.control.id {
            return Err(OwnerCommandError::Closed);
        }
        if guest_reference == [0; 32] {
            return Err(OwnerCommandError::Limit);
        }
        let plan = RequestRecord::decode(plan.container()).map_err(|_| OwnerCommandError::Limit)?;
        if plan.request().content_length > MAX_MUTATION_CONTENT
            || plan.request().content_length > self.control.limits.max_job_bytes
        {
            return Err(OwnerCommandError::Limit);
        }
        let bytes = size_of::<Request>()
            + size_of::<RequestRecord>()
            + plan.container().len()
            + plan.request().operation_id.len()
            + plan.request().subject.len()
            + plan
                .request()
                .target
                .relative_path
                .as_ref()
                .map_or(0, |path| path.as_str().len());
        self.mutation_command(
            Request::IssueGuest {
                id,
                plan: Box::new(plan),
                guest_reference,
            },
            bytes,
            None,
        )
    }
    /// A separate explicit host review after preparation and durable content
    /// staging. Delivery permits only one attempt on this exact original plan.
    pub fn authorize_mutation_guest_execution(
        &self,
        id: MutationSession,
        exact_plan_sha256: [u8; 32],
    ) -> Result<MutationHandle, OwnerCommandError> {
        if id.worker != self.control.id {
            return Err(OwnerCommandError::Closed);
        }
        if exact_plan_sha256 == [0; 32] {
            return Err(OwnerCommandError::Limit);
        }
        self.mutation_command(
            Request::AuthorizeGuestExecution {
                id,
                plan_sha256: exact_plan_sha256,
            },
            size_of::<Request>(),
            None,
        )
    }
    /// Read the exact original plan and any durable outcome under this worker's
    /// current managed authority. This never reopens or selects a file target.
    pub fn reconcile_mutation(
        &self,
        request: RequestRecord,
    ) -> Result<MutationHandle, OwnerCommandError> {
        let request =
            RequestRecord::decode(request.container()).map_err(|_| OwnerCommandError::Limit)?;
        let bytes = size_of::<Request>()
            + request.container().len()
            + request.request().operation_id.len()
            + request.request().subject.len()
            + request
                .request()
                .target
                .relative_path
                .as_ref()
                .map_or(0, |path| path.as_str().len());
        self.mutation_command(Request::Reconcile { request }, bytes, None)
    }
    /// Open the original owner's bounded, read-only plan discovery cursor and
    /// return its first page. The package digest is taken from the live instance.
    pub fn open_mutation_discovery(
        &self,
        subject: String,
        disposition: Disposition,
        scan_limit: u16,
    ) -> Result<(MutationDiscoverySession, MutationHandle), OwnerCommandError> {
        self.open_mutation_discovery_from(subject, disposition, scan_limit, None)
    }
    /// Start a new worker's discovery from a prior successful nonterminal page.
    /// The checkpoint grants no authority and is checked against this Store and
    /// the live package and scope by Core before the first read.
    pub fn open_mutation_discovery_from(
        &self,
        subject: String,
        disposition: Disposition,
        scan_limit: u16,
        checkpoint: Option<FileMutationPlanCheckpoint>,
    ) -> Result<(MutationDiscoverySession, MutationHandle), OwnerCommandError> {
        if subject.is_empty()
            || subject.len() > 256
            || subject
                .chars()
                .any(|c| c.is_control() || matches!(c, '/' | '\\' | ':'))
            || !(1..=MAX_FILE_MUTATION_PLAN_SCAN_LIMIT).contains(&scan_limit)
            || checkpoint
                .as_ref()
                .is_some_and(|value| value.retained_bytes() > MAX_DISCOVERY_CHECKPOINT_CHARGE)
        {
            return Err(OwnerCommandError::Limit);
        }
        let id = self.next_mutation_id()?;
        let id = MutationDiscoverySession {
            worker: id.worker,
            serial: id.serial,
        };
        let subject = subject.as_str().to_owned();
        let bytes = size_of::<Request>()
            + subject.capacity()
            + checkpoint
                .as_ref()
                .map_or(0, |value| value.retained_bytes());
        let handle = self.mutation_command(
            Request::OpenDiscovery {
                id,
                subject,
                disposition,
                scan_limit,
                checkpoint,
            },
            bytes,
            None,
        )?;
        Ok((id, handle))
    }
    pub fn next_mutation_plans(
        &self,
        id: MutationDiscoverySession,
        scan_limit: u16,
    ) -> Result<MutationHandle, OwnerCommandError> {
        if !(1..=MAX_FILE_MUTATION_PLAN_SCAN_LIMIT).contains(&scan_limit) {
            return Err(OwnerCommandError::Limit);
        }
        self.mutation_command(
            Request::NextDiscovery { id, scan_limit },
            size_of::<Request>(),
            None,
        )
    }
    pub fn close_mutation_discovery(
        &self,
        id: MutationDiscoverySession,
    ) -> Result<MutationHandle, OwnerCommandError> {
        self.mutation_command(Request::CloseDiscovery { id }, size_of::<Request>(), None)
    }
    pub fn stage_mutation_chunk(
        &self,
        id: MutationSession,
        offset: u64,
        bytes: Vec<u8>,
    ) -> Result<MutationHandle, OwnerCommandError> {
        let bytes = Zeroizing::new(bytes);
        if id.worker != self.control.id {
            return Err(OwnerCommandError::Closed);
        }
        // The trusted caller can supply a tiny len with a huge Vec allocation.
        // Status.input retains the full allocation until cancellation/dequeue.
        if bytes.len() > MAX_MUTATION_CHUNK || bytes.capacity() > MAX_MUTATION_CHUNK {
            return Err(OwnerCommandError::Limit);
        }
        let len = bytes.len();
        let capacity = bytes.capacity();
        self.mutation_command(
            Request::Chunk {
                id,
                offset,
                len,
                capacity,
            },
            size_of::<Request>() + capacity,
            Some(bytes),
        )
    }
    pub fn commit_mutation_content(
        &self,
        id: MutationSession,
    ) -> Result<MutationHandle, OwnerCommandError> {
        self.mutation_command(Request::Commit { id }, size_of::<Request>(), None)
    }
    pub fn execute_mutation(
        &self,
        id: MutationSession,
    ) -> Result<MutationHandle, OwnerCommandError> {
        self.mutation_command(Request::Execute { id }, size_of::<Request>(), None)
    }
    /// Persist cancellation of the exact prepared plan. This is separate from
    /// cancelling a command reply or releasing local target resources. A lost
    /// reply requires history reconciliation; it never permits an effect retry.
    pub fn cancel_mutation_plan(
        &self,
        id: MutationSession,
    ) -> Result<MutationHandle, OwnerCommandError> {
        self.mutation_command(Request::CancelPlan { id }, size_of::<Request>(), None)
    }
    pub fn query_mutation(&self, id: MutationSession) -> Result<MutationHandle, OwnerCommandError> {
        self.mutation_command(Request::Query { id }, size_of::<Request>(), None)
    }
    pub fn release_mutation(
        &self,
        id: MutationSession,
    ) -> Result<MutationHandle, OwnerCommandError> {
        self.mutation_command(Request::Release { id }, size_of::<Request>(), None)
    }
    fn mutation_command(
        &self,
        request: Request,
        input_bytes: usize,
        input: Option<Zeroizing<Vec<u8>>>,
    ) -> Result<MutationHandle, OwnerCommandError> {
        let foreign = match &request {
            Request::SelectExisting { id, .. }
            | Request::SelectCreate { id, .. }
            | Request::BuildPlan { id, .. }
            | Request::IssueGuest { id, .. }
            | Request::AuthorizeGuestExecution { id, .. }
            | Request::Prepare { id, .. }
            | Request::Chunk { id, .. }
            | Request::Commit { id }
            | Request::Execute { id }
            | Request::CancelPlan { id }
            | Request::Query { id }
            | Request::Release { id } => id.worker != self.control.id,
            Request::OpenDiscovery { id, .. }
            | Request::NextDiscovery { id, .. }
            | Request::CloseDiscovery { id } => id.worker != self.control.id,
            Request::Reconcile { .. } => false,
        };
        // Reject a foreign worker before enqueue_owner_command samples time.
        if foreign {
            return Err(OwnerCommandError::Closed);
        }
        if input_bytes > MAX_OWNER_COMMAND_INPUT {
            return Err(OwnerCommandError::Limit);
        }
        let reply_reservation = request.reply_reservation();
        let inner = self.enqueue_owner_command(
            CommandKind::Mutation {
                request,
                dispatch: dispatch::<O>,
            },
            input_bytes + reply_reservation,
            input,
        )?;
        Ok(MutationHandle { inner })
    }
}
