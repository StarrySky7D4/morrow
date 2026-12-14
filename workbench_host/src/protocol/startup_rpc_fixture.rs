use super::{Result, Workbench, frame::ResponseTarget, respond, respond_target, wire};

// Explicitly compiled fault fixture only. No environment/run-ID switch or new wire capability.
#[doc(hidden)]
#[derive(Default)]
pub struct QualifiedStartupRpcFault {
    pub(super) consumed: bool,
}

#[derive(Debug, PartialEq, Eq)]
pub(super) struct QualifiedStartupRpcFixtureError;
impl std::fmt::Display for QualifiedStartupRpcFixtureError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("C28 qualified first PageVersioned RPC fixture failure")
    }
}
impl std::error::Error for QualifiedStartupRpcFixtureError {}

pub(super) fn startup_rpc_fixture_before_dispatch(
    fault: Option<&mut QualifiedStartupRpcFault>,
    request: &wire::request::Reader<'_>,
) -> Result<()> {
    let Some(fault) = fault else {
        return Ok(());
    };
    if !fault.consumed
        && request.get_action()? == wire::Action::PageVersioned
        && request.get_limit() == 1
    {
        // Permanent before dispatch/error allocation/encoding or any later IO failure.
        fault.consumed = true;
        return Err(Box::new(QualifiedStartupRpcFixtureError));
    }
    Ok(())
}

struct StartupRpcFixtureTarget<'a, T> {
    target: &'a mut T,
    fault: Option<&'a mut QualifiedStartupRpcFault>,
}
impl<T: ResponseTarget> ResponseTarget for StartupRpcFixtureTarget<'_, T> {
    fn response_budget(&self, action: wire::Action) -> usize {
        self.target.response_budget(action)
    }
    fn writable(&self) -> bool {
        self.target.writable()
    }
    fn warning(&self) -> Option<&str> {
        self.target.warning()
    }
    fn dispatch(
        &mut self,
        request: wire::request::Reader<'_>,
        out: wire::response::Builder<'_>,
    ) -> Result<()> {
        // respond_target -> handle -> validated_request runs before this method.
        startup_rpc_fixture_before_dispatch(self.fault.as_deref_mut(), &request)?;
        self.target.dispatch(request, out)
    }
}
pub(super) fn respond_startup_rpc_fixture_target(
    target: &mut impl ResponseTarget,
    bytes: &[u8],
    fault: Option<&mut QualifiedStartupRpcFault>,
) -> Result<Vec<u8>> {
    respond_target(&mut StartupRpcFixtureTarget { target, fault }, bytes)
}

pub(super) fn route_qualified_startup_rpc<T>(
    target: &mut T,
    bytes: &[u8],
    fault: &mut QualifiedStartupRpcFault,
    original: impl FnOnce(&mut T, &[u8]) -> Result<Vec<u8>>,
    fixture: impl FnOnce(&mut T, &[u8], &mut QualifiedStartupRpcFault) -> Result<Vec<u8>>,
) -> Result<Vec<u8>> {
    // Keep the original private-lane dispatcher; never consume the RPC fault here.
    if bytes.starts_with(crate::agent_task_discovery::MAGIC)
        || bytes.starts_with(crate::agent_product_control::MAGIC)
        || bytes.starts_with(morrow_agent_catalog_admin_v1::MAGIC)
    {
        return original(target, bytes);
    }
    fixture(target, bytes, fault)
}

// Binary/lib visibility only, compiled out normally. The production call site is
// exclusively QualificationSlot::respond_startup_rpc_fixture after original-owner checking.
#[doc(hidden)]
pub fn respond_qualified_startup_rpc_fixture(
    host: &mut Workbench,
    bytes: &[u8],
    fault: &mut QualifiedStartupRpcFault,
) -> Result<Vec<u8>> {
    route_qualified_startup_rpc(host, bytes, fault, respond, |host, bytes, fault| {
        respond_startup_rpc_fixture_target(host, bytes, Some(fault))
    })
}
