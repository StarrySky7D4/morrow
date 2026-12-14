//! Mutation command replies and redacted diagnostics.
use super::*;

pub enum MutationResponse {
    Selected {
        reference: [u8; 32],
        expected_identity: Option<[u8; 32]>,
    },
    Planned(RequestRecord),
    GuestApproved(MutationGuestLease),
    GuestExecutionAuthorized(MutationGuestExecutionPermit),
    Plans {
        plans: Vec<RequestRecord>,
        scanned: u32,
        done: bool,
        checkpoint: Option<FileMutationPlanCheckpoint>,
    },
    Prepared(Record),
    PlanCancelled(Record),
    Staged {
        bytes: u64,
        durable: bool,
    },
    Created(CreateOutcome),
    Replaced(ReplaceOutcome),
    Deleted(DeleteOutcome),
    Renamed(RenameOutcome),
    History {
        record: Option<Record>,
        staged_bytes: u64,
        durable_content: bool,
    },
    Reconciled {
        record: Option<Record>,
        outcome: Option<Box<MutationOutcome>>,
    },
    Released,
}
pub enum MutationOutcome {
    Created(CreateOutcome),
    Replaced(ReplaceOutcome),
    Deleted(DeleteOutcome),
    Renamed(RenameOutcome),
}
impl std::fmt::Debug for MutationOutcome {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Created(_) => f.write_str("Created(..)"),
            Self::Replaced(_) => f.write_str("Replaced(..)"),
            Self::Deleted(_) => f.write_str("Deleted(..)"),
            Self::Renamed(_) => f.write_str("Renamed(..)"),
        }
    }
}
impl std::fmt::Debug for MutationResponse {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Selected {
                reference,
                expected_identity,
            } => f
                .debug_struct("Selected")
                .field("reference", reference)
                .field("expected_identity", expected_identity)
                .finish(),
            Self::Planned(request) => f.debug_tuple("Planned").field(request).finish(),
            Self::GuestApproved(_) => f.write_str("GuestApproved(..)"),
            Self::GuestExecutionAuthorized(_) => f.write_str("GuestExecutionAuthorized(..)"),
            Self::Plans {
                plans,
                scanned,
                done,
                checkpoint,
            } => f
                .debug_struct("Plans")
                .field("plans", plans)
                .field("scanned", scanned)
                .field("done", done)
                .field("checkpoint", &checkpoint.is_some())
                .finish(),
            Self::Prepared(record) => f.debug_tuple("Prepared").field(record).finish(),
            Self::PlanCancelled(record) => f.debug_tuple("PlanCancelled").field(record).finish(),
            Self::Staged { bytes, durable } => f
                .debug_struct("Staged")
                .field("bytes", bytes)
                .field("durable", durable)
                .finish(),
            Self::Created(_) => f.write_str("Created(..)"),
            Self::Replaced(_) => f.write_str("Replaced(..)"),
            Self::Deleted(_) => f.write_str("Deleted(..)"),
            Self::Renamed(_) => f.write_str("Renamed(..)"),
            Self::History {
                record,
                staged_bytes,
                durable_content,
            } => f
                .debug_struct("History")
                .field("record", record)
                .field("staged_bytes", staged_bytes)
                .field("durable_content", durable_content)
                .finish(),
            Self::Reconciled { record, outcome } => f
                .debug_struct("Reconciled")
                .field("record", record)
                .field("outcome", outcome)
                .finish(),
            Self::Released => f.write_str("Released"),
        }
    }
}
