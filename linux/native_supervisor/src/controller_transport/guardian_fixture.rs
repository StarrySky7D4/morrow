//! Dedicated, process-local orphan-cleanup witness. This is not a product
//! guardian, an arbitrary descriptor owner factory, or a crash-atomic transfer.

use super::*;
use crate::{ExitObservation, OutputObservation};

#[cfg(test)]
mod tests;
mod wire;
mod witness;

const GUARD_FD: RawFd = 7;
const GUARD_BOOT: RawFd = 8;
const GUARD_PIDFD: RawFd = 9;
const SUPERVISOR_PEER: RawFd = 10;
const PACKET: usize = 112;
const G: u8 = 1;
const C: u8 = 2;
const S: u8 = 3;
const REGISTER: u8 = 1;
const ACK: u8 = 2;
const DEPENDENT_READY: u8 = 3;
const ARMED: u8 = 5;
const LATE_QUEUED: u8 = 6;
const CLEANED: u8 = 7;
const FINISH: u8 = 8;
const RETAIN_WRITER: u8 = 9;
struct Wire {
    fd: OwnedFd,
    config: SecretConfig,
    local: u8,
    remote: u8,
    context: u32,
    sent: u64,
    received: u64,
}
struct Message {
    kind: u8,
    values: [u32; 8],
    rights: Vec<OwnedFd>,
}

fn sockets() -> io::Result<(OwnedFd, OwnedFd)> {
    let mut fds = [-1; 2];
    if unsafe {
        libc::socketpair(
            libc::AF_UNIX,
            libc::SOCK_SEQPACKET | libc::SOCK_NONBLOCK | libc::SOCK_CLOEXEC,
            0,
            fds.as_mut_ptr(),
        )
    } < 0
    {
        return Err(kernel_error("guardian private socketpair"));
    }
    Ok(unsafe { (OwnedFd::from_raw_fd(fds[0]), OwnedFd::from_raw_fd(fds[1])) })
}
fn copied_config(config: &SecretConfig) -> SecretConfig {
    SecretConfig {
        limits: config.limits,
        session: config.session,
        capability: Zeroizing::new(*config.capability),
    }
}
fn wire(fd: OwnedFd, config: SecretConfig, local: u8, remote: u8) -> Wire {
    Wire {
        fd,
        config,
        local,
        remote,
        context: std::process::id(),
        sent: 0,
        received: 0,
    }
}
fn subreaper(expected: i32) -> io::Result<()> {
    let mut value = 0;
    if unsafe { libc::prctl(libc::PR_GET_CHILD_SUBREAPER, &mut value) } < 0 {
        return Err(kernel_error("inspect fixture subreaper"));
    }
    if value != expected {
        return Err(invalid("guardian fixture subreaper policy"));
    }
    Ok(())
}
// G holds this real stdio writer without ever writing it. Blocking stdio
// policy is preserved; business transport still requires O_NONBLOCK.
fn validate_output_witness(fd: RawFd) -> io::Result<()> {
    cloexec(fd)?;
    let copy = File::from(duplicate_high(fd)?);
    let metadata = copy.metadata()?;
    let flags = unsafe { libc::fcntl(fd, libc::F_GETFL) };
    if metadata.mode() & libc::S_IFMT != libc::S_IFIFO
        || metadata.uid() != unsafe { libc::geteuid() }
        || flags < 0
        || flags & libc::O_ACCMODE != libc::O_WRONLY
    {
        return Err(invalid("guardian output writer witness policy"));
    }
    Ok(())
}
pub struct GuardianControllerFixtureLaunch {
    current: CurrentController,
    executable: SealedExecutable,
    config: SecretConfig,
    guardian_c: OwnedFd,
    controller: OwnedFd,
    guardian_s: OwnedFd,
    supervisor: OwnedFd,
}
/// Caller must already be the dedicated isolated G subreaper fixture.
/// Setup itself is not performed by this API and no host settings are reset.
pub fn guardian_controller_fixture_launch(
    current: CurrentController,
    executable: SealedExecutable,
    limits: ControllerLimits,
) -> io::Result<GuardianControllerFixtureLaunch> {
    subreaper(1)?;
    limits.validate()?;
    let mut session = [0; 32];
    let mut capability = Zeroizing::new([0; 32]);
    random(&mut session)?;
    random(&mut *capability)?;
    let (guardian_c, controller) = sockets()?;
    let (guardian_s, supervisor) = sockets()?;
    Ok(GuardianControllerFixtureLaunch {
        current,
        executable,
        config: SecretConfig {
            limits,
            session,
            capability,
        },
        guardian_c,
        controller,
        guardian_s,
        supervisor,
    })
}
impl GuardianControllerFixtureLaunch {
    pub fn spawn(
        self,
        cwd: &Path,
        args: &[&OsStr],
    ) -> Result<(GuardianWitness, OwnedProcess), SpawnFailure> {
        subreaper(1).map_err(SpawnFailure::NotCreated)?;
        let original = self
            .current
            .into_original()
            .map_err(SpawnFailure::NotCreated)?;
        let artifact = self.executable.artifact_digest();
        let boot = bootstrap_file(
            &self.config,
            Role::GuardianController,
            original.diagnostic_pid(),
            artifact,
        )
        .map_err(SpawnFailure::NotCreated)?;
        let inherited = InheritedLaunch {
            descriptors: vec![
                (
                    GUARD_FD,
                    duplicate_high(self.controller.as_raw_fd())
                        .map_err(SpawnFailure::NotCreated)?,
                ),
                (
                    GUARD_BOOT,
                    duplicate_high(boot.as_raw_fd()).map_err(SpawnFailure::NotCreated)?,
                ),
                (
                    GUARD_PIDFD,
                    duplicate_high(original.fd().as_raw_fd()).map_err(SpawnFailure::NotCreated)?,
                ),
                (
                    SUPERVISOR_PEER,
                    duplicate_high(self.supervisor.as_raw_fd())
                        .map_err(SpawnFailure::NotCreated)?,
                ),
            ],
            orphan_supervisor: None,
        };
        let owner = OwnedProcess::spawn_with_inherited(self.executable, cwd, args, inherited)?;
        let c_original = match owner.original_controller() {
            Ok(original) => original,
            Err(error) => {
                return Err(SpawnFailure::Created {
                    error,
                    owner: Box::new(owner),
                });
            }
        };
        // owner is retained if post-creation reference setup fails.
        let guardian = GuardianWitness {
            controller: wire(self.guardian_c, copied_config(&self.config), G, C),
            supervisor: wire(self.guardian_s, self.config, G, S),
            original_controller: c_original,
            registered: None,
            writer_holder: None,
            output_holder: None,
        };
        Ok((guardian, owner))
    }
}
struct InheritedGuardian {
    config: SecretConfig,
    artifact: [u8; 32],
    guardian: OriginalController,
    peer: OwnedFd,
}
unsafe fn take_guardian(role: Role) -> io::Result<InheritedGuardian> {
    subreaper(0)?;
    let boot = unsafe { File::from_raw_fd(GUARD_BOOT) };
    cloexec(boot.as_raw_fd())?;
    let md = boot.metadata()?;
    validate_bootstrap_seals(unsafe { libc::fcntl(boot.as_raw_fd(), libc::F_GET_SEALS) })?;
    if !md.is_file()
        || md.uid() != unsafe { libc::geteuid() }
        || md.nlink() != 0
        || md.mode() & 0o7777 != 0o400
        || md.len() != BOOT_BYTES as u64
    {
        return Err(invalid("guardian bootstrap object"));
    }
    let mut bytes = Zeroizing::new([0u8; BOOT_BYTES]);
    boot.read_exact_at(&mut *bytes, 0)?;
    if &bytes[..8] != b"MCBOOT01"
        || bytes[8] != role as u8
        || bytes[9] != 1
        || bytes[10..12] != [0, 0]
        || bytes[28..32] != [0; 4]
        || u32::from_le_bytes(bytes[24..28].try_into().unwrap()) as usize != MAX_CONTROL_PAYLOAD
    {
        return Err(invalid("guardian bootstrap role/version"));
    }
    let limits = ControllerLimits {
        heartbeat_timeout: Duration::from_millis(u32::from_le_bytes(
            bytes[16..20].try_into().unwrap(),
        ) as u64),
        frame_timeout: Duration::from_millis(
            u32::from_le_bytes(bytes[20..24].try_into().unwrap()) as u64
        ),
    };
    limits.validate()?;
    let config = SecretConfig {
        limits,
        session: bytes[32..64].try_into().unwrap(),
        capability: Zeroizing::new(bytes[64..96].try_into().unwrap()),
    };
    let fd = unsafe { OwnedFd::from_raw_fd(GUARD_PIDFD) };
    cloexec(fd.as_raw_fd())?;
    let guardian = unsafe {
        OriginalController::from_inherited(
            fd,
            u32::from_le_bytes(bytes[12..16].try_into().unwrap()),
        )
    }?;
    let peer = unsafe { OwnedFd::from_raw_fd(GUARD_FD) };
    cloexec(peer.as_raw_fd())?;
    let mut kind = 0i32;
    let mut len = 4;
    if unsafe {
        libc::getsockopt(
            peer.as_raw_fd(),
            libc::SOL_SOCKET,
            libc::SO_TYPE,
            (&mut kind as *mut i32).cast(),
            &mut len,
        )
    } < 0
        || kind != libc::SOCK_SEQPACKET
    {
        return Err(invalid("guardian private packet socket"));
    }
    let flags = unsafe { libc::fcntl(peer.as_raw_fd(), libc::F_GETFL) };
    if flags < 0 || flags & libc::O_NONBLOCK == 0 {
        return Err(invalid("guardian nonblocking socket"));
    }
    Ok(InheritedGuardian {
        config,
        artifact: bytes[96..128].try_into().unwrap(),
        guardian,
        peer,
    })
}
pub struct GuardianControllerFixture {
    wire: Wire,
    supervisor_peer: OwnedFd,
    guardian: OriginalController,
    artifact: [u8; 32],
}
pub struct GuardianSupervisorProcess {
    owner: OwnedProcess,
    session: [u8; 32],
    controller_context: u32,
}
/// Fixed slots are owned exclusively after the typed guardian C launch.
pub unsafe fn take_guardian_controller_fixture() -> io::Result<GuardianControllerFixture> {
    let inherited = unsafe { take_guardian(Role::GuardianController) }?;
    let supervisor_peer = unsafe { OwnedFd::from_raw_fd(SUPERVISOR_PEER) };
    cloexec(supervisor_peer.as_raw_fd())?;
    Ok(GuardianControllerFixture {
        wire: wire(inherited.peer, inherited.config, C, G),
        supervisor_peer,
        guardian: inherited.guardian,
        artifact: inherited.artifact,
    })
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GuardianRegistrationFault {
    Missing,
    Extra,
    Truncated,
    WrongRole,
    Replay,
}
impl GuardianControllerFixture {
    pub fn spawn_supervisor(
        &self,
        current: CurrentController,
        executable: SealedExecutable,
        cwd: &Path,
        args: &[&OsStr],
    ) -> Result<(CapabilityTransport, GuardianSupervisorProcess), SpawnFailure> {
        self.wire.context().map_err(SpawnFailure::NotCreated)?;
        if self
            .guardian
            .poll_exited()
            .map_err(SpawnFailure::NotCreated)?
            || executable.artifact_digest() != self.artifact
        {
            return Err(SpawnFailure::NotCreated(invalid(
                "guardian launch identity/liveness",
            )));
        }
        let pair = current_controller_fixture_pair(current, executable, self.wire.config.limits)
            .map_err(SpawnFailure::NotCreated)?;
        let (transport, launch, original, executable) = pair.prepare_current()?;
        let mut inherited = prepare_launch(
            launch.config,
            launch.read,
            launch.write,
            Some(original),
            Role::Supervisor,
            self.artifact,
        )
        .map_err(SpawnFailure::NotCreated)?;
        let boot = bootstrap_file(
            &self.wire.config,
            Role::GuardianSupervisor,
            self.guardian.diagnostic_pid(),
            self.artifact,
        )
        .map_err(SpawnFailure::NotCreated)?;
        for (slot, fd) in [
            (GUARD_FD, self.supervisor_peer.as_raw_fd()),
            (GUARD_BOOT, boot.as_raw_fd()),
            (GUARD_PIDFD, self.guardian.fd().as_raw_fd()),
        ] {
            inherited
                .descriptors
                .push((slot, duplicate_high(fd).map_err(SpawnFailure::NotCreated)?));
        }
        inherited.orphan_supervisor = Some(SupervisorOrphanFixtureLifetime);
        let owner = OwnedProcess::spawn_with_inherited(executable, cwd, args, inherited)?;
        let session = transport.session;
        Ok((
            transport,
            GuardianSupervisorProcess {
                owner,
                session,
                controller_context: std::process::id(),
            },
        ))
    }
    pub fn register_supervisor(
        &mut self,
        supervisor: &GuardianSupervisorProcess,
        transport: &CapabilityTransport,
        fault: Option<GuardianRegistrationFault>,
    ) -> io::Result<bool> {
        self.wire.context()?;
        if supervisor.controller_context != std::process::id()
            || transport.current_context != Some(supervisor.controller_context)
            || transport.session != supervisor.session
            || transport.role != Role::Controller
            || transport.artifact != self.artifact
        {
            return Err(invalid("guardian supervisor/control pair changed"));
        }
        let (pidfd, stdout, stderr) = supervisor.owner.guardian_fixture_handles()?;
        let writer = transport
            .writer
            .as_ref()
            .ok_or(invalid("retired C writer"))?;
        let mut rights = vec![
            pidfd.as_raw_fd(),
            stdout.as_raw_fd(),
            stderr.as_raw_fd(),
            writer.as_raw_fd(),
        ];
        if fault == Some(GuardianRegistrationFault::Missing) {
            rights.pop();
        }
        if fault == Some(GuardianRegistrationFault::Extra) {
            rights.push(stdout.as_raw_fd());
        }
        self.wire.send(
            REGISTER,
            [supervisor.owner.pid(), std::process::id(), 0, 0, 0, 0, 0, 0],
            &rights,
            fault,
        )
    }
    pub fn poll_ack(&mut self) -> io::Result<Option<bool>> {
        let Some(m) = self.wire.receive()? else {
            return Ok(None);
        };
        if m.kind != ACK || !m.rights.is_empty() || m.values[1..] != [0; 7] || m.values[0] > 1 {
            return Err(invalid("guardian ack policy"));
        }
        Ok(Some(m.values[0] == 1))
    }
    pub fn late_queued(&mut self) -> io::Result<bool> {
        self.wire.send(LATE_QUEUED, [0; 8], &[], None)
    }
}
impl GuardianSupervisorProcess {
    pub fn pid(&self) -> u32 {
        self.owner.pid()
    }
    // Used only before the deliberate-death handoff or on rejection.
    pub fn reclaim_while_controller_live(&mut self) -> io::Result<bool> {
        if self.controller_context != std::process::id() {
            return Err(invalid(
                "guardian controller process changed before reclaim",
            ));
        }
        self.owner.terminate()?;
        self.owner.wait_bounded(Duration::from_secs(2))
    }
    pub fn output(&self) -> &OutputObservation {
        self.owner.output()
    }
}
pub struct GuardianSupervisorFixture {
    wire: Wire,
    guardian: OriginalController,
}
/// Fixed slots7/8/9 exclusively inherited through typed S-only launch.
pub unsafe fn take_guardian_supervisor_fixture() -> io::Result<GuardianSupervisorFixture> {
    let i = unsafe { take_guardian(Role::GuardianSupervisor) }?;
    Ok(GuardianSupervisorFixture {
        wire: wire(i.peer, i.config, S, G),
        guardian: i.guardian,
    })
}
impl GuardianSupervisorFixture {
    pub fn guardian_pid(&self) -> u32 {
        self.guardian.diagnostic_pid()
    }
    pub fn dependent_ready(&mut self, d: u32, c: u32) -> io::Result<bool> {
        self.wire.send(
            DEPENDENT_READY,
            [std::process::id(), c, d, self.guardian_pid(), 0, 0, 0, 0],
            &[],
            None,
        )
    }
    pub fn armed(&mut self) -> io::Result<bool> {
        self.wire.send(ARMED, [0; 8], &[], None)
    }
    pub fn cleaned(
        &mut self,
        d: u32,
        c: u32,
        late_heartbeat: u32,
        late_data: u32,
    ) -> io::Result<bool> {
        self.wire.send(
            CLEANED,
            [
                std::process::id(),
                unsafe { libc::getppid() } as u32,
                c,
                d,
                late_heartbeat,
                late_data,
                1,
                1,
            ],
            &[],
            None,
        )
    }
    pub fn retain_output_writer(&mut self, stderr: bool) -> io::Result<bool> {
        let fd = duplicate_high(if stderr { 2 } else { 1 })?;
        self.wire.send(
            RETAIN_WRITER,
            [stderr as u32, 0, 0, 0, 0, 0, 0, 0],
            &[fd.as_raw_fd()],
            None,
        )
    }
    pub fn poll_finish(&mut self) -> io::Result<Option<bool>> {
        let Some(m) = self.wire.receive()? else {
            return Ok(None);
        };
        if !m.rights.is_empty() || m.values != [0; 8] || m.kind != FINISH {
            return Err(invalid("guardian witness completion only"));
        }
        Ok(Some(true))
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GuardianWaitEligibility {
    NotChild,
    LiveChild,
    ExitedUnreaped,
}
pub enum GuardianEvent {
    Registered,
    DependentReady {
        supervisor: u32,
        controller: u32,
        dependent: u32,
        guardian: u32,
    },
    Armed,
    LateQueued,
    Cleaned {
        supervisor: u32,
        parent: u32,
        controller: u32,
        dependent: u32,
        late_heartbeat: u32,
        late_data: u32,
    },
    RetainedWriter {
        stderr: bool,
    },
}
struct ObservedSupervisor {
    object: OriginalController,
    stdout: File,
    stderr: File,
    output: OutputObservation,
    exit: Option<ExitObservation>,
    adopted: bool,
}
pub struct GuardianWitness {
    controller: Wire,
    supervisor: Wire,
    original_controller: OriginalController,
    registered: Option<ObservedSupervisor>,
    writer_holder: Option<OwnedFd>,
    output_holder: Option<OwnedFd>,
}
