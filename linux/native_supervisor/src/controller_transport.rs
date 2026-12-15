//! Capability-authenticated inherited anonymous-pipe fixture transport.
//! It is not a public socket server, per-write PID/UID authentication, malicious
//! same-UID isolation, product authority, durable release or a message MAC.
use crate::{
    CurrentController, OriginalController, OwnedProcess, SealedExecutable, SpawnFailure, invalid,
    kernel_error,
};
use std::{
    collections::VecDeque,
    ffi::OsStr,
    fs::File,
    io::{self, Write},
    os::{
        fd::{AsRawFd, FromRawFd, OwnedFd, RawFd},
        unix::fs::{FileExt, MetadataExt},
    },
    path::Path,
    time::Duration,
};
use zeroize::Zeroizing;

mod frames;
mod guardian_fixture;
#[cfg(test)]
mod tests;

const RX_FD: RawFd = 4;
const TX_FD: RawFd = 5;
const BOOT_FD: RawFd = 6;
const CONTROLLER_FD: RawFd = 3;
const BOOT_BYTES: usize = 128;
const FRAME_PREFIX: usize = 80;
pub const MAX_CONTROL_PAYLOAD: usize = 128 * 1024;
const MAX_QUEUE_BYTES: usize = 256 * 1024 + 1024;
const MAX_QUEUED_FRAMES: usize = 8;
const POLL_BYTES: usize = 16 * 1024;
const POLL_ATTEMPTS: usize = 32;
const BOOT_SEALS: i32 = libc::F_SEAL_WRITE
    | libc::F_SEAL_GROW
    | libc::F_SEAL_SHRINK
    | libc::F_SEAL_SEAL
    | libc::F_SEAL_EXEC;

#[derive(Clone, Copy, Debug)]
pub struct ControllerLimits {
    pub heartbeat_timeout: Duration,
    pub frame_timeout: Duration,
}
impl ControllerLimits {
    fn validate(self) -> io::Result<()> {
        if !(100..=5000).contains(&self.heartbeat_timeout.as_millis())
            || !(20..=1000).contains(&self.frame_timeout.as_millis())
            || self.heartbeat_timeout.subsec_nanos() % 1_000_000 != 0
            || self.frame_timeout.subsec_nanos() % 1_000_000 != 0
        {
            return Err(invalid("controller/transport limits"));
        }
        Ok(())
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FrameKind {
    Data = 1,
    Heartbeat = 2,
    GracefulClose = 3,
    Reply = 4,
    Status = 5,
    Diagnostic = 6,
}
#[derive(Clone, Copy, PartialEq, Eq)]
enum Role {
    Controller = 1,
    Supervisor = 2,
    GuardianController = 3,
    GuardianSupervisor = 4,
}
impl Role {
    fn accepts(self, kind: FrameKind) -> bool {
        match self {
            Self::Controller => matches!(
                kind,
                FrameKind::Reply | FrameKind::Status | FrameKind::Diagnostic
            ),
            Self::Supervisor => matches!(
                kind,
                FrameKind::Data | FrameKind::Heartbeat | FrameKind::GracefulClose
            ),
            Self::GuardianController | Self::GuardianSupervisor => false,
        }
    }
    fn sends(self, kind: FrameKind) -> bool {
        match self {
            Self::Controller => Role::Supervisor.accepts(kind),
            Self::Supervisor => Role::Controller.accepts(kind),
            Self::GuardianController | Self::GuardianSupervisor => false,
        }
    }
}
/// This can only be constructed after the session/capability/sequence checks.
/// The transient capability is stripped; no raw authenticated header escapes.
pub struct AuthenticatedFrame {
    kind: FrameKind,
    sequence: u64,
    session: [u8; 32],
    payload: Zeroizing<Vec<u8>>,
}
impl AuthenticatedFrame {
    pub fn kind(&self) -> FrameKind {
        self.kind
    }
    pub fn sequence(&self) -> u64 {
        self.sequence
    }
    pub fn payload(&self) -> &[u8] {
        &self.payload
    }
    pub(crate) fn session(&self) -> &[u8; 32] {
        &self.session
    }
}
pub enum FrameRead {
    Pending,
    Frame(AuthenticatedFrame),
    Eof,
}

struct SecretConfig {
    limits: ControllerLimits,
    session: [u8; 32],
    capability: Zeroizing<[u8; 32]>,
}
pub struct ControllerFixtureLaunch {
    config: SecretConfig,
    read: OwnedFd,
    write: OwnedFd,
}
pub struct SupervisorFixtureLaunch {
    config: SecretConfig,
    read: OwnedFd,
    write: OwnedFd,
}
pub struct BoundSupervisorFixtureLaunch {
    launch: SupervisorFixtureLaunch,
    original: OriginalController,
}
/// Paired current-process endpoint and sealed supervisor launch. The endpoint
/// cannot escape before its self-only capture is revalidated and S is launched
/// by that same C. Ordinary dependent-parent-death and SIGCHLD rules apply.
pub struct CurrentControllerFixtureLaunch {
    current: CurrentController,
    controller: ControllerFixtureLaunch,
    supervisor: SupervisorFixtureLaunch,
    executable: SealedExecutable,
}
pub fn current_controller_fixture_pair(
    current: CurrentController,
    executable: SealedExecutable,
    limits: ControllerLimits,
) -> io::Result<CurrentControllerFixtureLaunch> {
    let (controller, supervisor) = fixture_channel_pair(limits)?;
    Ok(CurrentControllerFixtureLaunch {
        current,
        controller,
        supervisor,
        executable,
    })
}
impl CurrentControllerFixtureLaunch {
    pub fn spawn(
        self,
        cwd: &Path,
        args: &[&OsStr],
    ) -> Result<(CapabilityTransport, OwnedProcess), SpawnFailure> {
        let (transport, launch, original, executable) = self.prepare_current()?;
        let owner = launch
            .bind_original(original)
            .map_err(SpawnFailure::NotCreated)?
            .spawn(executable, cwd, args)?;
        Ok((transport, owner))
    }
    fn prepare_current(
        self,
    ) -> Result<
        (
            CapabilityTransport,
            SupervisorFixtureLaunch,
            OriginalController,
            SealedExecutable,
        ),
        SpawnFailure,
    > {
        // This check occurs before preparation or process creation. A inherited
        // capture in a forked process cannot become authority for its parent.
        let original = self
            .current
            .into_original()
            .map_err(SpawnFailure::NotCreated)?;
        let captured_in = original.diagnostic_pid();
        let artifact = self.executable.artifact_digest();
        let controller = self.controller;
        let reader = File::from(controller.read);
        let writer = File::from(controller.write);
        validate_pipe(&reader, libc::O_RDONLY).map_err(SpawnFailure::NotCreated)?;
        validate_pipe(&writer, libc::O_WRONLY).map_err(SpawnFailure::NotCreated)?;
        let config = controller.config;
        let transport = CapabilityTransport {
            reader: Some(reader),
            writer: Some(writer),
            session: config.session,
            capability: config.capability,
            artifact,
            role: Role::Controller,
            limits: config.limits,
            rx: Zeroizing::new(Vec::new()),
            target: 4,
            started: None,
            last_now: Duration::ZERO,
            received: 0,
            sent: 0,
            outgoing: VecDeque::new(),
            queued_bytes: 0,
            failed: false,
            eof: false,
            current_context: Some(captured_in),
        };
        Ok((transport, self.supervisor, original, self.executable))
    }
}
/// Descriptor construction is private: callers cannot feed arbitrary raw fds or
/// numeric PIDs into the original-controller handoff.
pub(crate) struct InheritedLaunch {
    pub(crate) descriptors: Vec<(RawFd, OwnedFd)>,
    orphan_supervisor: Option<SupervisorOrphanFixtureLifetime>,
}
// The only constructor is inside the guardian's typed supervisor launch below.
// It is unavailable to public/default/D launch APIs and carries no raw PID input.
struct SupervisorOrphanFixtureLifetime;
impl InheritedLaunch {
    pub(crate) fn parent_death_signal(&self) -> i32 {
        match self.orphan_supervisor {
            None => libc::SIGKILL,
            Some(SupervisorOrphanFixtureLifetime) => 0,
        }
    }
}

pub fn fixture_channel_pair(
    limits: ControllerLimits,
) -> io::Result<(ControllerFixtureLaunch, SupervisorFixtureLaunch)> {
    limits.validate()?;
    let mut session = [0u8; 32];
    let mut capability = Zeroizing::new([0u8; 32]);
    random(&mut session)?;
    random(&mut *capability)?;
    let to_supervisor = pipe()?;
    let to_controller = pipe()?;
    let controller = ControllerFixtureLaunch {
        config: SecretConfig {
            limits,
            session,
            capability: Zeroizing::new(*capability),
        },
        read: to_controller.0,
        write: to_supervisor.1,
    };
    let supervisor = SupervisorFixtureLaunch {
        config: SecretConfig {
            limits,
            session,
            capability,
        },
        read: to_supervisor.0,
        write: to_controller.1,
    };
    Ok((controller, supervisor))
}
impl ControllerFixtureLaunch {
    pub fn spawn(
        self,
        executable: SealedExecutable,
        cwd: &Path,
        args: &[&OsStr],
    ) -> Result<OwnedProcess, SpawnFailure> {
        let inherited = prepare_launch(
            self.config,
            self.read,
            self.write,
            None,
            Role::Controller,
            executable.artifact_digest(),
        )
        .map_err(SpawnFailure::NotCreated)?;
        OwnedProcess::spawn_with_inherited(executable, cwd, args, inherited)
    }
}
impl SupervisorFixtureLaunch {
    pub fn bind_original(
        self,
        original: OriginalController,
    ) -> io::Result<BoundSupervisorFixtureLaunch> {
        if original.poll_exited()? {
            return Err(invalid("original controller exited before binding"));
        }
        Ok(BoundSupervisorFixtureLaunch {
            launch: self,
            original,
        })
    }
}
impl BoundSupervisorFixtureLaunch {
    pub fn spawn(
        self,
        executable: SealedExecutable,
        cwd: &Path,
        args: &[&OsStr],
    ) -> Result<OwnedProcess, SpawnFailure> {
        let inherited = prepare_launch(
            self.launch.config,
            self.launch.read,
            self.launch.write,
            Some(self.original),
            Role::Supervisor,
            executable.artifact_digest(),
        )
        .map_err(SpawnFailure::NotCreated)?;
        OwnedProcess::spawn_with_inherited(executable, cwd, args, inherited)
    }
}
fn prepare_launch(
    config: SecretConfig,
    read: OwnedFd,
    write: OwnedFd,
    original: Option<OriginalController>,
    role: Role,
    artifact: [u8; 32],
) -> io::Result<InheritedLaunch> {
    let pid = original
        .as_ref()
        .map_or(0, OriginalController::diagnostic_pid);
    let bootstrap = bootstrap_file(&config, role, pid, artifact)?;
    let mut descriptors = vec![
        (RX_FD, duplicate_high(read.as_raw_fd())?),
        (TX_FD, duplicate_high(write.as_raw_fd())?),
        (BOOT_FD, duplicate_high(bootstrap.as_raw_fd())?),
    ];
    if let Some(original) = original {
        descriptors.push((CONTROLLER_FD, duplicate_high(original.fd().as_raw_fd())?));
    }
    Ok(InheritedLaunch {
        descriptors,
        orphan_supervisor: None,
    })
}
fn bootstrap_file(
    config: &SecretConfig,
    role: Role,
    pid: u32,
    artifact: [u8; 32],
) -> io::Result<File> {
    let mut bytes = Zeroizing::new([0u8; BOOT_BYTES]);
    bytes[..8].copy_from_slice(b"MCBOOT01");
    bytes[8] = role as u8;
    bytes[9] = 1;
    bytes[12..16].copy_from_slice(&pid.to_le_bytes());
    bytes[16..20]
        .copy_from_slice(&(config.limits.heartbeat_timeout.as_millis() as u32).to_le_bytes());
    bytes[20..24].copy_from_slice(&(config.limits.frame_timeout.as_millis() as u32).to_le_bytes());
    bytes[24..28].copy_from_slice(&(MAX_CONTROL_PAYLOAD as u32).to_le_bytes());
    bytes[32..64].copy_from_slice(&config.session);
    bytes[64..96].copy_from_slice(&*config.capability);
    bytes[96..128].copy_from_slice(&artifact);
    let fd = unsafe {
        libc::memfd_create(
            c"morrow-controller-bootstrap-v1".as_ptr(),
            libc::MFD_CLOEXEC | libc::MFD_ALLOW_SEALING | libc::MFD_NOEXEC_SEAL,
        )
    };
    if fd < 0 {
        return Err(kernel_error("memfd_create private controller bootstrap"));
    }
    let mut file = unsafe { File::from_raw_fd(fd) };
    file.write_all(&*bytes)?;
    if unsafe { libc::fchmod(fd, 0o400) } < 0
        || unsafe { libc::fcntl(fd, libc::F_ADD_SEALS, BOOT_SEALS) } < 0
    {
        return Err(kernel_error("seal private controller bootstrap"));
    }
    Ok(file)
}
/// Takes fixed role descriptors owned exclusively by this fixture process.
/// # Safety
/// Must be called exactly once after ControllerFixtureLaunch::spawn, before
/// opening/repurposing fds4/5/6 or spawning any child. This is not a raw-fd/PID
/// authority constructor and must not be used as a product bootstrap.
pub unsafe fn take_controller_fixture_transport() -> io::Result<CapabilityTransport> {
    let (transport, original) = unsafe { take_inherited(Role::Controller) }?;
    if original.is_some() {
        return Err(invalid("controller fixture received unexpected watch"));
    }
    Ok(transport)
}
/// # Safety
/// Must be called exactly once after BoundSupervisorFixtureLaunch::spawn. The
/// caller owns fixed fds3/4/5/6 exclusively. It is a sibling-fixture handoff, not
/// proof of the actual GTK-parent bootstrap or an independent product owner.
/// The typed current-controller fixture may also hand off these fixed slots;
/// its supervisor remains an ordinary child subject to SIGKILL parent death.
pub unsafe fn take_supervisor_fixture_transport()
-> io::Result<(CapabilityTransport, crate::ControllerWatch)> {
    let (transport, original) = unsafe { take_inherited(Role::Supervisor) }?;
    let watch = crate::ControllerWatch::new(
        original.ok_or(invalid("missing original controller watch"))?,
        transport.limits.heartbeat_timeout,
        transport.session,
    )?;
    Ok((transport, watch))
}
unsafe fn take_inherited(
    role: Role,
) -> io::Result<(CapabilityTransport, Option<OriginalController>)> {
    // Own the sealed bootstrap first. No caller-controlled path or PID is read.
    let bootstrap = unsafe { File::from_raw_fd(BOOT_FD) };
    cloexec(bootstrap.as_raw_fd())?;
    let metadata = bootstrap.metadata()?;
    let seals = unsafe { libc::fcntl(bootstrap.as_raw_fd(), libc::F_GET_SEALS) };
    validate_bootstrap_seals(seals)?;
    if !metadata.is_file()
        || metadata.uid() != unsafe { libc::geteuid() }
        || metadata.nlink() != 0
        || metadata.mode() & 0o7777 != 0o400
        || metadata.len() != BOOT_BYTES as u64
    {
        return Err(invalid("controller bootstrap object policy"));
    }
    let mut bytes = Zeroizing::new([0u8; BOOT_BYTES]);
    bootstrap.read_exact_at(&mut *bytes, 0)?;
    if &bytes[..8] != b"MCBOOT01"
        || bytes[8] != role as u8
        || bytes[9] != 1
        || bytes[10..12] != [0, 0]
        || bytes[28..32] != [0; 4]
        || u32::from_le_bytes(bytes[24..28].try_into().unwrap()) as usize != MAX_CONTROL_PAYLOAD
    {
        return Err(invalid("controller bootstrap role/version"));
    }
    let pid = u32::from_le_bytes(bytes[12..16].try_into().unwrap());
    if (role == Role::Controller && pid != 0) || (role == Role::Supervisor && pid == 0) {
        return Err(invalid("controller bootstrap watch role"));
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
    let session = bytes[32..64].try_into().unwrap();
    let capability = Zeroizing::new(bytes[64..96].try_into().unwrap());
    let artifact = bytes[96..128].try_into().unwrap();
    let read = unsafe { File::from_raw_fd(RX_FD) };
    let write = unsafe { File::from_raw_fd(TX_FD) };
    validate_pipe(&read, libc::O_RDONLY)?;
    validate_pipe(&write, libc::O_WRONLY)?;
    let original = if role == Role::Supervisor {
        let fd = unsafe { OwnedFd::from_raw_fd(CONTROLLER_FD) };
        cloexec(fd.as_raw_fd())?;
        Some(unsafe { OriginalController::from_inherited(fd, pid) }?)
    } else {
        None
    };
    Ok((
        CapabilityTransport {
            reader: Some(read),
            writer: Some(write),
            session,
            capability,
            artifact,
            role,
            limits,
            rx: Zeroizing::new(Vec::new()),
            target: 4,
            started: None,
            last_now: Duration::ZERO,
            received: 0,
            sent: 0,
            outgoing: VecDeque::new(),
            queued_bytes: 0,
            failed: false,
            eof: false,
            current_context: None,
        },
        original,
    ))
}
fn validate_bootstrap_seals(seals: i32) -> io::Result<()> {
    if seals < 0 {
        return Err(kernel_error("F_GET_SEALS controller bootstrap"));
    }
    if seals & BOOT_SEALS != BOOT_SEALS {
        return Err(invalid("controller bootstrap seal policy"));
    }
    Ok(())
}
fn validate_pipe(file: &File, access: i32) -> io::Result<()> {
    cloexec(file.as_raw_fd())?;
    let metadata = file.metadata()?;
    let flags = unsafe { libc::fcntl(file.as_raw_fd(), libc::F_GETFL) };
    if metadata.mode() & libc::S_IFMT != libc::S_IFIFO
        || metadata.uid() != unsafe { libc::geteuid() }
        || flags < 0
        || flags & libc::O_ACCMODE != access
        || flags & libc::O_NONBLOCK == 0
    {
        return Err(invalid("controller pipe direction/object policy"));
    }
    Ok(())
}
fn cloexec(fd: RawFd) -> io::Result<()> {
    let flags = unsafe { libc::fcntl(fd, libc::F_GETFD) };
    if flags < 0 || unsafe { libc::fcntl(fd, libc::F_SETFD, flags | libc::FD_CLOEXEC) } < 0 {
        return Err(kernel_error("seal inherited controller role descriptor"));
    }
    Ok(())
}
pub(crate) fn duplicate_high(fd: RawFd) -> io::Result<OwnedFd> {
    let copied = unsafe { libc::fcntl(fd, libc::F_DUPFD_CLOEXEC, 16) };
    if copied < 0 {
        return Err(kernel_error("stage typed controller descriptor"));
    }
    Ok(unsafe { OwnedFd::from_raw_fd(copied) })
}
fn pipe() -> io::Result<(OwnedFd, OwnedFd)> {
    let mut fds = [-1; 2];
    if unsafe { libc::pipe2(fds.as_mut_ptr(), libc::O_CLOEXEC | libc::O_NONBLOCK) } < 0 {
        return Err(kernel_error("private nonblocking controller pipes"));
    }
    Ok(unsafe { (OwnedFd::from_raw_fd(fds[0]), OwnedFd::from_raw_fd(fds[1])) })
}
fn random(output: &mut [u8]) -> io::Result<()> {
    let mut done = 0;
    for _ in 0..8 {
        let count =
            unsafe { libc::getrandom(output[done..].as_mut_ptr().cast(), output.len() - done, 0) };
        if count < 0 {
            let error = io::Error::last_os_error();
            if error.kind() == io::ErrorKind::Interrupted {
                continue;
            }
            return Err(error);
        }
        if count == 0 {
            return Err(invalid("short controller entropy"));
        }
        done += count as usize;
        if done == output.len() {
            return Ok(());
        }
    }
    Err(invalid("bounded controller entropy failed"))
}

struct Pending {
    bytes: Zeroizing<Vec<u8>>,
    offset: usize,
    deadline: Duration,
}
/// Every syscall here is nonblocking; retained input/output bytes and work per
/// poll are capped. This type cannot mint a product owner or release proof.
pub struct CapabilityTransport {
    reader: Option<File>,
    writer: Option<File>,
    session: [u8; 32],
    capability: Zeroizing<[u8; 32]>,
    artifact: [u8; 32],
    role: Role,
    limits: ControllerLimits,
    rx: Zeroizing<Vec<u8>>,
    target: usize,
    started: Option<Duration>,
    last_now: Duration,
    received: u64,
    sent: u64,
    outgoing: VecDeque<Pending>,
    queued_bytes: usize,
    failed: bool,
    eof: bool,
    current_context: Option<u32>,
}

pub use guardian_fixture::{
    GuardianControllerFixture, GuardianControllerFixtureLaunch, GuardianEvent,
    GuardianRegistrationFault, GuardianSupervisorFixture, GuardianSupervisorProcess,
    GuardianWaitEligibility, GuardianWitness, guardian_controller_fixture_launch,
    take_guardian_controller_fixture, take_guardian_supervisor_fixture,
};
