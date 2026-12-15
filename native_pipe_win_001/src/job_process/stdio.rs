//! Create both ends of the private child stdio pipe before launch.

use super::set_inheritance;
use crate::{descriptor, own, raw};
use std::{
    io,
    mem::size_of,
    os::windows::io::OwnedHandle,
    ptr,
    sync::atomic::{AtomicU64, Ordering},
    time::{SystemTime, UNIX_EPOCH},
};
use windows_sys::Win32::{
    Foundation::*,
    Security::SECURITY_ATTRIBUTES,
    Storage::FileSystem::*,
    System::{IO::*, Pipes::*, Threading::*},
};

static PIPE_COUNTER: AtomicU64 = AtomicU64::new(0);

pub(crate) fn stdio_pipe(parent_writes: bool) -> io::Result<(OwnedHandle, OwnedHandle)> {
    let stamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(io::Error::other)?
        .as_nanos();
    let sequence = PIPE_COUNTER.fetch_add(1, Ordering::Relaxed);
    let locator = format!(
        r"\\.\pipe\morrow-m03-job-{}-{stamp}-{sequence}",
        std::process::id()
    );
    let name: Vec<u16> = locator.encode_utf16().chain(Some(0)).collect();
    let sd = descriptor()?;
    let security = SECURITY_ATTRIBUTES {
        nLength: size_of::<SECURITY_ATTRIBUTES>() as u32,
        lpSecurityDescriptor: sd.0,
        bInheritHandle: 0,
    };
    // SAFETY: name/security are valid for the call; the returned server is owned.
    let server = own(unsafe {
        CreateNamedPipeW(
            name.as_ptr(),
            (if parent_writes {
                PIPE_ACCESS_OUTBOUND
            } else {
                PIPE_ACCESS_INBOUND
            }) | FILE_FLAG_OVERLAPPED
                | FILE_FLAG_FIRST_PIPE_INSTANCE,
            PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS,
            1,
            4096,
            4096,
            0,
            &security,
        )
    })?;
    set_inheritance(&server, false)?;
    let child_security = SECURITY_ATTRIBUTES {
        bInheritHandle: 1,
        ..security
    };
    // SAFETY: opens a synchronous client end, compatible with ordinary child stdio.
    // Only this owned client handle is intentionally inheritable.
    let client = own(unsafe {
        CreateFileW(
            name.as_ptr(),
            if parent_writes {
                GENERIC_READ
            } else {
                GENERIC_WRITE
            },
            0,
            &child_security,
            OPEN_EXISTING,
            SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION,
            ptr::null_mut(),
        )
    })?;
    set_inheritance(&client, true)?;
    // Connect after opening our own client: normally ERROR_PIPE_CONNECTED. Supply
    // valid stable OVERLAPPED/event storage even on that synchronous success path.
    let event = own(unsafe { CreateEventW(ptr::null(), 1, 0, ptr::null()) })?;
    let mut operation = Box::new(OVERLAPPED {
        hEvent: raw(&event),
        ..Default::default()
    });
    // SAFETY: server is overlapped and the stable operation/event remain owned until reap.
    if unsafe { ConnectNamedPipe(raw(&server), operation.as_mut()) } == 0 {
        let error = io::Error::last_os_error();
        if error.raw_os_error() == Some(ERROR_IO_PENDING as i32) {
            let mut transferred = 0;
            // SAFETY: wait reaps the one pending connect while its storage stays alive.
            if unsafe { GetOverlappedResult(raw(&server), operation.as_mut(), &mut transferred, 1) }
                == 0
            {
                let error = io::Error::last_os_error();
                if !matches!(error.raw_os_error(), Some(code) if code == ERROR_OPERATION_ABORTED as i32
                    || code == ERROR_BROKEN_PIPE as i32 || code == ERROR_PIPE_NOT_CONNECTED as i32)
                {
                    // An unexpected failure is not proof that the kernel released storage.
                    std::mem::forget(operation);
                    std::mem::forget(event);
                    std::mem::forget(server);
                }
                return Err(error);
            }
        } else if error.raw_os_error() != Some(ERROR_PIPE_CONNECTED as i32) {
            return Err(error);
        }
    }
    Ok((server, client))
}
