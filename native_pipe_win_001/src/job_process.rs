//! Atomic Job-assigned process creation. No fallback to spawn-then-assign is permitted.

use std::{
    collections::BTreeMap,
    io,
    mem::size_of,
    os::windows::{
        ffi::OsStrExt,
        io::{FromRawHandle, IntoRawHandle, OwnedHandle},
        process::ExitStatusExt,
    },
    path::Path,
    process::ExitStatus,
    ptr,
    time::Duration,
};
use tokio::net::windows::named_pipe::NamedPipeServer;
use windows_sys::Win32::{
    Foundation::*,
    System::{JobObjects::IsProcessInJob, Threading::*},
};

use super::{job::Job, job_stdin::JobStdin, raw};

mod environment;
mod native;
mod owner;
mod state;
mod stdio;

use environment::child_environment;
#[cfg(feature = "c28-product-session-qualification")]
pub use environment::prepare_qualified_host_environment;
#[cfg(test)]
pub(crate) use environment::prepare_trusted_host_environment_with;
#[cfg(feature = "c28-product-session-qualification")]
use environment::qualified_child_environment;
pub use environment::{PreparedTrustedHostEnvironment, prepare_trusted_host_environment};
#[cfg(test)]
use environment::{environment_block, trusted_local_app_data};
#[cfg(all(test, feature = "c28-product-session-qualification"))]
use environment::{
    prepare_qualified_host_environment_with, qualification_digest_hex, qualified_environment_block,
};
#[cfg(test)]
pub(crate) use native::CreateProcessAtomicResult;
use native::RealRetainedNativeOps;
pub(crate) use native::RetainedNativeOps;
pub use owner::RetainedJobOwner;
pub use state::{
    OuterLifecycleEvidence, PrimaryThreadResumeOutcome, PrimaryThreadResumeSlot,
    RetainedBootstrapDuplicationSlot, RetainedBorrowedHandleSlot, RetainedCallBudgets,
    RetainedChildIdentity, RetainedDisposition, RetainedErrorRecord, RetainedHandleSlot,
    RetainedHandleState, RetainedKernelObservations, RetainedOperationStage, RetainedPhase,
    RetainedRawProcessInformation,
};
pub(crate) use stdio::stdio_pipe;

/// Distinguish failure before process creation from failures after kernel creation.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum JobSpawnOutcome {
    NotCreated,
    CreatedExited,
    CleanupUnconfirmed,
}

#[derive(Debug)]
struct SpawnFailure {
    outcome: JobSpawnOutcome,
    detail: String,
}

impl std::fmt::Display for SpawnFailure {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "atomic child {:?}: {}", self.outcome, self.detail)
    }
}

impl std::error::Error for SpawnFailure {}

/// Inspect an error returned directly by Job::spawn_suspended. This classification
/// is preserved inside io::Error, without parsing its human-readable text.
pub fn spawn_error_outcome(error: &io::Error) -> JobSpawnOutcome {
    error
        .get_ref()
        .and_then(|inner| inner.downcast_ref::<SpawnFailure>())
        .map_or(JobSpawnOutcome::NotCreated, |failure| failure.outcome)
}

/// Child process created inside a Job before any child code can execute.
/// Dropping this value requests direct-child termination; it does not claim that
/// termination or pipe EOF was observed. The caller must retain its Job and wait.
pub struct JobChild {
    pub stdin: Option<JobStdin>,
    pub stdout: Option<NamedPipeServer>,
    pub stderr: Option<NamedPipeServer>,
    process: OwnedHandle,
    primary_thread: Option<OwnedHandle>,
    pid: u32,
    exit_status: Option<ExitStatus>,
}

impl JobChild {
    /// Original CreateProcess handle, before resume; no PID reopen is involved.
    pub fn creation_filetime(&self) -> io::Result<u64> {
        super::job::process_creation_filetime(&self.process)
    }

    pub fn pid(&self) -> u32 {
        self.pid
    }

    /// Resume the original CreateProcess primary thread exactly once.
    /// Any error requires caller kill/wait; this never retries a suspend count.
    pub fn resume(&mut self) -> io::Result<()> {
        let thread = self.primary_thread.take().ok_or_else(|| {
            io::Error::new(
                io::ErrorKind::AlreadyExists,
                "primary thread resume already attempted",
            )
        })?;
        // SAFETY: CreateProcess supplied this owned primary-thread handle.
        match unsafe { ResumeThread(raw(&thread)) } {
            1 => Ok(()),
            u32::MAX => Err(io::Error::last_os_error()),
            _ => Err(invalid("primary thread previous suspend count was not one")),
        }
    }

    pub fn start_kill(&mut self) -> io::Result<()> {
        if self.try_wait()?.is_some() {
            return Ok(());
        }
        // SAFETY: process is the owned handle returned by CreateProcess.
        if unsafe { TerminateProcess(raw(&self.process), 1) } == 0 {
            let error = io::Error::last_os_error();
            // Process exit may race the termination request. Only its handle wait
            // can establish that this particular process has actually exited.
            if self.try_wait()?.is_none() {
                return Err(error);
            }
        }
        Ok(())
    }

    pub async fn wait(&mut self) -> io::Result<ExitStatus> {
        loop {
            if let Some(status) = self.try_wait()? {
                return Ok(status);
            }
            tokio::time::sleep(Duration::from_millis(5)).await;
        }
    }

    /// Check the owned process handle once without waiting for an exit.
    pub fn try_wait(&mut self) -> io::Result<Option<ExitStatus>> {
        if let Some(status) = self.exit_status {
            return Ok(Some(status));
        }
        // SAFETY: process is owned and zero timeout does not block.
        match unsafe { WaitForSingleObject(raw(&self.process), 0) } {
            WAIT_TIMEOUT => Ok(None),
            WAIT_FAILED => Err(io::Error::last_os_error()),
            WAIT_OBJECT_0 => {
                let mut code = 0;
                // SAFETY: process is owned and code is writable DWORD storage.
                if unsafe { GetExitCodeProcess(raw(&self.process), &mut code) } == 0 {
                    return Err(io::Error::last_os_error());
                }
                let status = ExitStatus::from_raw(code);
                self.exit_status = Some(status);
                Ok(Some(status))
            }
            _ => Err(invalid("unexpected child process wait result")),
        }
    }
}

impl Drop for JobChild {
    fn drop(&mut self) {
        let _ = self.start_kill();
    }
}

fn invalid(message: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}

fn input(message: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidInput, message)
}

fn set_inheritance(handle: &OwnedHandle, inherit: bool) -> io::Result<()> {
    // SAFETY: the owned handle remains valid and only its inheritance bit changes.
    if unsafe {
        SetHandleInformation(
            raw(handle),
            HANDLE_FLAG_INHERIT,
            if inherit { HANDLE_FLAG_INHERIT } else { 0 },
        )
    } == 0
    {
        return Err(io::Error::last_os_error());
    }
    let mut flags = 0;
    // SAFETY: handle is owned and flags is writable storage.
    if unsafe { GetHandleInformation(raw(handle), &mut flags) } == 0 {
        return Err(io::Error::last_os_error());
    }
    if (flags & HANDLE_FLAG_INHERIT != 0) != inherit {
        return Err(invalid(
            "stdio/process handle inheritance readback mismatch",
        ));
    }
    Ok(())
}

fn path_wide(path: &Path) -> io::Result<Vec<u16>> {
    if !path.is_absolute() {
        return Err(input("executable and working directory must be absolute"));
    }
    let mut value: Vec<u16> = path.as_os_str().encode_wide().collect();
    if value.is_empty() || value.contains(&0) || value.len() >= 32767 {
        return Err(input("invalid executable or working-directory path"));
    }
    value.push(0);
    Ok(value)
}

// MSVCRT argument rules: quote each argument, double runs of backslashes before
// a quote or the terminating quote, and escape literal quotes with a backslash.
fn quote_argument(value: &[u16], command: &mut Vec<u16>) {
    command.push(b'"' as u16);
    let mut slashes = 0;
    for &unit in value {
        if unit == b'\\' as u16 {
            slashes += 1;
        } else {
            let count = if unit == b'"' as u16 {
                slashes * 2 + 1
            } else {
                slashes
            };
            command.extend(std::iter::repeat_n(b'\\' as u16, count));
            command.push(unit);
            slashes = 0;
        }
    }
    command.extend(std::iter::repeat_n(b'\\' as u16, slashes * 2));
    command.push(b'"' as u16);
}

fn command_line(exe: &[u16], args: &[String]) -> io::Result<Vec<u16>> {
    let mut command = Vec::new();
    quote_argument(&exe[..exe.len() - 1], &mut command);
    for arg in args {
        if arg.contains('\0') {
            return Err(input("command argument contains NUL"));
        }
        command.push(b' ' as u16);
        quote_argument(&arg.encode_utf16().collect::<Vec<_>>(), &mut command);
        if command.len() >= 32767 {
            return Err(input("Windows command line exceeds 32767 UTF-16 units"));
        }
    }
    command.push(0);
    if command.len() > 32767 {
        return Err(input("Windows command line exceeds 32767 UTF-16 units"));
    }
    Ok(command)
}

#[repr(C, align(16))]
#[derive(Clone, Copy)]
pub(crate) struct AttributeStorage([u8; 16]);

struct Attributes {
    storage: Vec<AttributeStorage>,
    initialized: bool,
    handles: Box<[HANDLE; 3]>,
    jobs: Box<[HANDLE; 1]>,
}

impl Attributes {
    fn new(handles: [HANDLE; 3], job: HANDLE) -> io::Result<Self> {
        let mut size = 0;
        // SAFETY: null storage requests the required attribute-list allocation size.
        let result = unsafe { InitializeProcThreadAttributeList(ptr::null_mut(), 2, 0, &mut size) };
        let error = io::Error::last_os_error();
        if result != 0
            || error.raw_os_error() != Some(ERROR_INSUFFICIENT_BUFFER as i32)
            || size == 0
            || size > 65536
        {
            return Err(invalid("could not size process attribute list"));
        }
        let mut list = Self {
            storage: vec![AttributeStorage([0; 16]); size.div_ceil(16)],
            initialized: false,
            handles: Box::new(handles),
            jobs: Box::new([job]),
        };
        // SAFETY: the storage is aligned and at least size bytes long, with exclusive access.
        if unsafe { InitializeProcThreadAttributeList(list.as_ptr(), 2, 0, &mut size) } == 0 {
            return Err(io::Error::last_os_error());
        }
        list.initialized = true;
        // SAFETY: both value arrays are pinned by Box and outlive DeleteAttributeList.
        // Job assignment is part of CreateProcess, while the Job itself is never inherited.
        if unsafe {
            UpdateProcThreadAttribute(
                list.as_ptr(),
                0,
                PROC_THREAD_ATTRIBUTE_JOB_LIST as usize,
                list.jobs.as_ptr().cast(),
                size_of::<[HANDLE; 1]>(),
                ptr::null_mut(),
                ptr::null(),
            )
        } == 0
        {
            return Err(io::Error::last_os_error());
        }
        // SAFETY: exactly these three inheritable stdio handles are listed; all other
        // process handles, including the anonymous Job, are excluded.
        if unsafe {
            UpdateProcThreadAttribute(
                list.as_ptr(),
                0,
                PROC_THREAD_ATTRIBUTE_HANDLE_LIST as usize,
                list.handles.as_ptr().cast(),
                size_of::<[HANDLE; 3]>(),
                ptr::null_mut(),
                ptr::null(),
            )
        } == 0
        {
            return Err(io::Error::last_os_error());
        }
        Ok(list)
    }

    fn as_ptr(&mut self) -> LPPROC_THREAD_ATTRIBUTE_LIST {
        self.storage.as_mut_ptr().cast()
    }
}

impl Drop for Attributes {
    fn drop(&mut self) {
        if self.initialized {
            // SAFETY: initialization succeeded and storage/value arrays are still live.
            unsafe { DeleteProcThreadAttributeList(self.as_ptr()) };
        }
    }
}

#[cfg(feature = "c28-product-session-qualification")]
pub(crate) fn spawn_qualified_host(
    job: &Job,
    job_handle: &OwnedHandle,
    exe: &Path,
    args: &[String],
    cwd: &Path,
    environment: &BTreeMap<String, String>,
    plan_digest: [u8; 32],
) -> io::Result<JobChild> {
    spawn_inner(
        job,
        job_handle,
        exe,
        args,
        cwd,
        environment,
        true,
        Some(plan_digest),
    )
}

pub(crate) fn spawn(
    job: &Job,
    job_handle: &OwnedHandle,
    exe: &Path,
    args: &[String],
    cwd: &Path,
    environment: &BTreeMap<String, String>,
    trusted_host: bool,
) -> io::Result<JobChild> {
    spawn_inner(
        job,
        job_handle,
        exe,
        args,
        cwd,
        environment,
        trusted_host,
        None,
    )
}

pub(crate) fn spawn_prepared_host(
    job: &Job,
    job_handle: &OwnedHandle,
    exe: &Path,
    args: &[String],
    cwd: &Path,
    prepared: PreparedTrustedHostEnvironment,
) -> io::Result<JobChild> {
    let executable = path_wide(exe)?;
    let directory = path_wide(cwd)?;
    let command = command_line(&executable, args)?;
    spawn_encoded(
        job,
        job_handle,
        executable,
        directory,
        command,
        prepared.into_block(),
    )
}

fn spawn_inner(
    job: &Job,
    job_handle: &OwnedHandle,
    exe: &Path,
    args: &[String],
    cwd: &Path,
    environment: &BTreeMap<String, String>,
    trusted_host: bool,
    qualification_digest: Option<[u8; 32]>,
) -> io::Result<JobChild> {
    let executable = path_wide(exe)?;
    let directory = path_wide(cwd)?;
    let command = command_line(&executable, args)?;
    let environment = match qualification_digest {
        None => child_environment(environment, trusted_host)?,
        Some(digest) => {
            #[cfg(feature = "c28-product-session-qualification")]
            {
                if !trusted_host {
                    return Err(input("qualification requires trusted host"));
                }
                qualified_child_environment(environment, &digest)?
            }
            #[cfg(not(feature = "c28-product-session-qualification"))]
            {
                let _ = digest;
                return Err(input("qualification host feature disabled"));
            }
        }
    };
    spawn_encoded(job, job_handle, executable, directory, command, environment)
}

fn spawn_encoded(
    job: &Job,
    job_handle: &OwnedHandle,
    executable: Vec<u16>,
    directory: Vec<u16>,
    mut command: Vec<u16>,
    environment: Vec<u16>,
) -> io::Result<JobChild> {
    // Revalidate immutable Job policy before preparing any child process.
    if job.inheritable()?
        || job.limit_flags()?
            != windows_sys::Win32::System::JobObjects::JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
    {
        return Err(invalid("Job policy changed before atomic process creation"));
    }
    // Every fallible reactor/pipe/attribute setup step precedes process creation.
    let (stdin, child_stdin) = stdio_pipe(true)?;
    let (stdout, child_stdout) = stdio_pipe(false)?;
    let (stderr, child_stderr) = stdio_pipe(false)?;
    let stdin = JobStdin::new(stdin);
    // SAFETY: native connects are completed/reaped and ownership is uniquely transferred
    // to Tokio. Only the read ends use Tokio's buffering; stdin uses explicit native reap.
    let stdout = unsafe { NamedPipeServer::from_raw_handle(stdout.into_raw_handle()) }?;
    let stderr = unsafe { NamedPipeServer::from_raw_handle(stderr.into_raw_handle()) }?;
    let handles = [raw(&child_stdin), raw(&child_stdout), raw(&child_stderr)];
    let mut attributes = Attributes::new(handles, raw(job_handle))?;
    let mut startup = STARTUPINFOEXW::default();
    startup.StartupInfo.cb = size_of::<STARTUPINFOEXW>() as u32;
    startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
    startup.StartupInfo.hStdInput = handles[0];
    startup.StartupInfo.hStdOutput = handles[1];
    startup.StartupInfo.hStdError = handles[2];
    startup.lpAttributeList = attributes.as_ptr();
    let mut information = PROCESS_INFORMATION::default();
    // SAFETY: all buffers and attribute value arrays remain live for this call;
    // command is writable and terminated; application name is fixed independently.
    // The kernel atomically assigns the new suspended process to the Job via JOB_LIST.
    if unsafe {
        CreateProcessW(
            executable.as_ptr(),
            command.as_mut_ptr(),
            ptr::null(),
            ptr::null(),
            1,
            CREATE_NO_WINDOW
                | CREATE_SUSPENDED
                | EXTENDED_STARTUPINFO_PRESENT
                | CREATE_UNICODE_ENVIRONMENT,
            environment.as_ptr().cast(),
            directory.as_ptr(),
            &startup.StartupInfo,
            &mut information,
        )
    } == 0
    {
        return Err(io::Error::last_os_error());
    }
    // SAFETY: a successful CreateProcessW returns these two distinct, valid owned
    // handles. Neither is borrowed or ever exposed for external closing.
    let process = unsafe { OwnedHandle::from_raw_handle(information.hProcess) };
    let primary_thread = unsafe { OwnedHandle::from_raw_handle(information.hThread) };
    // Attribute pointers must remain valid until DeleteAttributeList, then the parent
    // closes all client ends immediately. The child owns only its inherited copies.
    drop(attributes);
    drop((child_stdin, child_stdout, child_stderr));
    let mut child = JobChild {
        stdin: Some(stdin),
        stdout: Some(stdout),
        stderr: Some(stderr),
        process,
        primary_thread: Some(primary_thread),
        pid: information.dwProcessId,
        exit_status: None,
    };
    let validation = (|| -> io::Result<()> {
        set_inheritance(&child.process, false)?;
        let thread = child.primary_thread.as_ref().unwrap();
        set_inheritance(thread, false)?;
        // SAFETY: CreateProcess returned both owned handles and their expected IDs.
        let pid = unsafe { GetProcessId(raw(&child.process)) };
        if pid == 0 {
            return Err(io::Error::last_os_error());
        }
        if pid != information.dwProcessId {
            return Err(invalid("created process PID mismatch"));
        }
        let owner = unsafe { GetProcessIdOfThread(raw(thread)) };
        if owner == 0 {
            return Err(io::Error::last_os_error());
        }
        if owner != pid {
            return Err(invalid("primary thread process identity mismatch"));
        }
        let tid = unsafe { GetThreadId(raw(thread)) };
        if tid == 0 {
            return Err(io::Error::last_os_error());
        }
        if tid != information.dwThreadId {
            return Err(invalid("created primary thread ID mismatch"));
        }
        let mut member = 0;
        // SAFETY: owned process/Job handles and writable member BOOL storage.
        if unsafe { IsProcessInJob(raw(&child.process), raw(job_handle), &mut member) } == 0 {
            return Err(io::Error::last_os_error());
        }
        if member == 0 {
            return Err(invalid("atomic child Job membership not confirmed"));
        }
        Ok(())
    })();
    if let Err(error) = validation {
        let job_error = job.terminate().err();
        let kill_error = child.start_kill().err();
        // SAFETY: process remains owned during bounded synchronous cleanup wait.
        let wait = unsafe { WaitForSingleObject(raw(&child.process), 2000) };
        if wait != WAIT_OBJECT_0 {
            // Retain all handles/reactor objects rather than claiming successful cleanup.
            std::mem::forget(child);
            return Err(io::Error::other(SpawnFailure {
                outcome: JobSpawnOutcome::CleanupUnconfirmed,
                detail: format!("{error}; job={job_error:?}; kill={kill_error:?}; wait={wait}"),
            }));
        }
        // Prevent Drop from issuing another request after the real exit was observed.
        let _ = child.try_wait();
        return Err(io::Error::new(
            error.kind(),
            SpawnFailure {
                outcome: JobSpawnOutcome::CreatedExited,
                detail: error.to_string(),
            },
        ));
    }
    Ok(child)
}

// Preserve the existing pure decoder regression names; never calls the native resolver.
#[cfg(test)]
use morrow_windows_user_directories::decode_token_local_app_data;

#[cfg(test)]
mod prepared_environment_policy_tests;
#[cfg(test)]
mod qualification_environment_policy_tests;
#[cfg(test)]
mod token_folder_decoder_tests;
#[cfg(test)]
mod trusted_environment_tests;

// ============================================================================
// Opt-in Retaining Job-Assigned Process Creation, Observation, and Retirement
// ============================================================================

use std::{
    marker::PhantomData,
    os::windows::io::{AsHandle, AsRawHandle, BorrowedHandle},
};

/// Maximum explicit inherited handles allowed in `PROC_THREAD_ATTRIBUTE_HANDLE_LIST`.
pub const MAX_RETAINED_INHERITED_HANDLES: usize = 32;
/// Fixed count of standard I/O handles (`stdin`, `stdout`, `stderr`).
pub const STDIO_HANDLE_COUNT: usize = 3;
/// Fixed count of Job handles in `PROC_THREAD_ATTRIBUTE_JOB_LIST`.
pub const JOB_LIST_HANDLE_COUNT: usize = 1;
/// Finite budget for `CreateProcessW` per `RetainedJobOwner`.
pub const MAX_CREATE_PROCESS_CALLS: u8 = 1;
/// Finite budget for post-`CreateProcessW` validation per `RetainedJobOwner`.
pub const MAX_POST_CREATE_VALIDATION_CALLS: u8 = 1;
/// Finite budget for primary-thread `ResumeThread` per `RetainedJobOwner`.
pub const MAX_RESUME_THREAD_CALLS: u8 = 1;
/// Finite budget for `CloseHandle` per individual handle slot.
pub const MAX_CLOSE_CALLS_PER_HANDLE: u8 = 1;
/// Finite budget for narrow original-handle borrow operations per `RetainedJobOwner`.
pub const MAX_ORIGINAL_HANDLE_BORROWS: u32 = 32;
/// Default finite poll budget for non-blocking wait/accounting observations.
pub const DEFAULT_MAX_OBSERVATION_POLLS: u32 = 4096;
/// Upper bound on configurable non-blocking observation polls.
pub const MAX_OBSERVATION_POLLS_LIMIT: u32 = 65536;
/// Maximum UTF-16 units in a Windows command line (including terminating NUL).
pub const MAX_COMMAND_LINE_UTF16_UNITS: usize = 32767;
/// Maximum UTF-16 units in an absolute executable or working directory path.
pub const MAX_PATH_UTF16_UNITS: usize = 32767;
/// Maximum UTF-16 units in a prepared environment block.
pub const MAX_ENV_BLOCK_UTF16_UNITS: usize = 131072;
/// Maximum bytes for `LPPROC_THREAD_ATTRIBUTE_LIST` allocation.
pub const MAX_ATTRIBUTE_LIST_BYTES: usize = 65536;

/// Validated, immutable UTF-16 launch buffers prepared before native creation.
#[derive(Debug)]
pub struct PreparedChildLaunch {
    executable: Vec<u16>,
    directory: Vec<u16>,
    command: Vec<u16>,
    environment: Vec<u16>,
}

impl PreparedChildLaunch {
    /// Validate and encode executable path, working directory, MSVCRT command line,
    /// and consume the one-shot `PreparedTrustedHostEnvironment`.
    pub fn prepare(
        exe: &Path,
        args: &[String],
        cwd: &Path,
        prepared: PreparedTrustedHostEnvironment,
    ) -> io::Result<Self> {
        let executable = path_wide(exe)?;
        let directory = path_wide(cwd)?;
        let command = command_line(&executable, args)?;
        let environment = prepared.into_block();
        validate_encoded_environment_block(&environment)?;
        Ok(Self {
            executable,
            directory,
            command,
            environment,
        })
    }

    pub fn executable_wide(&self) -> &[u16] {
        &self.executable
    }

    pub fn directory_wide(&self) -> &[u16] {
        &self.directory
    }

    pub fn command_wide(&self) -> &[u16] {
        &self.command
    }

    pub fn environment_wide(&self) -> &[u16] {
        &self.environment
    }
}

pub(crate) fn validate_encoded_environment_block(block: &[u16]) -> io::Result<()> {
    if block.len() < 2 || block.len() > MAX_ENV_BLOCK_UTF16_UNITS {
        return Err(input("prepared environment block size is out of bounds"));
    }
    if block[block.len() - 1] != 0 || block[block.len() - 2] != 0 {
        return Err(input(
            "prepared environment block is missing double-NUL terminator",
        ));
    }
    if block == [0, 0] {
        return Ok(());
    }
    let body = &block[..block.len() - 2];
    for entry in body.split(|&unit| unit == 0) {
        if entry.is_empty() {
            return Err(input("prepared environment block contains empty entry"));
        }
        if char::decode_utf16(entry.iter().copied()).any(|res| res.is_err()) {
            return Err(input("prepared environment entry contains invalid UTF-16"));
        }
        let Some(eq_pos) = entry.iter().position(|&unit| unit == b'=' as u16) else {
            return Err(input("prepared environment entry is missing '=' separator"));
        };
        if eq_pos == 0 {
            return Err(input("prepared environment entry has empty key"));
        }
    }
    Ok(())
}

/// Set and read back the `HANDLE_FLAG_INHERIT` bit on a caller-owned handle.
pub fn set_owned_handle_inheritable(handle: &OwnedHandle, inherit: bool) -> io::Result<()> {
    set_inheritance(handle, inherit)
}

/// Set and read back the `HANDLE_FLAG_INHERIT` bit on a borrowed handle.
pub fn set_borrowed_handle_inheritable(
    handle: BorrowedHandle<'_>,
    inherit: bool,
) -> io::Result<()> {
    RealRetainedNativeOps.set_handle_inheritable(handle.as_raw_handle(), inherit)
}

/// Borrowed caller-owned inheritable stdio and optional bootstrap handles (`<= 32` total)
/// for atomic `PROC_THREAD_ATTRIBUTE_HANDLE_LIST` child creation.
#[derive(Clone, Copy, Debug)]
pub struct RetainedChildStdio<'a> {
    pub stdin: BorrowedHandle<'a>,
    pub stdout: BorrowedHandle<'a>,
    pub stderr: BorrowedHandle<'a>,
    pub extra_inherited: &'a [BorrowedHandle<'a>],
}

impl<'a> RetainedChildStdio<'a> {
    pub const fn new(
        stdin: BorrowedHandle<'a>,
        stdout: BorrowedHandle<'a>,
        stderr: BorrowedHandle<'a>,
    ) -> Self {
        Self {
            stdin,
            stdout,
            stderr,
            extra_inherited: &[],
        }
    }

    pub fn from_owned_handles(
        stdin: &'a OwnedHandle,
        stdout: &'a OwnedHandle,
        stderr: &'a OwnedHandle,
    ) -> Self {
        Self::new(stdin.as_handle(), stdout.as_handle(), stderr.as_handle())
    }

    pub fn with_extra_inherited(
        stdin: BorrowedHandle<'a>,
        stdout: BorrowedHandle<'a>,
        stderr: BorrowedHandle<'a>,
        extra_inherited: &'a [BorrowedHandle<'a>],
    ) -> io::Result<Self> {
        if STDIO_HANDLE_COUNT + extra_inherited.len() > MAX_RETAINED_INHERITED_HANDLES {
            return Err(input(
                "explicit inherited handle list exceeds 32-handle maximum",
            ));
        }
        Ok(Self {
            stdin,
            stdout,
            stderr,
            extra_inherited,
        })
    }
}

/// Narrow, lifetime-bound borrow of the original created child `hProcess`.
/// Cannot be constructed from a PID, JSON field, or raw integer; the handle
/// remains owned by `RetainedJobOwner` and must never be closed by the caller.
#[derive(Clone, Copy, Debug)]
pub struct OriginalProcessHandleBorrow<'a> {
    raw: HANDLE,
    _owner: PhantomData<&'a OwnedHandle>,
}

impl<'a> OriginalProcessHandleBorrow<'a> {
    pub fn raw_handle(&self) -> HANDLE {
        self.raw
    }

    pub fn raw_isize(&self) -> isize {
        self.raw as isize
    }

    pub fn as_borrowed_handle(&self) -> BorrowedHandle<'a> {
        // SAFETY: `self.raw` is a validated open kernel handle owned by `RetainedJobOwner`
        // for at least `'a`, and cannot be closed while `'a` is borrowed.
        unsafe { BorrowedHandle::borrow_raw(self.raw) }
    }
}

/// Narrow, lifetime-bound borrow of the original created child primary `hThread`.
#[derive(Clone, Copy, Debug)]
pub struct OriginalThreadHandleBorrow<'a> {
    raw: HANDLE,
    _owner: PhantomData<&'a OwnedHandle>,
}

impl<'a> OriginalThreadHandleBorrow<'a> {
    pub fn raw_handle(&self) -> HANDLE {
        self.raw
    }

    pub fn raw_isize(&self) -> isize {
        self.raw as isize
    }

    pub fn as_borrowed_handle(&self) -> BorrowedHandle<'a> {
        // SAFETY: `self.raw` is a validated open kernel handle owned by `RetainedJobOwner`
        // for at least `'a`, and cannot be closed while `'a` is borrowed.
        unsafe { BorrowedHandle::borrow_raw(self.raw) }
    }
}

/// Narrow, lifetime-bound borrow of the original `Job` handle.
#[derive(Clone, Copy, Debug)]
pub struct OriginalJobHandleBorrow<'a> {
    raw: HANDLE,
    _owner: PhantomData<&'a OwnedHandle>,
}

impl<'a> OriginalJobHandleBorrow<'a> {
    pub fn raw_handle(&self) -> HANDLE {
        self.raw
    }

    pub fn raw_isize(&self) -> isize {
        self.raw as isize
    }

    pub fn as_borrowed_handle(&self) -> BorrowedHandle<'a> {
        // SAFETY: `self.raw` is a validated open kernel handle owned by `RetainedJobOwner`
        // for at least `'a`, and cannot be closed while `'a` is borrowed.
        unsafe { BorrowedHandle::borrow_raw(self.raw) }
    }
}

/// Receipt returned only after all kernel observations, outer debt discharges,
/// and individually checked `CloseHandle` calls succeed.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct RetainedRetirementReceipt {
    pub identity: RetainedChildIdentity,
    pub exit_code: u32,
    pub kernel_observations: RetainedKernelObservations,
    pub outer_evidence: OuterLifecycleEvidence,
    pub closed_primary_thread_raw: isize,
    pub closed_process_raw: isize,
    pub closed_job_raw: isize,
}

#[cfg(test)]
#[path = "job_process_retained_tests.rs"]
mod job_process_retained_tests;
