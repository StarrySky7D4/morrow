use super::*;
use subtle::ConstantTimeEq;

fn endpoints() -> (CapabilityTransport, CapabilityTransport) {
    let (controller, supervisor) = fixture_channel_pair(ControllerLimits {
        heartbeat_timeout: Duration::from_millis(500),
        frame_timeout: Duration::from_millis(100),
    })
    .unwrap();
    fn endpoint(
        config: SecretConfig,
        read: OwnedFd,
        write: OwnedFd,
        role: Role,
    ) -> CapabilityTransport {
        CapabilityTransport {
            reader: Some(File::from(read)),
            writer: Some(File::from(write)),
            session: config.session,
            capability: config.capability,
            artifact: [0; 32],
            role,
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
            current_context: None,
        }
    }
    (
        endpoint(
            controller.config,
            controller.read,
            controller.write,
            Role::Controller,
        ),
        endpoint(
            supervisor.config,
            supervisor.read,
            supervisor.write,
            Role::Supervisor,
        ),
    )
}
#[test]
fn authenticated_sequence_and_payload_are_stripped_from_private_header() {
    let (mut controller, mut supervisor) = endpoints();
    controller
        .queue(FrameKind::Heartbeat, &[], Duration::ZERO)
        .unwrap();
    controller
        .queue(FrameKind::Data, b"data", Duration::ZERO)
        .unwrap();
    assert!(controller.poll_write(Duration::ZERO).unwrap());
    let FrameRead::Frame(first) = supervisor.poll_read(Duration::ZERO).unwrap() else {
        panic!("missing heartbeat")
    };
    assert_eq!(first.kind(), FrameKind::Heartbeat);
    assert_eq!(first.sequence(), 1);
    assert!(first.payload().is_empty());
    let FrameRead::Frame(second) = supervisor.poll_read(Duration::ZERO).unwrap() else {
        panic!("missing data")
    };
    assert_eq!(second.sequence(), 2);
    assert_eq!(second.payload(), b"data");
}
#[test]
fn invalid_auth_session_version_direction_reserved_kind_and_sequence_are_refused() {
    for index in [8usize, 9, 10, 11, 20, 52, 12] {
        let (mut controller, mut supervisor) = endpoints();
        controller
            .queue(FrameKind::Heartbeat, &[], Duration::ZERO)
            .unwrap();
        let mut bytes = Zeroizing::new(controller.outgoing.front().unwrap().bytes.to_vec());
        bytes[index] ^= 0x80;
        controller
            .writer
            .as_mut()
            .unwrap()
            .write_all(&bytes)
            .unwrap();
        assert!(supervisor.poll_read(Duration::ZERO).is_err());
        assert!(!supervisor.healthy());
    }
}
#[test]
fn full_authenticated_frame_replay_is_refused() {
    let (mut controller, mut supervisor) = endpoints();
    controller
        .queue(FrameKind::Heartbeat, &[], Duration::ZERO)
        .unwrap();
    let bytes = Zeroizing::new(controller.outgoing.front().unwrap().bytes.to_vec());
    assert!(controller.poll_write(Duration::ZERO).unwrap());
    assert!(matches!(
        supervisor.poll_read(Duration::ZERO).unwrap(),
        FrameRead::Frame(_)
    ));
    controller
        .writer
        .as_mut()
        .unwrap()
        .write_all(&bytes)
        .unwrap();
    assert!(supervisor.poll_read(Duration::ZERO).is_err());
}
#[test]
fn length_budget_rejects_before_body_allocation() {
    for length in [
        0u32,
        79,
        (FRAME_PREFIX + MAX_CONTROL_PAYLOAD + 1) as u32,
        u32::MAX,
    ] {
        let (mut controller, mut supervisor) = endpoints();
        controller
            .writer
            .as_mut()
            .unwrap()
            .write_all(&length.to_le_bytes())
            .unwrap();
        assert!(supervisor.poll_read(Duration::ZERO).is_err());
        assert_eq!(supervisor.rx.len(), 4);
    }
}
#[test]
fn drip_feed_keeps_first_byte_deadline_and_partial_eof_rejects() {
    let (mut controller, mut supervisor) = endpoints();
    controller
        .writer
        .as_mut()
        .unwrap()
        .write_all(&[80])
        .unwrap();
    assert!(matches!(
        supervisor.poll_read(Duration::ZERO).unwrap(),
        FrameRead::Pending
    ));
    controller.writer.as_mut().unwrap().write_all(&[0]).unwrap();
    assert!(matches!(
        supervisor.poll_read(Duration::from_millis(99)).unwrap(),
        FrameRead::Pending
    ));
    assert!(supervisor.poll_read(Duration::from_millis(100)).is_err());
    let (mut controller, mut supervisor) = endpoints();
    controller
        .writer
        .as_mut()
        .unwrap()
        .write_all(&[80])
        .unwrap();
    controller.writer.take();
    assert!(supervisor.poll_read(Duration::ZERO).is_err());
}
#[test]
fn queue_byte_count_role_and_sequence_limits_reject_without_growth() {
    let (mut controller, _supervisor) = endpoints();
    for _ in 0..MAX_QUEUED_FRAMES {
        controller
            .queue(FrameKind::Heartbeat, &[], Duration::ZERO)
            .unwrap();
    }
    let before = controller.queued_bytes();
    assert!(
        controller
            .queue(FrameKind::Heartbeat, &[], Duration::ZERO)
            .is_err()
    );
    assert_eq!(controller.queued_bytes(), before);
    controller.retire();
    assert!(controller.io_retired());
    assert!(bool::from(controller.capability.ct_eq(&[0; 32])));
    let (mut controller, _supervisor) = endpoints();
    assert!(
        controller
            .queue(FrameKind::Status, &[], Duration::ZERO)
            .is_err()
    );
    assert_eq!(controller.queued_bytes(), 0);
    let (mut controller, _supervisor) = endpoints();
    controller.sent = u64::MAX;
    assert!(
        controller
            .queue(FrameKind::Heartbeat, &[], Duration::ZERO)
            .is_err()
    );
    assert_eq!(controller.queued_bytes(), 0);
}
#[test]
fn real_pipe_backpressure_retains_exact_partial_offset_without_replay() {
    let (mut controller, mut supervisor) = endpoints();
    let payload: Vec<u8> = (0..MAX_CONTROL_PAYLOAD).map(|i| (i % 251) as u8).collect();
    controller
        .queue(FrameKind::Data, &payload, Duration::ZERO)
        .unwrap();
    assert!(!controller.poll_write(Duration::ZERO).unwrap());
    let offset = controller.outgoing.front().unwrap().offset;
    assert!(offset > 0 && offset < FRAME_PREFIX + 4 + payload.len());
    let mut got = false;
    for _ in 0..64 {
        match supervisor.poll_read(Duration::ZERO).unwrap() {
            FrameRead::Frame(frame) => {
                assert!(frame.payload() == payload);
                got = true;
                break;
            }
            FrameRead::Pending => (),
            FrameRead::Eof => panic!("unexpected EOF"),
        }
        let _ = controller.poll_write(Duration::ZERO).unwrap();
    }
    assert!(got);
    assert_eq!(controller.queued_bytes(), 0);
}
#[test]
fn incomplete_original_write_times_out_and_explicit_retirement_is_separate() {
    let (mut controller, _supervisor) = endpoints();
    controller
        .queue(
            FrameKind::Data,
            &vec![1; MAX_CONTROL_PAYLOAD],
            Duration::ZERO,
        )
        .unwrap();
    assert!(!controller.poll_write(Duration::ZERO).unwrap());
    assert!(controller.poll_write(Duration::from_millis(100)).is_err());
    assert!(!controller.io_retired());
    controller.retire();
    assert!(controller.io_retired());
}
#[test]
fn negative_seal_query_cannot_masquerade_as_every_required_seal() {
    assert!(validate_bootstrap_seals(-1).is_err());
    assert!(validate_bootstrap_seals(0).is_err());
    assert!(validate_bootstrap_seals(libc::F_SEAL_SEAL).is_err());
    assert!(validate_bootstrap_seals(BOOT_SEALS).is_ok());
}
#[test]
fn bootstrap_is_non_executable_private_and_immutably_sealed() {
    let (controller, _supervisor) = fixture_channel_pair(ControllerLimits {
        heartbeat_timeout: Duration::from_millis(500),
        frame_timeout: Duration::from_millis(100),
    })
    .unwrap();
    let file = bootstrap_file(&controller.config, Role::Controller, 0, [0; 32]).unwrap();
    let fd = file.as_raw_fd();
    assert_eq!(unsafe { libc::pwrite(fd, b"x".as_ptr().cast(), 1, 0) }, -1);
    assert_eq!(unsafe { libc::ftruncate(fd, 0) }, -1);
    assert_eq!(unsafe { libc::fchmod(fd, 0o500) }, -1);
    assert_eq!(file.metadata().unwrap().mode() & 0o7777, 0o400);
}
