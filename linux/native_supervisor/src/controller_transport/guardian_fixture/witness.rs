//! Observe registration, exit, and both output streams before reporting cleanup.

use super::*;
use std::io::Read;

impl GuardianWitness {
    pub fn poll_controller(&mut self) -> io::Result<Option<GuardianEvent>> {
        let Some(mut m) = self.controller.receive()? else {
            return Ok(None);
        };
        match m.kind {
            REGISTER => {
                if self.registered.is_some()
                    || m.rights.len() != 4
                    || m.values[0] == 0
                    || m.values[1] != self.original_controller.diagnostic_pid()
                    || m.values[2..] != [0; 6]
                {
                    return Err(invalid("guardian exact single registration"));
                }
                let held_writer = m.rights.pop().unwrap();
                let stderr = File::from(m.rights.pop().unwrap());
                let stdout = File::from(m.rights.pop().unwrap());
                let pidfd = m.rights.pop().unwrap();
                validate_pipe(&stdout, libc::O_RDONLY)?;
                validate_pipe(&stderr, libc::O_RDONLY)?;
                validate_pipe(
                    &File::from(duplicate_high(held_writer.as_raw_fd())?),
                    libc::O_WRONLY,
                )?;
                let object = unsafe { OriginalController::from_inherited(pidfd, m.values[0]) }?;
                self.registered = Some(ObservedSupervisor {
                    object,
                    stdout,
                    stderr,
                    output: OutputObservation::default(),
                    exit: None,
                    adopted: false,
                });
                self.writer_holder = Some(held_writer);
                Ok(Some(GuardianEvent::Registered))
            }
            LATE_QUEUED if m.rights.is_empty() && m.values == [0; 8] => {
                Ok(Some(GuardianEvent::LateQueued))
            }
            _ => Err(invalid("guardian controller report role")),
        }
    }
    pub fn acknowledge_registration(&mut self, accept: bool) -> io::Result<bool> {
        self.controller
            .send(ACK, [accept as u32, 0, 0, 0, 0, 0, 0, 0], &[], None)
    }
    pub fn poll_supervisor(&mut self) -> io::Result<Option<GuardianEvent>> {
        let Some(mut m) = self.supervisor.receive()? else {
            return Ok(None);
        };
        let s = self
            .registered
            .as_ref()
            .ok_or(invalid("S report before registration"))?
            .object
            .diagnostic_pid();
        if m.kind == RETAIN_WRITER
            && m.rights.len() == 1
            && m.values[0] <= 1
            && m.values[1..] == [0; 7]
        {
            // Separate G-owned output witness, never a descendant-tree claim.
            if self.writer_holder.is_none() {
                return Err(invalid("missing passive C writer"));
            }
            if self.output_holder.is_some() {
                return Err(invalid("duplicate output retention witness"));
            }
            let fd = m.rights.pop().unwrap();
            validate_output_witness(fd.as_raw_fd())?;
            // Returned via explicit separate storage, not replacing passive C writer.
            self.output_holder = Some(fd);
            return Ok(Some(GuardianEvent::RetainedWriter {
                stderr: m.values[0] == 1,
            }));
        }
        if !m.rights.is_empty() {
            return Err(invalid("unexpected guardian report rights"));
        }
        match m.kind {
            DEPENDENT_READY
                if m.values[0] == s
                    && m.values[1] == self.original_controller.diagnostic_pid()
                    && m.values[2] != 0
                    && m.values[3] == std::process::id()
                    && m.values[4..] == [0; 4] =>
            {
                Ok(Some(GuardianEvent::DependentReady {
                    supervisor: s,
                    controller: m.values[1],
                    dependent: m.values[2],
                    guardian: m.values[3],
                }))
            }
            ARMED if m.values == [0; 8] => Ok(Some(GuardianEvent::Armed)),
            CLEANED
                if m.values[0] == s
                    && m.values[1] == std::process::id()
                    && m.values[2] == self.original_controller.diagnostic_pid()
                    && m.values[6..] == [1, 1] =>
            {
                Ok(Some(GuardianEvent::Cleaned {
                    supervisor: s,
                    parent: m.values[1],
                    controller: m.values[2],
                    dependent: m.values[3],
                    late_heartbeat: m.values[4],
                    late_data: m.values[5],
                }))
            }
            _ => Err(invalid("guardian supervisor report policy")),
        }
    }
    pub fn wait_eligibility(&mut self) -> io::Result<GuardianWaitEligibility> {
        self.supervisor.context()?;
        subreaper(1)?;
        let observed = self
            .registered
            .as_mut()
            .ok_or(invalid("unregistered supervisor"))?;
        let mut info: libc::siginfo_t = unsafe { std::mem::zeroed() };
        let result = unsafe {
            libc::waitid(
                libc::P_PIDFD,
                observed.object.fd().as_raw_fd() as u32,
                &mut info,
                libc::WEXITED | libc::WNOHANG | libc::WNOWAIT,
            )
        };
        if result < 0 {
            let e = io::Error::last_os_error();
            if e.raw_os_error() == Some(libc::ECHILD) {
                return Ok(GuardianWaitEligibility::NotChild);
            }
            return Err(e);
        }
        if !self.original_controller.poll_exited()? {
            return Err(invalid("wait rights changed while original C lives"));
        }
        observed.adopted = true;
        Ok(if unsafe { info.si_pid() } == 0 {
            GuardianWaitEligibility::LiveChild
        } else {
            GuardianWaitEligibility::ExitedUnreaped
        })
    }
    pub fn acknowledge_finish(&mut self) -> io::Result<bool> {
        self.supervisor.send(FINISH, [0; 8], &[], None)
    }
    pub fn observe_supervisor(&mut self) -> io::Result<bool> {
        self.supervisor.context()?;
        let s = self
            .registered
            .as_mut()
            .ok_or(invalid("unregistered supervisor"))?;
        drain(
            &mut s.stdout,
            &mut s.output.stdout,
            &mut s.output.stdout_eof,
            &mut s.output.stdout_discarded,
        )?;
        drain(
            &mut s.stderr,
            &mut s.output.stderr,
            &mut s.output.stderr_eof,
            &mut s.output.stderr_discarded,
        )?;
        if s.exit.is_none() {
            if !s.adopted {
                return Err(invalid("no proven supervisor adoption"));
            }
            let mut info: libc::siginfo_t = unsafe { std::mem::zeroed() };
            if unsafe {
                libc::waitid(
                    libc::P_PIDFD,
                    s.object.fd().as_raw_fd() as u32,
                    &mut info,
                    libc::WEXITED | libc::WNOHANG,
                )
            } < 0
            {
                return Err(kernel_error("guardian exact S reap"));
            }
            let pid = unsafe { info.si_pid() };
            if pid != 0 {
                if pid != s.object.diagnostic_pid() as i32 {
                    return Err(invalid("guardian reaped another object"));
                }
                s.exit = Some(match info.si_code {
                    libc::CLD_EXITED => ExitObservation::Exited(unsafe { info.si_status() }),
                    libc::CLD_KILLED | libc::CLD_DUMPED => {
                        ExitObservation::Signaled(unsafe { info.si_status() })
                    }
                    _ => return Err(invalid("guardian unexpected exit")),
                });
            }
        }
        Ok(s.exit.is_some() && s.output.stdout_eof && s.output.stderr_eof)
    }
    pub fn supervisor_pid(&self) -> Option<u32> {
        self.registered.as_ref().map(|s| s.object.diagnostic_pid())
    }
    pub fn supervisor_output(&self) -> Option<&OutputObservation> {
        self.registered.as_ref().map(|s| &s.output)
    }
    pub fn supervisor_exit(&self) -> Option<ExitObservation> {
        self.registered.as_ref().and_then(|s| s.exit)
    }
    pub fn release_output_witness(&mut self) {
        self.output_holder.take();
    }
    pub fn release_passive_control_writer(&mut self) {
        self.writer_holder.take();
    }
    // Bounded failure backstop only; signaling is never reaping evidence.
    pub fn signal_registered_supervisor(&mut self) -> io::Result<()> {
        self.supervisor.context()?;
        let s = self
            .registered
            .as_ref()
            .ok_or(invalid("unregistered supervisor"))?;
        let result = unsafe {
            libc::syscall(
                libc::SYS_pidfd_send_signal,
                s.object.fd().as_raw_fd(),
                libc::SIGKILL,
                std::ptr::null::<libc::siginfo_t>(),
                0u32,
            )
        };
        if result < 0 && io::Error::last_os_error().raw_os_error() != Some(libc::ESRCH) {
            return Err(kernel_error("guardian fixture backstop signal"));
        }
        Ok(())
    }
}
pub(super) fn drain(
    file: &mut impl Read,
    retained: &mut Vec<u8>,
    eof: &mut bool,
    discarded: &mut u64,
) -> io::Result<()> {
    let mut buf = [0u8; 4096];
    let mut total = 0;
    for _ in 0..32 {
        if total >= 32 * 1024 || *eof {
            break;
        }
        let remaining = (32 * 1024 - total).min(buf.len());
        match file.read(&mut buf[..remaining]) {
            Ok(0) => *eof = true,
            Ok(n) => {
                total += n;
                let keep = n.min((64 * 1024usize).saturating_sub(retained.len()));
                retained.extend_from_slice(&buf[..keep]);
                *discarded = discarded.saturating_add((n - keep) as u64);
            }
            Err(e) if e.kind() == io::ErrorKind::WouldBlock => break,
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(e),
        }
    }
    Ok(())
}
