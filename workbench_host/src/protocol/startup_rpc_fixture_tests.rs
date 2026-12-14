// Synthetic request/encoder tests only: no Workbench, Store, owner, process or OS IO.
use super::{
    Result, digest,
    frame::{ResponseTarget, validated_request},
    startup_rpc_fixture::{
        QualifiedStartupRpcFault, QualifiedStartupRpcFixtureError,
        respond_startup_rpc_fixture_target, route_qualified_startup_rpc,
        startup_rpc_fixture_before_dispatch,
    },
    wire,
};
use capnp::{
    message::{Builder, ReaderOptions},
    serialize,
};

#[derive(Default)]
struct DispatchProbe {
    calls: usize,
}
impl ResponseTarget for DispatchProbe {
    fn writable(&self) -> bool {
        true
    }
    fn warning(&self) -> Option<&str> {
        None
    }
    fn dispatch(
        &mut self,
        _: wire::request::Reader<'_>,
        mut out: wire::response::Builder<'_>,
    ) -> Result<()> {
        self.calls += 1;
        out.reborrow().init_ids(1).set(0, "synthetic-dispatch");
        Ok(())
    }
}
fn request(action: wire::Action, limit: u32, version: u16, hash: &[u8]) -> Vec<u8> {
    let mut message = Builder::new_default();
    {
        let mut r = message.init_root::<wire::request::Builder>();
        r.set_version(version);
        r.set_digest(hash);
        r.set_action(action);
        r.set_limit(limit);
    }
    serialize::write_message_to_words(&message)
}
fn response(raw: &[u8]) -> capnp::message::Reader<serialize::BufferSegments<&[u8]>> {
    let mut rest = raw;
    let result = serialize::read_message_from_flat_slice(&mut rest, ReaderOptions::new()).unwrap();
    assert!(rest.is_empty());
    result
}
#[test]
fn absent_qualification_state_never_injects() {
    let mut probe = DispatchProbe::default();
    let raw = respond_startup_rpc_fixture_target(
        &mut probe,
        &request(wire::Action::PageVersioned, 1, 1, &digest()),
        None,
    )
    .unwrap();
    let message = response(&raw);
    let r = message.get_root::<wire::response::Reader>().unwrap();
    assert!(r.get_error().unwrap().is_empty());
    assert_eq!(probe.calls, 1);
}
#[test]
fn non_page_and_other_limits_do_not_consume_once() {
    let mut probe = DispatchProbe::default();
    let mut fault = QualifiedStartupRpcFault::default();
    for (action, limit) in [
        (wire::Action::Read, 1),
        (wire::Action::PageVersioned, 0),
        (wire::Action::PageVersioned, 2),
    ] {
        let raw = respond_startup_rpc_fixture_target(
            &mut probe,
            &request(action, limit, 1, &digest()),
            Some(&mut fault),
        )
        .unwrap();
        assert!(
            response(&raw)
                .get_root::<wire::response::Reader>()
                .unwrap()
                .get_error()
                .unwrap()
                .is_empty()
        );
        assert!(!fault.consumed);
    }
    assert_eq!(probe.calls, 3);
}
#[test]
fn invalid_request_validation_does_not_consume_once() {
    let mut probe = DispatchProbe::default();
    let mut fault = QualifiedStartupRpcFault::default();
    for raw in [
        vec![],
        request(wire::Action::PageVersioned, 1, 2, &digest()),
        request(wire::Action::PageVersioned, 1, 1, &[0; 32]),
    ] {
        let reply = respond_startup_rpc_fixture_target(&mut probe, &raw, Some(&mut fault)).unwrap();
        assert!(
            !response(&reply)
                .get_root::<wire::response::Reader>()
                .unwrap()
                .get_error()
                .unwrap()
                .is_empty()
        );
        assert!(!fault.consumed);
        assert_eq!(probe.calls, 0);
    }
    let _ = respond_startup_rpc_fixture_target(
        &mut probe,
        &request(wire::Action::PageVersioned, 1, 1, &digest()),
        Some(&mut fault),
    )
    .unwrap();
    assert!(fault.consumed);
    assert_eq!(probe.calls, 0);
}
#[test]
fn first_matching_request_is_typed_and_permanently_consumed() {
    let raw = request(wire::Action::PageVersioned, 1, 1, &digest());
    let message = validated_request(&raw, 128 * 1024).unwrap();
    let request = message.get_root::<wire::request::Reader>().unwrap();
    let mut fault = QualifiedStartupRpcFault::default();
    let error = startup_rpc_fixture_before_dispatch(Some(&mut fault), &request).unwrap_err();
    assert_eq!(
        error.downcast_ref::<QualifiedStartupRpcFixtureError>(),
        Some(&QualifiedStartupRpcFixtureError)
    );
    assert!(fault.consumed);
    assert!(startup_rpc_fixture_before_dispatch(Some(&mut fault), &request).is_ok());
    assert!(fault.consumed);
}
#[test]
fn original_encoder_delivers_error_without_dispatch_then_allows_later_request() {
    let mut probe = DispatchProbe::default();
    let mut fault = QualifiedStartupRpcFault::default();
    let raw = request(wire::Action::PageVersioned, 1, 1, &digest());
    let first = respond_startup_rpc_fixture_target(&mut probe, &raw, Some(&mut fault)).unwrap();
    let message = response(&first);
    let r = message.get_root::<wire::response::Reader>().unwrap();
    assert_eq!(r.get_version(), 1);
    assert_eq!(r.get_digest().unwrap(), digest());
    assert_eq!(
        r.get_error().unwrap().to_str().unwrap(),
        QualifiedStartupRpcFixtureError.to_string()
    );
    assert!(r.get_payload().unwrap().is_empty());
    assert_eq!(r.get_ids().unwrap().len(), 0);
    assert!(fault.consumed);
    assert_eq!(probe.calls, 0);
    let second = respond_startup_rpc_fixture_target(&mut probe, &raw, Some(&mut fault)).unwrap();
    let message = response(&second);
    let r = message.get_root::<wire::response::Reader>().unwrap();
    assert!(r.get_error().unwrap().is_empty());
    assert_eq!(r.get_ids().unwrap().len(), 1);
    assert_eq!(probe.calls, 1);
    assert!(fault.consumed);
}

#[test]
fn private_magic_routes_delegate_original_without_consuming_once() {
    // This proves routing, not the native owner or private service implementations.
    let magics: [&[u8]; 3] = [
        crate::agent_task_discovery::MAGIC,
        crate::agent_product_control::MAGIC,
        morrow_agent_catalog_admin_v1::MAGIC,
    ];
    for magic in magics {
        let mut raw = magic.to_vec();
        raw.extend_from_slice(b"synthetic-route-payload");
        let mut probe = DispatchProbe::default();
        let mut fault = QualifiedStartupRpcFault::default();
        let mut original_calls = 0;
        let mut fixture_calls = 0;
        let reply = route_qualified_startup_rpc(
            &mut probe,
            &raw,
            &mut fault,
            |_, bytes| {
                original_calls += 1;
                Ok(bytes.to_vec())
            },
            |target, bytes, fault| {
                fixture_calls += 1;
                respond_startup_rpc_fixture_target(target, bytes, Some(fault))
            },
        )
        .unwrap();
        assert_eq!(reply, raw);
        assert_eq!(original_calls, 1);
        assert_eq!(fixture_calls, 0);
        assert_eq!(probe.calls, 0);
        assert!(!fault.consumed);
    }
}
#[test]
fn capnp_route_uses_original_encoder_and_consumes_once() {
    let raw = request(wire::Action::PageVersioned, 1, 1, &digest());
    let mut probe = DispatchProbe::default();
    let mut fault = QualifiedStartupRpcFault::default();
    let mut original_calls = 0;
    let mut fixture_calls = 0;
    let first = route_qualified_startup_rpc(
        &mut probe,
        &raw,
        &mut fault,
        |_, _| {
            original_calls += 1;
            Err("unexpected original private lane".into())
        },
        |target, bytes, fault| {
            fixture_calls += 1;
            respond_startup_rpc_fixture_target(target, bytes, Some(fault))
        },
    )
    .unwrap();
    let message = response(&first);
    let r = message.get_root::<wire::response::Reader>().unwrap();
    assert_eq!(r.get_version(), 1);
    assert_eq!(r.get_digest().unwrap(), digest());
    assert_eq!(
        r.get_error().unwrap().to_str().unwrap(),
        QualifiedStartupRpcFixtureError.to_string()
    );
    assert_eq!(original_calls, 0);
    assert_eq!(fixture_calls, 1);
    assert!(fault.consumed);
    assert_eq!(probe.calls, 0);
    let second = route_qualified_startup_rpc(
        &mut probe,
        &raw,
        &mut fault,
        |_, _| {
            original_calls += 1;
            Err("unexpected original private lane".into())
        },
        |target, bytes, fault| {
            fixture_calls += 1;
            respond_startup_rpc_fixture_target(target, bytes, Some(fault))
        },
    )
    .unwrap();
    assert!(
        response(&second)
            .get_root::<wire::response::Reader>()
            .unwrap()
            .get_error()
            .unwrap()
            .is_empty()
    );
    assert_eq!(original_calls, 0);
    assert_eq!(fixture_calls, 2);
    assert!(fault.consumed);
    assert_eq!(probe.calls, 1);
}
