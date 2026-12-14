//! Budget a full guest operation and account for each actual command independently.
use super::*;

/// Conservative extra cost of the standard, one-import-per-job mutation
/// recipe after IssueGuest has already been admitted. It includes Prepare,
/// every 60 KiB Chunk, Commit for Create/Replace, authorization, Execute, an observed
/// Query with both original-material reads, and Release. It excludes retries,
/// other jobs and already charged selection/plan/issue commands.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MutationBudgetEstimate {
    pub worker_bytes: u64,
    pub instance_bytes: u64,
    pub max_admission_bytes: u64,
    pub submissions: u16,
}
impl MutationBudgetEstimate {
    pub fn for_plan(plan: &RequestRecord) -> Result<Self, OwnerCommandError> {
        let request = plan.request();
        if request.content_length > MAX_MUTATION_CONTENT {
            return Err(OwnerCommandError::Limit);
        }
        let content = request.content_length;
        let container = plan.container().len() as u64;
        let chunks = if request.disposition.writes_content() {
            content.div_ceil(MAX_MUTATION_CHUNK as u64)
        } else {
            0
        };
        let submissions = chunks
            .checked_add(if request.disposition.writes_content() {
                5
            } else {
                4
            })
            .and_then(|n| u16::try_from(n).ok())
            .filter(|n| usize::from(*n) <= MAX_GUEST_SUBMISSIONS)
            .ok_or(OwnerCommandError::Limit)?;
        let frame = morrow_core::mutation::MAX_FRAME_BYTES as u64;
        let guest = u64::from(submissions)
            .checked_mul(frame.checked_mul(3).ok_or(OwnerCommandError::Limit)?)
            .ok_or(OwnerCommandError::Limit)?;
        let auth_queue = size_of::<Request>() as u64 + REPLY_RESERVATION as u64;
        let worker_bytes = guest
            .checked_add(content.checked_mul(6).ok_or(OwnerCommandError::Limit)?)
            .and_then(|n| n.checked_add(container.checked_mul(3)?))
            .and_then(|n| n.checked_add(2 * morrow_core::file_mutation::MAX_RESPONSE_BYTES))
            .and_then(|n| n.checked_add(auth_queue))
            .ok_or(OwnerCommandError::Limit)?;
        let instance_bytes = guest
            .checked_add(content.checked_mul(8).ok_or(OwnerCommandError::Limit)?)
            .and_then(|n| n.checked_add(container.checked_mul(5)?))
            .and_then(|n| n.checked_add(3 * morrow_core::file_mutation::MAX_RESPONSE_BYTES))
            .ok_or(OwnerCommandError::Limit)?;
        let max_admission_bytes = content
            .checked_add(container)
            .and_then(|n| n.checked_add(morrow_core::file_mutation::MAX_RESPONSE_BYTES))
            .ok_or(OwnerCommandError::Limit)?
            .max(frame * 3);
        Ok(Self {
            worker_bytes,
            instance_bytes,
            max_admission_bytes,
            submissions,
        })
    }
}

impl Request {
    pub(in crate::io_jobs::owner_commands) fn is_history_only(&self) -> bool {
        matches!(
            self,
            Self::Reconcile { .. }
                | Self::OpenDiscovery { .. }
                | Self::NextDiscovery { .. }
                | Self::CloseDiscovery { .. }
        )
    }
    pub(super) fn reply_reservation(&self) -> usize {
        match self {
            Self::OpenDiscovery { .. } | Self::NextDiscovery { .. } => DISCOVERY_REPLY_RESERVATION,
            _ => REPLY_RESERVATION,
        }
    }
    pub(in crate::io_jobs::owner_commands) fn charge(&self) -> u64 {
        size_of::<Request>() as u64
            + match self {
                Self::SelectExisting {
                    path,
                    destination,
                    scope,
                    ..
                } => {
                    (path.capacity()
                        + destination.as_ref().map_or(0, |name| name.as_str().len())
                        + scope.subject.capacity()
                        + REPLY_RESERVATION) as u64
                }
                Self::SelectCreate {
                    root,
                    relative,
                    scope,
                    ..
                } => {
                    (root.capacity()
                        + relative.as_str().len()
                        + scope.subject.capacity()
                        + REPLY_RESERVATION) as u64
                }
                Self::Prepare { request, .. } | Self::Reconcile { request } => {
                    (request.container().len()
                        + request.request().operation_id.len()
                        + request.request().subject.len()
                        + request
                            .request()
                            .target
                            .relative_path
                            .as_ref()
                            .map_or(0, |path| path.as_str().len())
                        + REPLY_RESERVATION) as u64
                }
                Self::IssueGuest { plan, .. } => {
                    (size_of::<RequestRecord>()
                        + plan.container().len()
                        + plan.request().operation_id.len()
                        + plan.request().subject.len()
                        + plan
                            .request()
                            .target
                            .relative_path
                            .as_ref()
                            .map_or(0, |path| path.as_str().len())
                        + REPLY_RESERVATION) as u64
                }
                Self::BuildPlan { operation_id, .. } => {
                    (operation_id.capacity() + REPLY_RESERVATION) as u64
                }
                Self::OpenDiscovery {
                    subject,
                    checkpoint,
                    ..
                } => {
                    (subject.capacity()
                        + checkpoint
                            .as_ref()
                            .map_or(0, |value| value.retained_bytes())
                        + DISCOVERY_REPLY_RESERVATION) as u64
                }
                Self::NextDiscovery { .. } => DISCOVERY_REPLY_RESERVATION as u64,
                Self::CloseDiscovery { .. } => REPLY_RESERVATION as u64,
                Self::Chunk { capacity, .. } => (*capacity + REPLY_RESERVATION) as u64,
                Self::Commit { .. }
                | Self::Execute { .. }
                | Self::AuthorizeGuestExecution { .. }
                | Self::CancelPlan { .. }
                | Self::Query { .. }
                | Self::Release { .. } => REPLY_RESERVATION as u64,
            }
    }
}
