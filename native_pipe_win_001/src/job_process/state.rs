//! Handle slots, observation results and lifecycle accounting for a retained child.

use super::{MAX_CLOSE_CALLS_PER_HANDLE, RetainedNativeOps, invalid};
use std::io;
use windows_sys::Win32::Foundation::{HANDLE, INVALID_HANDLE_VALUE};

/// Explicit state of a fixed handle slot inside `RetainedJobOwner`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RetainedHandleState {
    /// No handle has been installed or captured in this slot.
    Empty,
    /// A valid original handle is open and retained in this slot.
    Open(isize),
    /// A raw output value (such as a negative pseudo-handle or `INVALID_HANDLE_VALUE`)
    /// was captured from a native call and is retained as uncloseable raw debt.
    InvalidCaptured(isize),
    /// `CloseHandle` was recorded in-flight before the native call and has not completed.
    /// Ambiguous handles in this state are never retried or claimed closed.
    CloseInFlight(isize),
    /// `CloseHandle` returned `0`; the original raw value and OS error are retained.
    /// Failed closes are never retried or claimed closed.
    CloseFailed { raw: isize, error_code: u32 },
    /// `CloseHandle` succeeded once on the original handle.
    Closed { former_raw: isize },
}

impl RetainedHandleState {
    pub fn is_open(self) -> bool {
        matches!(self, Self::Open(_))
    }

    pub fn is_closed_cleanly(self) -> bool {
        matches!(self, Self::Closed { .. })
    }

    pub fn has_unresolved_debt(self) -> bool {
        matches!(
            self,
            Self::Open(_)
                | Self::InvalidCaptured(_)
                | Self::CloseInFlight(_)
                | Self::CloseFailed { .. }
        )
    }

    pub fn raw_value(self) -> Option<isize> {
        match self {
            Self::Empty => None,
            Self::Open(raw)
            | Self::InvalidCaptured(raw)
            | Self::CloseInFlight(raw)
            | Self::CloseFailed { raw, .. }
            | Self::Closed { former_raw: raw } => Some(raw),
        }
    }
}

/// Fixed-budget slot for a single kernel handle owned by `RetainedJobOwner`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct RetainedHandleSlot {
    state: RetainedHandleState,
    close_attempts: u8,
}

impl Default for RetainedHandleSlot {
    fn default() -> Self {
        Self::empty()
    }
}

impl RetainedHandleSlot {
    pub const fn empty() -> Self {
        Self {
            state: RetainedHandleState::Empty,
            close_attempts: 0,
        }
    }

    pub(crate) fn from_open_raw(raw: HANDLE) -> Self {
        let mut slot = Self::empty();
        slot.capture_raw_output(raw);
        slot
    }

    pub fn state(&self) -> RetainedHandleState {
        self.state
    }

    pub fn close_attempts(&self) -> u8 {
        self.close_attempts
    }

    pub fn is_open(&self) -> bool {
        self.state.is_open()
    }

    pub fn is_closed_cleanly(&self) -> bool {
        self.state.is_closed_cleanly()
    }

    pub fn has_unresolved_debt(&self) -> bool {
        self.state.has_unresolved_debt()
    }

    pub(crate) fn open_raw_handle(&self) -> Option<HANDLE> {
        match self.state {
            RetainedHandleState::Open(raw)
                if raw > 0 && (raw as HANDLE) != INVALID_HANDLE_VALUE =>
            {
                Some(raw as HANDLE)
            }
            _ => None,
        }
    }

    pub(crate) fn capture_raw_output(&mut self, raw: HANDLE) {
        let value = raw as isize;
        if raw.is_null() {
            return;
        }
        if raw == INVALID_HANDLE_VALUE || value <= 0 {
            self.state = RetainedHandleState::InvalidCaptured(value);
        } else {
            self.state = RetainedHandleState::Open(value);
        }
    }

    pub(crate) fn close_once(&mut self, ops: &mut impl RetainedNativeOps) -> io::Result<isize> {
        if self.close_attempts >= MAX_CLOSE_CALLS_PER_HANDLE {
            return Err(invalid(
                "handle close budget exhausted; ambiguous handle cannot be retried",
            ));
        }
        match self.state {
            RetainedHandleState::Open(raw)
                if raw > 0 && (raw as HANDLE) != INVALID_HANDLE_VALUE =>
            {
                // Record in-flight before invoking CloseHandle so an unwind or
                // failure retains the exact raw debt and prevents any retry.
                self.state = RetainedHandleState::CloseInFlight(raw);
                self.close_attempts = self.close_attempts.saturating_add(1);
                match ops.close_handle(raw as HANDLE) {
                    Ok(()) => {
                        self.state = RetainedHandleState::Closed { former_raw: raw };
                        Ok(raw)
                    }
                    Err(error) => {
                        let code = error.raw_os_error().unwrap_or(0) as u32;
                        self.state = RetainedHandleState::CloseFailed {
                            raw,
                            error_code: code,
                        };
                        Err(error)
                    }
                }
            }
            RetainedHandleState::CloseInFlight(_) | RetainedHandleState::CloseFailed { .. } => Err(
                invalid("ambiguous or failed handle close cannot be retried"),
            ),
            RetainedHandleState::InvalidCaptured(_) => {
                Err(invalid("invalid captured raw handle cannot be closed"))
            }
            RetainedHandleState::Closed { .. } => Err(invalid("handle slot is already closed")),
            RetainedHandleState::Empty | RetainedHandleState::Open(_) => {
                Err(invalid("handle slot does not contain a valid open handle"))
            }
        }
    }
}

/// Raw `PROCESS_INFORMATION` outputs captured directly from the preinstalled slot
/// before any fallible validation.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct RetainedRawProcessInformation {
    pub h_process: isize,
    pub h_thread: isize,
    pub dw_process_id: u32,
    pub dw_thread_id: u32,
    pub create_attempted: bool,
    pub create_returned_true: bool,
    pub create_last_error: Option<u32>,
}

/// Outcome of the at-most-once primary-thread `ResumeThread` operation.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PrimaryThreadResumeOutcome {
    NotAttempted,
    InFlight,
    ResumedFromSuspendCountOne,
    UnexpectedSuspendCount(u32),
    NativeError(u32),
    Unwound,
}

/// Preinstalled fixed slot tracking the single primary-thread resume attempt.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PrimaryThreadResumeSlot {
    pub attempted: bool,
    pub call_count: u8,
    pub previous_suspend_count: Option<u32>,
    pub outcome: PrimaryThreadResumeOutcome,
}

impl Default for PrimaryThreadResumeSlot {
    fn default() -> Self {
        Self {
            attempted: false,
            call_count: 0,
            previous_suspend_count: None,
            outcome: PrimaryThreadResumeOutcome::NotAttempted,
        }
    }
}

/// Lifecycle stage at which an error was recorded in `RetainedJobOwner`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RetainedOperationStage {
    JobTransferValidation,
    PreCreationValidation,
    AttributeListSetup,
    CreateProcess,
    AttributeListCleanup,
    PostCreationValidation,
    OriginalHandleBorrow,
    BootstrapHandleAccounting,
    ResumePrimaryThread,
    ObserveProcessWait,
    ObserveProcessExitCode,
    ObservePrimaryThreadWait,
    ObserveJobAccounting,
    OuterDebtVerification,
    ClosePrimaryThread,
    CloseProcess,
    CloseJob,
    UnwindDuringOperation,
}

/// Sticky error record retained inside `RetainedJobOwner`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RetainedErrorRecord {
    pub stage: RetainedOperationStage,
    pub kind: io::ErrorKind,
    pub raw_os_error: Option<i32>,
    pub message: String,
}

/// High-level lifecycle phase of `RetainedJobOwner`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RetainedPhase {
    JobInstalledPreCreate,
    CreateInFlight,
    CreatedSuspendedValidated,
    Running,
    ChildExitedAwaitingRetirement,
    FaultedRetained,
    Retired,
}

/// Overall disposition of `RetainedJobOwner`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RetainedDisposition {
    /// Owner is active and progressing normally; no error has occurred.
    ActivePending,
    /// An error, unwind, partial output, unexpected count, or close failure occurred.
    /// All open or ambiguous original handles and resources remain retained as debt.
    UnknownRetained,
    /// All kernel and outer lifecycle gates were satisfied and every owned handle
    /// was individually closed with `CloseHandle` succeeding.
    RetiredCleanly,
}

/// Verified child identity read directly from the original created kernel handles.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct RetainedChildIdentity {
    pub pid: u32,
    pub primary_thread_id: u32,
    pub creation_filetime: u64,
    pub job_member_confirmed: bool,
    pub process_noninherited_confirmed: bool,
    pub thread_noninherited_confirmed: bool,
}

/// Kernel observations collected from the original `hProcess`, `hThread`, and `Job` handles.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct RetainedKernelObservations {
    pub verified_pid: Option<u32>,
    pub verified_tid: Option<u32>,
    pub creation_filetime: Option<u64>,
    pub job_member_confirmed: bool,
    pub process_noninherited_confirmed: bool,
    pub thread_noninherited_confirmed: bool,
    pub process_signaled: bool,
    pub exit_code: Option<u32>,
    pub thread_signaled: bool,
    pub last_active_processes: Option<u32>,
    pub post_exit_job_empty_observed: bool,
}

/// Separate outer P lifecycle evidence required before retiring kernel handles.
/// Kept distinct from `RetainedKernelObservations` so missing caller integration
/// can never be hidden as a kernel-only flag.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct OuterLifecycleEvidence {
    pub stdio_reaped_and_closed: bool,
    pub bootstrap_handles_discharged: bool,
    pub protocol_ack_and_sdk_quiescent: bool,
    pub prebirth_locks_retained_until_exit: bool,
}

impl OuterLifecycleEvidence {
    pub fn all_discharged(&self) -> bool {
        self.stdio_reaped_and_closed
            && self.bootstrap_handles_discharged
            && self.protocol_ack_and_sdk_quiescent
            && self.prebirth_locks_retained_until_exit
    }
}

/// Finite call and slot counters tracked by `RetainedJobOwner`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct RetainedCallBudgets {
    pub create_process_calls: u8,
    pub post_create_validation_calls: u8,
    pub resume_thread_calls: u8,
    pub original_handle_borrows: u32,
    pub bootstrap_duplication_count: u32,
    pub observation_polls: u32,
    pub max_observation_polls: u32,
    pub retire_attempts: u8,
    pub close_handle_calls: u32,
}

/// Fixed accounting slot for a caller-owned handle borrowed in `PROC_THREAD_ATTRIBUTE_HANDLE_LIST`.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct RetainedBorrowedHandleSlot {
    pub raw: isize,
    pub inherited_in_create_attempt: bool,
    pub caller_parent_copy_discharged: bool,
}

/// Fixed accounting slot for a handle duplicated into C via `DuplicateHandle` during P->C bootstrap.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct RetainedBootstrapDuplicationSlot {
    pub source_raw: isize,
    pub in_flight: bool,
    pub succeeded: bool,
    pub failed_or_ambiguous: bool,
    pub discharged: bool,
}
