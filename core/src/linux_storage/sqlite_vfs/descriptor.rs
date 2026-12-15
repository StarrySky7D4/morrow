//! Own normal file descriptors and retire them without disturbing POSIX locks.
use crate::linux_storage::{PrivateDirectory, name, openat};
use std::{
    ffi::c_int,
    fs::File,
    io,
    os::fd::AsRawFd,
    path::Path,
    sync::{
        Mutex, OnceLock,
        atomic::{AtomicUsize, Ordering},
    },
};

pub(super) const MAX_DESCRIPTORS: usize = 64;
pub(super) static DESCRIPTORS: AtomicUsize = AtomicUsize::new(0);
pub(super) static RETIRED: OnceLock<Mutex<Vec<(File, DescriptorSlot)>>> = OnceLock::new();
#[cfg(test)]
pub(super) static ACTUAL_OPENS: AtomicUsize = AtomicUsize::new(0);

// SQLite's ordinary Unix VFS uses process-owned POSIX record locks. Closing
// ANY normal fd on the same inode drops those locks, including rejected opens.
// Never close one of our normal inode descriptors until a whole-file OFD write
// lock proves absence of conflicting POSIX locks. A failed proof retains the
// fd in a bounded pool; opens reserve capacity BEFORE the open syscall. Reap
// only when the kernel can establish the same proof. Unsupported OFD kernels
// fail closed and may retain bounded descriptors; there is no POSIX fallback.
pub(super) fn exclusive_ofd(file: &File) -> io::Result<()> {
    let lock = libc::flock {
        l_type: libc::F_WRLCK as _,
        l_whence: libc::SEEK_SET as _,
        l_start: 0,
        l_len: 0,
        l_pid: 0,
    };
    loop {
        let result = unsafe { libc::fcntl(file.as_raw_fd(), libc::F_OFD_SETLK, &lock) };
        if result == 0 {
            return Ok(());
        }
        let error = io::Error::last_os_error();
        if error.kind() != io::ErrorKind::Interrupted {
            return Err(error);
        }
    }
}
pub(super) fn reap_retired() {
    let mut retired = RETIRED
        .get_or_init(Default::default)
        .lock()
        .unwrap_or_else(|e| e.into_inner());
    let mut index = 0;
    while index < retired.len() {
        if exclusive_ofd(&retired[index].0).is_ok() {
            drop(retired.swap_remove(index));
        } else {
            index += 1;
        }
    }
}
pub(super) struct DescriptorSlot;
impl DescriptorSlot {
    fn reserve() -> io::Result<Self> {
        reap_retired();
        DESCRIPTORS
            .fetch_update(Ordering::AcqRel, Ordering::Acquire, |count| {
                (count < MAX_DESCRIPTORS).then_some(count + 1)
            })
            .map_err(|_| io::Error::from_raw_os_error(libc::EBUSY))?;
        Ok(Self)
    }
}
impl Drop for DescriptorSlot {
    fn drop(&mut self) {
        DESCRIPTORS.fetch_sub(1, Ordering::AcqRel);
    }
}
pub(super) struct Descriptor {
    file: Option<File>,
    slot: Option<DescriptorSlot>,
}
impl Descriptor {
    pub(super) fn open(dir: &PrivateDirectory, leaf: &Path, flags: c_int) -> io::Result<Self> {
        let slot = DescriptorSlot::reserve()?;
        #[cfg(test)]
        ACTUAL_OPENS.fetch_add(1, Ordering::SeqCst);
        let file = openat(
            &dir.file,
            &name(leaf)?,
            flags | libc::O_NOFOLLOW | libc::O_NONBLOCK,
            0o600,
        )?;
        Ok(Self {
            file: Some(file),
            slot: Some(slot),
        })
    }
    pub(super) fn file(&self) -> &File {
        self.file.as_ref().expect("live VFS descriptor")
    }
}
impl Drop for Descriptor {
    fn drop(&mut self) {
        if let (Some(file), Some(slot)) = (self.file.take(), self.slot.take()) {
            if exclusive_ofd(&file).is_ok() {
                drop(file);
                drop(slot);
            } else {
                RETIRED
                    .get_or_init(Default::default)
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .push((file, slot));
            }
        }
    }
}
