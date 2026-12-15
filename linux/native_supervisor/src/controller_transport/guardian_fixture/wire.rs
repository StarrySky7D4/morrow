//! Guardian packet framing and descriptor transfer.

use super::*;
use subtle::ConstantTimeEq;

impl Wire {
    pub(super) fn context(&self) -> io::Result<()> {
        if self.context != std::process::id() {
            return Err(invalid("guardian fixture process changed"));
        }
        Ok(())
    }
    pub(super) fn send(
        &mut self,
        kind: u8,
        values: [u32; 8],
        rights: &[RawFd],
        fault: Option<GuardianRegistrationFault>,
    ) -> io::Result<bool> {
        self.context()?;
        if rights.len() > 5 {
            return Err(invalid("guardian ancillary budget"));
        }
        let mut bytes = Zeroizing::new([0u8; PACKET]);
        bytes[..4].copy_from_slice(b"MGW1");
        bytes[4] = 1;
        bytes[5] = self.local;
        bytes[6] = kind;
        let seq = self
            .sent
            .checked_add(1)
            .ok_or(invalid("guardian sequence exhausted"))?;
        bytes[8..16].copy_from_slice(&seq.to_le_bytes());
        bytes[16..48].copy_from_slice(&self.config.session);
        bytes[48..80].copy_from_slice(&*self.config.capability);
        for (i, v) in values.iter().enumerate() {
            bytes[80 + i * 4..84 + i * 4].copy_from_slice(&v.to_le_bytes());
        }
        if fault == Some(GuardianRegistrationFault::WrongRole) {
            bytes[5] = S;
        }
        if fault == Some(GuardianRegistrationFault::Replay) {
            bytes[8..16].copy_from_slice(&0u64.to_le_bytes());
        }
        let length = if fault == Some(GuardianRegistrationFault::Truncated) {
            PACKET - 1
        } else {
            PACKET
        };
        let mut iov = libc::iovec {
            iov_base: bytes.as_mut_ptr().cast(),
            iov_len: length,
        };
        let mut control = [0usize; 8];
        let mut msg: libc::msghdr = unsafe { std::mem::zeroed() };
        msg.msg_iov = &mut iov;
        msg.msg_iovlen = 1;
        if !rights.is_empty() {
            msg.msg_control = control.as_mut_ptr().cast();
            msg.msg_controllen = unsafe { libc::CMSG_SPACE((rights.len() * 4) as u32) } as usize;
            let header = unsafe { libc::CMSG_FIRSTHDR(&msg) };
            unsafe {
                (*header).cmsg_level = libc::SOL_SOCKET;
                (*header).cmsg_type = libc::SCM_RIGHTS;
                (*header).cmsg_len = libc::CMSG_LEN((rights.len() * 4) as u32) as usize;
                std::ptr::copy_nonoverlapping(
                    rights.as_ptr(),
                    libc::CMSG_DATA(header).cast(),
                    rights.len(),
                );
            }
        }
        let count = unsafe {
            libc::sendmsg(
                self.fd.as_raw_fd(),
                &msg,
                libc::MSG_NOSIGNAL | libc::MSG_DONTWAIT,
            )
        };
        if count < 0 {
            let e = io::Error::last_os_error();
            if matches!(
                e.kind(),
                io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
            ) {
                return Ok(false);
            }
            return Err(e);
        }
        if count as usize != length {
            return Err(invalid("guardian partial packet"));
        }
        self.sent = seq;
        Ok(true)
    }
    pub(super) fn receive(&mut self) -> io::Result<Option<Message>> {
        self.context()?;
        let mut bytes = Zeroizing::new([0u8; PACKET]);
        let mut iov = libc::iovec {
            iov_base: bytes.as_mut_ptr().cast(),
            iov_len: PACKET,
        };
        let mut control = [0usize; 8];
        let mut msg: libc::msghdr = unsafe { std::mem::zeroed() };
        msg.msg_iov = &mut iov;
        msg.msg_iovlen = 1;
        msg.msg_control = control.as_mut_ptr().cast();
        msg.msg_controllen = std::mem::size_of_val(&control);
        let count = unsafe {
            libc::recvmsg(
                self.fd.as_raw_fd(),
                &mut msg,
                libc::MSG_DONTWAIT | libc::MSG_CMSG_CLOEXEC,
            )
        };
        if count < 0 {
            let e = io::Error::last_os_error();
            if matches!(
                e.kind(),
                io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
            ) {
                return Ok(None);
            }
            return Err(e);
        }
        if count == 0 {
            return Err(io::Error::new(
                io::ErrorKind::UnexpectedEof,
                "guardian peer closed",
            ));
        }
        let mut rights = Vec::new();
        let mut bad_control = false;
        let mut h = unsafe { libc::CMSG_FIRSTHDR(&msg) };
        while !h.is_null() {
            let header = unsafe { &*h };
            let base = unsafe { libc::CMSG_LEN(0) } as usize;
            if header.cmsg_level != libc::SOL_SOCKET
                || header.cmsg_type != libc::SCM_RIGHTS
                || header.cmsg_len < base
                || (header.cmsg_len - base) % 4 != 0
            {
                bad_control = true;
                break;
            }
            let n = (header.cmsg_len - base) / 4;
            for i in 0..n {
                let fd = unsafe { *libc::CMSG_DATA(h).cast::<RawFd>().add(i) };
                rights.push(unsafe { OwnedFd::from_raw_fd(fd) });
            }
            h = unsafe { libc::CMSG_NXTHDR(&msg, h) };
        }
        // OwnedFd closes all actually delivered rights on every refusal.
        if bad_control
            || rights.len() > 5
            || msg.msg_flags & (libc::MSG_TRUNC | libc::MSG_CTRUNC) != 0
            || count as usize != PACKET
        {
            return Err(invalid("guardian truncated/ancillary packet"));
        }
        let sequence = u64::from_le_bytes(bytes[8..16].try_into().unwrap());
        if &bytes[..4] != b"MGW1"
            || bytes[4] != 1
            || bytes[5] != self.remote
            || bytes[7] != 0
            || sequence
                != self
                    .received
                    .checked_add(1)
                    .ok_or(invalid("guardian receive exhausted"))?
            || !bool::from(bytes[16..48].ct_eq(&self.config.session))
            || !bool::from(bytes[48..80].ct_eq(&*self.config.capability))
        {
            return Err(invalid("guardian role/session/capability/sequence"));
        }
        self.received = sequence;
        let mut values = [0; 8];
        for (i, v) in values.iter_mut().enumerate() {
            *v = u32::from_le_bytes(bytes[80 + i * 4..84 + i * 4].try_into().unwrap());
        }
        Ok(Some(Message {
            kind: bytes[6],
            values,
            rights,
        }))
    }
}
