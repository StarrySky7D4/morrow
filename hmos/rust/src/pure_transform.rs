use std::collections::BTreeSet;

use morrow_core::{
    dependency_call::{MAX_FRAME_BYTES, MAX_PAYLOAD_BYTES, Request},
    dispatch::HostRuntime,
    io,
    lifecycle::{GrantKind, InstancePhase},
    plugin_package::{DEPENDENCY_CALLS_FEATURE, DIRECTORY_REQUEST_FEATURE, Package, registry::Registry},
    runtime::MAX_MESSAGE_BYTES,
    task::{Invocation, MAX_TASK_BYTES, Transform, TransformResult},
};
use morrow_fs_directory_request_v1 as directory;
use wasmi::{Caller, Config, Engine, ExternType, Linker, Memory, Module, Store, StoreLimits, StoreLimitsBuilder, ValType};

use crate::{Result, hex};

// Same graph limits as the Windows dynamic dependency runner.
const MAX_DEPENDENCY_DEPTH: usize = 4;
const MAX_DEPENDENCY_CALLS: usize = 16;
const MAX_CALLS_PER_INVOCATION: usize = 8;

fn dependency_abi(package: &Package) -> bool {
    package.manifest().required_features.iter().any(|feature| feature == DEPENDENCY_CALLS_FEATURE)
}

pub(crate) fn validate_profile(package: &Package) -> Result<()> {
    if package.is_changes_metadata() { return Err("PluginChangesChannelRequired".into()); }
    let manifest = package.manifest();
    let dynamic = dependency_abi(package);
    if manifest.guest_abi_version != 2
        || manifest.transform_handlers.is_empty()
        || manifest.budget.as_ref().is_none_or(|budget| budget.host_calls < 2 && !dynamic)
        || !package.io_capabilities().is_empty()
        || package.io_declaration().is_some()
    {
        return Err("PureTransformPackageRequired".into());
    }
    Ok(())
}

pub(crate) fn command_profile(package: &Package) -> bool {
    let manifest = package.manifest();
    manifest.guest_abi_version == 2
        && !dependency_abi(package)
        && manifest.dependencies.is_empty()
        && manifest.budget.as_ref().is_some_and(|budget| budget.host_calls > 0)
        && !package.capabilities().is_empty()
        && package.io_capabilities().is_empty()
        && package.io_declaration().is_none()
}

type CommandExchange<'run> = &'run mut dyn FnMut(&[u8]) -> Result<Vec<u8>>;

pub(crate) enum ServiceImport { Command, Http }
type ServiceExchange<'run> = &'run mut dyn FnMut(ServiceImport, &[u8]) -> Result<Vec<u8>>;

#[derive(Clone, Copy)]
enum IoAbi {
    Standard,
    Directory,
}

impl IoAbi {
    fn module(self) -> &'static str {
        match self { Self::Standard => "morrow_io_v1", Self::Directory => directory::IMPORT_MODULE }
    }

    fn frame_limits(self) -> (usize, usize) {
        match self {
            Self::Standard => (io::MAX_FRAME_BYTES, io::MAX_FRAME_BYTES),
            Self::Directory => (directory::MAX_REQUEST_BYTES, directory::MAX_RESPONSE_BYTES),
        }
    }
}

enum Imports<'run, 'registry> {
    Isolated,
    Registered,
    Dependencies(DependencyCall<'run, 'registry>),
    Command(CommandExchange<'run>),
    Io(IoAbi, CommandExchange<'run>),
    Changes(CommandExchange<'run>),
    Service(ServiceExchange<'run>),
}

struct Exchange<'run, 'registry> {
    limits: StoreLimits,
    input: Option<Vec<u8>>,
    output: Option<Vec<u8>>,
    imports: Imports<'run, 'registry>,
    error: Option<String>,
}

fn transport_error() -> wasmi::Error { wasmi::Error::new("Pure transform task transport") }

fn guest_memory(caller: &Caller<'_, Exchange<'_, '_>>) -> std::result::Result<Memory, wasmi::Error> {
    caller.get_export("memory").and_then(|value| value.into_memory()).ok_or_else(transport_error)
}

fn read_input(mut caller: Caller<'_, Exchange<'_, '_>>, offset: u32, capacity: u32) -> std::result::Result<i32, wasmi::Error> {
    let input = caller.data_mut().input.take().ok_or_else(transport_error)?;
    if input.len() > capacity as usize { return Err(transport_error()); }
    let memory = guest_memory(&caller)?;
    if matches!(caller.data().imports, Imports::Io(IoAbi::Directory, _)) {
        const DIRECTORY_INPUT_CAPACITY: usize = 131072;
        if (capacity as usize) < DIRECTORY_INPUT_CAPACITY
            || (offset as usize).checked_add(DIRECTORY_INPUT_CAPACITY).is_none_or(|end| end > memory.data(&caller).len())
        {
            return Err(transport_error());
        }
    }
    memory.write(&mut caller, offset as usize, &input).map_err(|_| transport_error())?;
    Ok(input.len() as i32)
}

fn complete(mut caller: Caller<'_, Exchange<'_, '_>>, offset: u32, length: u32) -> std::result::Result<i32, wasmi::Error> {
    let limit = if matches!(caller.data().imports, Imports::Io(IoAbi::Directory, _)) {
        directory::MAX_RESPONSE_BYTES
    } else { MAX_TASK_BYTES };
    if length == 0 || length as usize > limit
        || caller.data().input.is_some() || caller.data().output.is_some()
    {
        return Err(transport_error());
    }
    let mut output = vec![0; length as usize];
    guest_memory(&caller)?.read(&caller, offset as usize, &mut output).map_err(|_| transport_error())?;
    caller.data_mut().output = Some(output);
    Ok(0)
}

fn exchange_input(
    caller: &Caller<'_, Exchange<'_, '_>>,
    input: u32,
    length: u32,
    output: u32,
    capacity: u32,
    limits: (usize, usize),
) -> std::result::Result<(Memory, Vec<u8>), wasmi::Error> {
    let (request_limit, response_limit) = limits;
    if caller.data().input.is_some() || caller.data().output.is_some()
        || length == 0 || length as usize > request_limit || capacity as usize != response_limit
    {
        return Err(transport_error());
    }
    let memory = guest_memory(caller)?;
    let input = input as usize;
    let output = output as usize;
    let input_end = input.checked_add(length as usize).ok_or_else(transport_error)?;
    let output_end = output.checked_add(response_limit).ok_or_else(transport_error)?;
    let data = memory.data(caller);
    if input_end > data.len() || output_end > data.len() || (input < output_end && output < input_end) {
        return Err(transport_error());
    }
    Ok((memory, data[input..input_end].to_vec()))
}

fn exchange_response(
    mut caller: Caller<'_, Exchange<'_, '_>>, memory: Memory, output: u32, capacity: u32, response: Result<Vec<u8>>,
) -> std::result::Result<i32, wasmi::Error> {
    let response = match response {
        Ok(response) => response,
        Err(error) => {
            caller.data_mut().error = Some(error);
            return Err(transport_error());
        }
    };
    if response.is_empty() || response.len() > capacity as usize { return Err(transport_error()); }
    memory.write(&mut caller, output as usize, &response).map_err(|_| transport_error())?;
    Ok(response.len() as i32)
}

fn call_dependency(
    mut caller: Caller<'_, Exchange<'_, '_>>, input: u32, length: u32, output: u32, capacity: u32,
) -> std::result::Result<i32, wasmi::Error> {
    let (memory, request) = exchange_input(&caller, input, length, output, capacity, (MAX_FRAME_BYTES, MAX_FRAME_BYTES))?;
    let Imports::Dependencies(dependency) = &mut caller.data_mut().imports else { return Err(transport_error()); };
    let response = dependency.call(&request);
    exchange_response(caller, memory, output, capacity, response)
}

fn call_command(
    mut caller: Caller<'_, Exchange<'_, '_>>, input: u32, length: u32, output: u32, capacity: u32,
) -> std::result::Result<i32, wasmi::Error> {
    let (memory, request) = exchange_input(&caller, input, length, output, capacity, (MAX_MESSAGE_BYTES, MAX_MESSAGE_BYTES))?;
    let response = match &mut caller.data_mut().imports {
        Imports::Command(dispatch) => dispatch(&request),
        Imports::Service(dispatch) => dispatch(ServiceImport::Command, &request),
        _ => return Err(transport_error()),
    };
    exchange_response(caller, memory, output, capacity, response)
}

fn call_io(
    mut caller: Caller<'_, Exchange<'_, '_>>, input: u32, length: u32, output: u32, capacity: u32,
) -> std::result::Result<i32, wasmi::Error> {
    let limits = match &caller.data().imports {
        Imports::Io(abi, _) => abi.frame_limits(),
        Imports::Service(_) => IoAbi::Standard.frame_limits(),
        _ => return Err(transport_error()),
    };
    let (memory, request) = exchange_input(&caller, input, length, output, capacity, limits)?;
    let response = match &mut caller.data_mut().imports {
        Imports::Io(_, dispatch) => dispatch(&request),
        Imports::Service(dispatch) => dispatch(ServiceImport::Http, &request),
        _ => return Err(transport_error()),
    };
    exchange_response(caller, memory, output, capacity, response)
}

fn call_changes(
    mut caller: Caller<'_, Exchange<'_, '_>>, input: u32, length: u32, output: u32, capacity: u32,
) -> std::result::Result<i32, wasmi::Error> {
    let limit = morrow_core::channel::MAX_WIRE_BYTES;
    let (memory, request) = exchange_input(&caller, input, length, output, capacity, (limit, limit))?;
    let Imports::Changes(dispatch) = &mut caller.data_mut().imports else { return Err(transport_error()); };
    let response = dispatch(&request);
    exchange_response(caller, memory, output, capacity, response)
}

struct Graph<'registry> {
    registry: &'registry Registry,
    host: &'registry mut HostRuntime,
    active: Vec<String>,
    calls: usize,
}

impl Graph<'_> {
    fn invoke(
        &mut self, runtime: &Runtime, approved: &BTreeSet<GrantKind>, task: &str,
        transform: Transform, limit: usize,
    ) -> Result<TransformResult> {
        let connection = self.host.connect_package_approved(runtime.package(), approved).map_err(crate::err)?;
        self.active.push(runtime.package().manifest().package_id.clone());
        let result = runtime.run(task, transform, limit, Some(self));
        self.active.pop();
        let live = self.host.connection_phase(&connection) == Ok(InstancePhase::Ready);
        let closed = self.host.disconnect(&connection);
        let result = result?;
        closed.map_err(crate::err)?;
        if !live { return Err("PluginInstanceClosed".into()); }
        Ok(result)
    }
}

struct DependencyCall<'run, 'registry> {
    graph: &'run mut Graph<'registry>,
    caller: &'run Package,
    task_digest: [u8; 32],
    call_ids: BTreeSet<String>,
    max_calls: usize,
}

impl DependencyCall<'_, '_> {
    fn call(&mut self, bytes: &[u8]) -> Result<Vec<u8>> {
        if self.graph.calls >= MAX_DEPENDENCY_CALLS || self.call_ids.len() >= self.max_calls
            || self.graph.active.len() > MAX_DEPENDENCY_DEPTH
        {
            return Err("PluginDependencyLimit".into());
        }
        self.graph.calls += 1;
        let request = Request::decode(bytes).map_err(|_| "PluginDependencyRequestInvalid")?;
        if !self.call_ids.insert(request.call_id().to_owned()) {
            return Err("PluginDependencyRequestInvalid".into());
        }
        let requirement = self.caller.dependency(request.slot()).map_err(|_| "PluginDependencyRequestInvalid")?;
        let (lock, package, selection) = self.graph.registry
            .resolve_dependency(&self.caller.manifest().package_id, request.slot())
            .map_err(|_| "PluginDependencyUnavailable")?;
        if lock.caller_digest != self.caller.digest() {
            return Err("PluginDependencyUnavailable".into());
        }
        if self.graph.active.contains(&lock.provider_id) {
            return Err("PluginDependencyCycle".into());
        }
        let runtime = Runtime::new(package)?;
        let task_id = format!("{}-{}", hex(&self.task_digest), self.call_ids.len());
        let transform = Transform {
            handler: requirement.handler.clone(),
            input_type: requirement.input_type.clone(),
            output_type: requirement.output_type.clone(),
            input: request.input().to_vec(),
        };
        let result = self.graph.invoke(&runtime, &selection.approved, &task_id, transform, MAX_PAYLOAD_BYTES)?;
        let TransformResult::Output(output) = result else {
            return Err("PluginDependencyProviderFailed".into());
        };
        request.encode_response(&output.type_id, &output.bytes).map_err(crate::err)
    }
}

fn runtime_error(_: impl std::fmt::Display) -> String { "PureTransformRuntimeFailed".into() }

fn compile(package: &Package) -> Result<Module> {
    let mut config = Config::default();
    config.consume_fuel(true);
    Module::new(&Engine::new(&config), package.module()).map_err(runtime_error)
}

pub(crate) fn validate_module(package: &Package) -> Result<()> {
    compile(package).map(|_| ())
}

fn imports_exchange(module: &Module) -> bool {
    module.imports().any(|item| {
        item.module() == "morrow_v1" && item.name() == "exchange"
            && matches!(item.ty(), ExternType::Func(ty)
                if ty.params() == [ValType::I32; 4] && ty.results() == [ValType::I32])
    })
}

const TASK_IMPORTS: [(&str, &str, usize); 2] = [
    ("morrow_task_v1", "read_input", 2),
    ("morrow_task_v1", "complete", 2),
];

fn exact_imports(module: &Module, expected: &[(&str, &str, usize)]) -> bool {
    let mut found = BTreeSet::new();
    for item in module.imports() {
        let Some(index) = expected.iter().position(|(namespace, name, arity)| {
            item.module() == *namespace && item.name() == *name
                && matches!(item.ty(), ExternType::Func(ty) if ty.params().len() == *arity
                    && ty.params().iter().all(|ty| *ty == ValType::I32) && ty.results() == [ValType::I32])
        }) else { return false; };
        if !found.insert(index) { return false; }
    }
    found.len() == expected.len()
}

pub(crate) struct Runtime {
    package: Package,
    module: Module,
}

impl Runtime {
    pub(crate) fn new_changes(package: Package) -> Result<Self> {
        if !package.is_changes_metadata() { return Err("PluginChangesChannelRequired".into()); }
        let module = compile(&package)?;
        let [read_input, complete] = TASK_IMPORTS;
        if !exact_imports(&module, &[read_input, complete, ("morrow_channel_v1", "call", 4)]) {
            return Err("PluginChangesGuestImports".into());
        }
        Ok(Self { package, module })
    }

    pub(crate) fn run_changes(
        &self, invocation: &Invocation, dispatch: CommandExchange<'_>,
    ) -> Result<morrow_core::task::TransformOutput> {
        let bytes = self.execute(invocation, Imports::Changes(dispatch))?;
        invocation.verify_output(&bytes).map_err(|_| "PluginChangesGuestResult".into())
    }

    pub(crate) fn new(package: Package) -> Result<Self> {
        let command_only = package.manifest().transform_handlers.is_empty();
        if command_only {
            if !command_profile(&package) { return Err("PluginCardTaskPackageRequired".into()); }
        } else {
            validate_profile(&package)?;
        }
        let module = compile(&package)?;
        let runtime = Self { package, module };
        if command_only && !runtime.supports_command() { return Err("PluginCardTaskPackageRequired".into()); }
        Ok(runtime)
    }

    pub(crate) fn package(&self) -> &Package { &self.package }

    pub(crate) fn new_http(package: Package) -> Result<Self> {
        if !crate::plugin_http_task::supports(&package) { return Err("PluginIoRuntimeUnavailable".into()); }
        Self::new_io(package).map_err(|error| {
            if error == "PluginIoGuestInvalid" { "PluginHttpGuestInvalid".into() } else { error }
        })
    }

    pub(crate) fn new_io(package: Package) -> Result<Self> {
        if package.io_declaration().is_none() || package.fs_watch_declaration().is_some() {
            return Err("PluginIoRuntimeUnavailable".into());
        }
        Self::new_io_abi(package, IoAbi::Standard)
    }

    pub(crate) fn new_directory(package: Package) -> Result<Self> {
        if !package.manifest().required_features.iter().any(|feature| feature == DIRECTORY_REQUEST_FEATURE) {
            return Err("PluginDirectoryGuestInvalid".into());
        }
        Self::new_io_abi(package, IoAbi::Directory)
    }

    fn new_io_abi(package: Package, abi: IoAbi) -> Result<Self> {
        let module = compile(&package)?;
        if !exact_imports(&module, &[TASK_IMPORTS[0], TASK_IMPORTS[1], (abi.module(), "call", 4)]) {
            return Err("PluginIoGuestInvalid".into());
        }
        Ok(Self { package, module })
    }

    pub(crate) fn new_watch(package: Package) -> Result<Self> {
        if package.fs_watch_declaration().is_none()
            || package.manifest().budget.as_ref().is_none_or(|budget| budget.host_calls < 2)
        {
            return Err("PluginWatchGuestInvalid".into());
        }
        let module = compile(&package)?;
        if !exact_imports(&module, &TASK_IMPORTS) {
            return Err("PluginWatchGuestInvalid".into());
        }
        Ok(Self { package, module })
    }

    pub(crate) fn run_watch_frame(&self, bytes: &[u8], fuel: u64) -> Result<(Vec<u8>, u64)> {
        self.execute_budgeted(bytes, Imports::Isolated, Some(fuel))
    }

    pub(crate) fn new_service(package: Package) -> Result<Self> {
        let module = compile(&package)?;
        let mut imports = TASK_IMPORTS.to_vec();
        if imports_exchange(&module) { imports.push(("morrow_v1", "exchange", 4)); }
        let io_namespace = IoAbi::Standard.module();
        if package.io_capabilities().contains(&morrow_core::plugin_package::io::IoCapability::HttpRequest)
            && module.imports().any(|item| item.module() == io_namespace && item.name() == "call")
        {
            imports.push((io_namespace, "call", 4));
        }
        if !exact_imports(&module, &imports) {
            return Err("PluginServiceGuestInvalid".into());
        }
        Ok(Self { package, module })
    }

    pub(crate) fn run_service(&self, request: &morrow_core::service::Request, dispatch: ServiceExchange<'_>) -> Result<Vec<u8>> {
        self.execute_bytes(request.bytes(), Imports::Service(dispatch))
    }

    pub(crate) fn run_io(&self, request: &io::Request, dispatch: CommandExchange<'_>) -> Result<Vec<u8>> {
        self.execute_bytes(request.bytes(), Imports::Io(IoAbi::Standard, dispatch))
    }

    pub(crate) fn run_directory(&self, request: &[u8], dispatch: CommandExchange<'_>) -> Result<Vec<u8>> {
        self.execute_bytes(request, Imports::Io(IoAbi::Directory, dispatch))
    }

    pub(crate) fn validate_command_package(package: &Package) -> Result<()> {
        if command_profile(package) && imports_exchange(&compile(package)?) { return Ok(()); }
        Err("PluginCardTaskPackageRequired".into())
    }

    pub(crate) fn supports_command(&self) -> bool {
        command_profile(&self.package) && imports_exchange(&self.module)
    }

    pub(crate) fn run_command(
        &self, invocation: &Invocation, dispatch: CommandExchange<'_>,
    ) -> Result<Vec<u8>> {
        if !self.supports_command() || invocation.command().is_none() {
            return Err("PluginCardTaskPackageRequired".into());
        }
        self.execute(invocation, Imports::Command(dispatch)).map_err(|error| {
            if error == "PureTransformRuntimeFailed" { "PluginCardTaskExecutionFailed".into() } else { error }
        })
    }

    pub(crate) fn invoke(&self, task_id: &str, transform: Transform, limit: usize) -> Result<Vec<u8>> {
        match self.run(task_id, transform, limit, None)? {
            TransformResult::Output(value) => Ok(value.bytes),
            TransformResult::Failure(_) => Err("PureTransformResultInvalid".into()),
        }
    }

    pub(crate) fn invoke_registered(
        &self, host: &mut HostRuntime, registry: &Registry, task_id: &str, transform: Transform, limit: usize,
    ) -> Result<TransformResult> {
        let selection = registry.selection(&self.package.manifest().package_id)
            .filter(|selection| selection.enabled && selection.digest == self.package.digest())
            .ok_or("PluginSelectionChanged")?;
        Graph { host, registry, active: Vec::new(), calls: 0 }
            .invoke(self, &selection.approved, task_id, transform, limit)
    }

    fn run<'run, 'registry>(
        &'run self, task_id: &str, transform: Transform, limit: usize,
        graph: Option<&'run mut Graph<'registry>>,
    ) -> Result<TransformResult> {
        let handler = self.package.transform_handler(&transform).map_err(crate::err)?;
        let budget = self.package.manifest().budget.as_ref().ok_or("PureTransformPackageRequired")?;
        let invocation = Invocation::new_transform(task_id, transform).map_err(crate::err)?;
        let imports = if dependency_abi(&self.package) {
            Imports::Dependencies(DependencyCall {
                graph: graph.ok_or("PluginDependencyUnavailable")?,
                caller: &self.package,
                task_digest: invocation.digest(),
                call_ids: BTreeSet::new(),
                max_calls: MAX_CALLS_PER_INVOCATION.min(budget.host_calls as usize),
            })
        } else if graph.is_some() {
            Imports::Registered
        } else {
            Imports::Isolated
        };
        let output = self.execute(&invocation, imports)?;
        let result = invocation.verify_transform_result(&output).map_err(crate::err)?;
        if let TransformResult::Output(value) = &result {
            if value.bytes.len() > limit.min(handler.max_output_bytes as usize) {
                return Err("PureTransformResultInvalid".into());
            }
        }
        Ok(result)
    }

    fn execute(&self, invocation: &Invocation, imports: Imports<'_, '_>) -> Result<Vec<u8>> {
        self.execute_bytes(invocation.bytes(), imports)
    }

    fn execute_bytes(&self, input: &[u8], imports: Imports<'_, '_>) -> Result<Vec<u8>> {
        self.execute_budgeted(input, imports, None).map(|(output, _)| output)
    }

    fn execute_budgeted(
        &self, input: &[u8], imports: Imports<'_, '_>, fuel: Option<u64>,
    ) -> Result<(Vec<u8>, u64)> {
        let budget = self.package.manifest().budget.as_ref().ok_or("PureTransformPackageRequired")?;
        let limits = StoreLimitsBuilder::new().memory_size(budget.memory_bytes as usize)
            .memories(1).tables(1).table_elements(1024).instances(1).build();
        let mut store = Store::new(self.module.engine(), Exchange {
            limits, input: None, output: None, imports: Imports::Isolated, error: None,
        });
        store.limiter(|state| &mut state.limits);
        store.set_fuel(fuel.unwrap_or(budget.fuel).min(budget.fuel)).map_err(runtime_error)?;
        let mut linker = Linker::new(self.module.engine());
        linker.func_wrap("morrow_task_v1", "read_input", read_input).map_err(runtime_error)?;
        linker.func_wrap("morrow_task_v1", "complete", complete).map_err(runtime_error)?;
        if !matches!(imports, Imports::Isolated | Imports::Io(..) | Imports::Changes(_)) {
            linker.func_wrap("morrow_v1", "exchange", call_command).map_err(runtime_error)?;
        }
        if matches!(imports, Imports::Changes(_)) {
            linker.func_wrap("morrow_channel_v1", "call", call_changes).map_err(runtime_error)?;
        }
        if matches!(imports, Imports::Dependencies(_)) {
            linker.func_wrap("morrow_dependency_v1", "call", call_dependency).map_err(runtime_error)?;
        }
        if let Imports::Io(abi, _) = &imports {
            linker.func_wrap(abi.module(), "call", call_io).map_err(runtime_error)?;
        } else {
            store.data_mut().input = Some(input.into());
        }
        if matches!(imports, Imports::Service(_)) {
            linker.func_wrap(IoAbi::Standard.module(), "call", call_io).map_err(runtime_error)?;
        }
        let instance = linker.instantiate_and_start(&mut store, &self.module).map_err(runtime_error)?;
        if matches!(imports, Imports::Io(..)) { store.data_mut().input = Some(input.into()); }
        store.data_mut().imports = imports;
        let run = instance.get_typed_func::<(), i32>(&store, &self.package.manifest().entrypoint).map_err(runtime_error)?;
        let status = run.call(&mut store, ()).map_err(|error| {
            store.data_mut().error.take().unwrap_or_else(|| runtime_error(error))
        })?;
        if status != 0 { return Err("PureTransformRuntimeFailed".into()); }
        let output = store.data_mut().output.take().ok_or("PureTransformRuntimeFailed")?;
        let remaining = store.get_fuel().map_err(runtime_error)?;
        Ok((output, remaining))
    }
}
