//! Win32 operations behind the retained owner. The trait also supports deterministic faults.

use super::{AttributeStorage, MAX_ATTRIBUTE_LIST_BYTES, invalid};
use std::{io, mem::size_of, ptr};
use windows_sys::Win32::{
    Foundation::*,
    System::{JobObjects::IsProcessInJob, Threading::*},
};

use windows_sys::Win32::System::JobObjects::{
    JOB_OBJECT_LIMIT_BREAKAWAY_OK, JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE,
    JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK, JOBOBJECT_BASIC_ACCOUNTING_INFORMATION,
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION, JobObjectBasicAccountingInformation,
    JobObjectExtendedLimitInformation, QueryInformationJobObject,
};

pub(crate) struct CreateProcessAtomicResult {
    pub setup_error: Option<io::Error>,
    pub create_invoked: bool,
    pub create_ok: bool,
    pub create_last_error: Option<u32>,
    pub cleanup_error: Option<io::Error>,
}

pub(crate) trait RetainedNativeOps {
    fn verify_job_containment(&mut self, job_handle: HANDLE) -> io::Result<()>;
    fn job_active_processes(&mut self, job_handle: HANDLE) -> io::Result<u32>;
    fn handle_inheritable(&mut self, handle: HANDLE) -> io::Result<bool>;
    fn set_handle_inheritable(&mut self, handle: HANDLE, inherit: bool) -> io::Result<()>;
    fn create_process_atomic(
        &mut self,
        executable: &[u16],
        command: &mut [u16],
        environment: &[u16],
        directory: &[u16],
        attr_storage: &mut Vec<AttributeStorage>,
        attr_initialized: &mut bool,
        attr_deleted: &mut bool,
        attr_jobs: &[HANDLE; 1],
        attr_handles: &[HANDLE],
        pi_storage: &mut PROCESS_INFORMATION,
    ) -> CreateProcessAtomicResult;
    fn process_id(&mut self, process_handle: HANDLE) -> io::Result<u32>;
    fn process_creation_filetime(&mut self, process_handle: HANDLE) -> io::Result<u64>;
    fn thread_process_id(&mut self, thread_handle: HANDLE) -> io::Result<u32>;
    fn thread_id(&mut self, thread_handle: HANDLE) -> io::Result<u32>;
    fn is_process_in_job(&mut self, process_handle: HANDLE, job_handle: HANDLE)
    -> io::Result<bool>;
    fn wait_handle_signaled_nonblocking(&mut self, handle: HANDLE) -> io::Result<bool>;
    fn process_exit_code(&mut self, process_handle: HANDLE) -> io::Result<u32>;
    fn resume_thread(&mut self, thread_handle: HANDLE) -> Result<u32, u32>;
    fn close_handle(&mut self, handle: HANDLE) -> io::Result<()>;
}

pub(crate) struct RealRetainedNativeOps;

impl RetainedNativeOps for RealRetainedNativeOps {
    fn verify_job_containment(&mut self, job_handle: HANDLE) -> io::Result<()> {
        if job_handle.is_null() || job_handle == INVALID_HANDLE_VALUE || (job_handle as isize) <= 0
        {
            return Err(invalid("invalid Job handle in retained owner"));
        }
        if self.handle_inheritable(job_handle)? {
            return Err(invalid("Job handle became inheritable"));
        }
        let mut limits = JOBOBJECT_EXTENDED_LIMIT_INFORMATION::default();
        let mut returned = 0;
        // SAFETY: limits and returned are writable, correctly sized storage.
        if unsafe {
            QueryInformationJobObject(
                job_handle,
                JobObjectExtendedLimitInformation,
                (&mut limits as *mut JOBOBJECT_EXTENDED_LIMIT_INFORMATION).cast(),
                size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32,
                &mut returned,
            )
        } == 0
        {
            return Err(io::Error::last_os_error());
        }
        if returned != size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32 {
            return Err(invalid("incomplete Job limit readback"));
        }
        let flags = limits.BasicLimitInformation.LimitFlags;
        if flags & JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE == 0
            || flags & (JOB_OBJECT_LIMIT_BREAKAWAY_OK | JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK) != 0
            || flags != JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        {
            return Err(invalid(
                "Job limit readback does not match requested containment",
            ));
        }
        Ok(())
    }

    fn job_active_processes(&mut self, job_handle: HANDLE) -> io::Result<u32> {
        let mut accounting = JOBOBJECT_BASIC_ACCOUNTING_INFORMATION::default();
        let mut returned = 0;
        // SAFETY: accounting and returned are writable, correctly sized storage.
        if unsafe {
            QueryInformationJobObject(
                job_handle,
                JobObjectBasicAccountingInformation,
                (&mut accounting as *mut JOBOBJECT_BASIC_ACCOUNTING_INFORMATION).cast(),
                size_of::<JOBOBJECT_BASIC_ACCOUNTING_INFORMATION>() as u32,
                &mut returned,
            )
        } == 0
        {
            return Err(io::Error::last_os_error());
        }
        if returned != size_of::<JOBOBJECT_BASIC_ACCOUNTING_INFORMATION>() as u32 {
            return Err(invalid("incomplete Job accounting readback"));
        }
        Ok(accounting.ActiveProcesses)
    }

    fn handle_inheritable(&mut self, handle: HANDLE) -> io::Result<bool> {
        let mut flags = 0;
        // SAFETY: flags is writable DWORD storage; Windows validates handle.
        if unsafe { GetHandleInformation(handle, &mut flags) } == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(flags & HANDLE_FLAG_INHERIT != 0)
    }

    fn set_handle_inheritable(&mut self, handle: HANDLE, inherit: bool) -> io::Result<()> {
        // SAFETY: only the handle's inheritance flag is modified.
        if unsafe {
            SetHandleInformation(
                handle,
                HANDLE_FLAG_INHERIT,
                if inherit { HANDLE_FLAG_INHERIT } else { 0 },
            )
        } == 0
        {
            return Err(io::Error::last_os_error());
        }
        if self.handle_inheritable(handle)? != inherit {
            return Err(invalid(
                "stdio/process handle inheritance readback mismatch",
            ));
        }
        Ok(())
    }

    fn create_process_atomic(
        &mut self,
        executable: &[u16],
        command: &mut [u16],
        environment: &[u16],
        directory: &[u16],
        attr_storage: &mut Vec<AttributeStorage>,
        attr_initialized: &mut bool,
        attr_deleted: &mut bool,
        attr_jobs: &[HANDLE; 1],
        attr_handles: &[HANDLE],
        pi_storage: &mut PROCESS_INFORMATION,
    ) -> CreateProcessAtomicResult {
        let mut size = 0;
        // SAFETY: null buffer queries the required attribute list byte size.
        let sizing_ok =
            unsafe { InitializeProcThreadAttributeList(ptr::null_mut(), 2, 0, &mut size) };
        let sizing_err = io::Error::last_os_error();
        if sizing_ok != 0
            || sizing_err.raw_os_error() != Some(ERROR_INSUFFICIENT_BUFFER as i32)
            || size == 0
            || size > MAX_ATTRIBUTE_LIST_BYTES
        {
            return CreateProcessAtomicResult {
                setup_error: Some(invalid("could not size process attribute list")),
                create_invoked: false,
                create_ok: false,
                create_last_error: None,
                cleanup_error: None,
            };
        }
        attr_storage.clear();
        attr_storage.resize(size.div_ceil(16), AttributeStorage([0; 16]));
        let list_ptr: LPPROC_THREAD_ATTRIBUTE_LIST = attr_storage.as_mut_ptr().cast();
        // SAFETY: attr_storage is 16-byte aligned and at least `size` bytes.
        if unsafe { InitializeProcThreadAttributeList(list_ptr, 2, 0, &mut size) } == 0 {
            return CreateProcessAtomicResult {
                setup_error: Some(io::Error::last_os_error()),
                create_invoked: false,
                create_ok: false,
                create_last_error: None,
                cleanup_error: None,
            };
        }
        *attr_initialized = true;
        *attr_deleted = false;

        // SAFETY: attr_jobs is stored in `RetainedJobOwner` and outlives DeleteProcThreadAttributeList.
        let job_attr_ok = unsafe {
            UpdateProcThreadAttribute(
                list_ptr,
                0,
                PROC_THREAD_ATTRIBUTE_JOB_LIST as usize,
                attr_jobs.as_ptr().cast(),
                size_of::<[HANDLE; 1]>(),
                ptr::null_mut(),
                ptr::null(),
            )
        } != 0;
        if !job_attr_ok {
            let err = io::Error::last_os_error();
            // SAFETY: list_ptr was initialized above.
            unsafe { DeleteProcThreadAttributeList(list_ptr) };
            *attr_initialized = false;
            *attr_deleted = true;
            return CreateProcessAtomicResult {
                setup_error: Some(err),
                create_invoked: false,
                create_ok: false,
                create_last_error: None,
                cleanup_error: None,
            };
        }

        // SAFETY: attr_handles is stored in `RetainedJobOwner` and outlives DeleteProcThreadAttributeList.
        let handle_attr_ok = unsafe {
            UpdateProcThreadAttribute(
                list_ptr,
                0,
                PROC_THREAD_ATTRIBUTE_HANDLE_LIST as usize,
                attr_handles.as_ptr().cast(),
                std::mem::size_of_val(attr_handles),
                ptr::null_mut(),
                ptr::null(),
            )
        } != 0;
        if !handle_attr_ok {
            let err = io::Error::last_os_error();
            // SAFETY: list_ptr was initialized above.
            unsafe { DeleteProcThreadAttributeList(list_ptr) };
            *attr_initialized = false;
            *attr_deleted = true;
            return CreateProcessAtomicResult {
                setup_error: Some(err),
                create_invoked: false,
                create_ok: false,
                create_last_error: None,
                cleanup_error: None,
            };
        }

        let mut startup = STARTUPINFOEXW::default();
        startup.StartupInfo.cb = size_of::<STARTUPINFOEXW>() as u32;
        startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
        startup.StartupInfo.hStdInput = attr_handles[0];
        startup.StartupInfo.hStdOutput = attr_handles[1];
        startup.StartupInfo.hStdError = attr_handles[2];
        startup.lpAttributeList = list_ptr;

        // SAFETY: all input buffers and attribute arrays remain live for the call,
        // and outputs are written directly into the preinstalled `pi_storage` slot.
        let create_ok = unsafe {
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
                pi_storage,
            )
        } != 0;
        let create_last_error = if create_ok {
            None
        } else {
            Some(unsafe { GetLastError() })
        };

        // SAFETY: list_ptr was initialized and CreateProcessW has returned.
        unsafe { DeleteProcThreadAttributeList(list_ptr) };
        *attr_initialized = false;
        *attr_deleted = true;

        CreateProcessAtomicResult {
            setup_error: None,
            create_invoked: true,
            create_ok,
            create_last_error,
            cleanup_error: None,
        }
    }

    fn process_id(&mut self, process_handle: HANDLE) -> io::Result<u32> {
        // SAFETY: caller holds the open original process handle.
        let pid = unsafe { GetProcessId(process_handle) };
        if pid == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(pid)
    }

    fn process_creation_filetime(&mut self, process_handle: HANDLE) -> io::Result<u64> {
        let mut creation = FILETIME::default();
        let mut exit = FILETIME::default();
        let mut kernel = FILETIME::default();
        let mut user = FILETIME::default();
        // SAFETY: process_handle is owned by `RetainedJobOwner` and all FILETIMEs are writable.
        if unsafe {
            GetProcessTimes(
                process_handle,
                &mut creation,
                &mut exit,
                &mut kernel,
                &mut user,
            )
        } == 0
        {
            return Err(io::Error::last_os_error());
        }
        let value = ((creation.dwHighDateTime as u64) << 32) | creation.dwLowDateTime as u64;
        if value == 0 {
            return Err(invalid("process creation identity missing"));
        }
        Ok(value)
    }

    fn thread_process_id(&mut self, thread_handle: HANDLE) -> io::Result<u32> {
        // SAFETY: caller holds the open original thread handle.
        let pid = unsafe { GetProcessIdOfThread(thread_handle) };
        if pid == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(pid)
    }

    fn thread_id(&mut self, thread_handle: HANDLE) -> io::Result<u32> {
        // SAFETY: caller holds the open original thread handle.
        let tid = unsafe { GetThreadId(thread_handle) };
        if tid == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(tid)
    }

    fn is_process_in_job(
        &mut self,
        process_handle: HANDLE,
        job_handle: HANDLE,
    ) -> io::Result<bool> {
        let mut member = 0;
        // SAFETY: both handles remain open in `RetainedJobOwner` and `member` is writable.
        if unsafe { IsProcessInJob(process_handle, job_handle, &mut member) } == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(member != 0)
    }

    fn wait_handle_signaled_nonblocking(&mut self, handle: HANDLE) -> io::Result<bool> {
        // SAFETY: zero timeout is non-blocking; handle is owned by `RetainedJobOwner`.
        match unsafe { WaitForSingleObject(handle, 0) } {
            WAIT_OBJECT_0 => Ok(true),
            WAIT_TIMEOUT => Ok(false),
            WAIT_FAILED => Err(io::Error::last_os_error()),
            _ => Err(invalid("unexpected wait result on retained handle")),
        }
    }

    fn process_exit_code(&mut self, process_handle: HANDLE) -> io::Result<u32> {
        let mut code = 0;
        // SAFETY: process_handle is owned by `RetainedJobOwner` and `code` is writable DWORD storage.
        if unsafe { GetExitCodeProcess(process_handle, &mut code) } == 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(code)
    }

    fn resume_thread(&mut self, thread_handle: HANDLE) -> Result<u32, u32> {
        // SAFETY: thread_handle is the original primary thread handle from CreateProcessW.
        let prev = unsafe { ResumeThread(thread_handle) };
        if prev == u32::MAX {
            Err(unsafe { GetLastError() })
        } else {
            Ok(prev)
        }
    }

    fn close_handle(&mut self, handle: HANDLE) -> io::Result<()> {
        // SAFETY: handle is uniquely owned by `RetainedJobOwner` and closed at most once.
        if unsafe { CloseHandle(handle) } == 0 {
            Err(io::Error::last_os_error())
        } else {
            Ok(())
        }
    }
}
