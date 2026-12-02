use morrow_core::{
    plugin_package::Package,
    task::{Invocation, MAX_TASK_BYTES, Transform, TransformResult},
};
use wasmi::{Caller, Config, Engine, Linker, Memory, Module, Store, StoreLimits, StoreLimitsBuilder};

use crate::Result;

pub(crate) fn validate_profile(package: &Package) -> Result<()> {
    let manifest = package.manifest();
    if manifest.guest_abi_version != 2
        || manifest.transform_handlers.is_empty()
        || manifest.budget.as_ref().is_none_or(|budget| budget.host_calls < 2)
        || !package.capabilities().is_empty()
        || !package.io_capabilities().is_empty()
        || !manifest.dependencies.is_empty()
        || package.io_declaration().is_some()
    {
        return Err("PureTransformPackageRequired".into());
    }
    Ok(())
}

struct Exchange {
    limits: StoreLimits,
    input: Option<Vec<u8>>,
    output: Option<Vec<u8>>,
}

fn transport_error() -> wasmi::Error { wasmi::Error::new("Pure transform task transport") }

fn guest_memory(caller: &Caller<'_, Exchange>) -> std::result::Result<Memory, wasmi::Error> {
    caller.get_export("memory").and_then(|value| value.into_memory()).ok_or_else(transport_error)
}

fn read_input(mut caller: Caller<'_, Exchange>, offset: u32, capacity: u32) -> std::result::Result<i32, wasmi::Error> {
    let input = caller.data_mut().input.take().ok_or_else(transport_error)?;
    if input.len() > capacity as usize { return Err(transport_error()); }
    guest_memory(&caller)?.write(&mut caller, offset as usize, &input).map_err(|_| transport_error())?;
    Ok(input.len() as i32)
}

fn complete(mut caller: Caller<'_, Exchange>, offset: u32, length: u32) -> std::result::Result<i32, wasmi::Error> {
    if length == 0 || length as usize > MAX_TASK_BYTES
        || caller.data().input.is_some() || caller.data().output.is_some()
    {
        return Err(transport_error());
    }
    let mut output = vec![0; length as usize];
    guest_memory(&caller)?.read(&caller, offset as usize, &mut output).map_err(|_| transport_error())?;
    caller.data_mut().output = Some(output);
    Ok(0)
}

fn runtime_error(_: impl std::fmt::Display) -> String { "PureTransformRuntimeFailed".into() }

pub(crate) struct Runtime {
    package: Package,
    module: Module,
    linker: Linker<Exchange>,
}

impl Runtime {
    pub(crate) fn new(package: Package) -> Result<Self> {
        validate_profile(&package)?;
        let mut config = Config::default();
        config.consume_fuel(true);
        let engine = Engine::new(&config);
        let module = Module::new(&engine, package.module()).map_err(runtime_error)?;
        let mut linker = Linker::new(&engine);
        linker.func_wrap("morrow_task_v1", "read_input", read_input).map_err(runtime_error)?;
        linker.func_wrap("morrow_task_v1", "complete", complete).map_err(runtime_error)?;
        Ok(Self { package, module, linker })
    }

    pub(crate) fn package(&self) -> &Package { &self.package }

    pub(crate) fn invoke(&self, task_id: &str, transform: Transform, limit: usize) -> Result<Vec<u8>> {
        match self.invoke_result(task_id, transform, limit)? {
            TransformResult::Output(value) => Ok(value.bytes),
            TransformResult::Failure(_) => Err("PureTransformResultInvalid".into()),
        }
    }

    pub(crate) fn invoke_result(&self, task_id: &str, transform: Transform, limit: usize) -> Result<TransformResult> {
        let handler = self.package.transform_handler(&transform).map_err(crate::err)?;
        let budget = self.package.manifest().budget.as_ref().ok_or("PureTransformPackageRequired")?;
        let invocation = Invocation::new_transform(task_id, transform).map_err(crate::err)?;
        let limits = StoreLimitsBuilder::new().memory_size(budget.memory_bytes as usize)
            .memories(1).tables(1).table_elements(1024).instances(1).build();
        let mut store = Store::new(self.module.engine(), Exchange {
            limits, input: Some(invocation.bytes().into()), output: None,
        });
        store.limiter(|state| &mut state.limits);
        store.set_fuel(budget.fuel).map_err(runtime_error)?;
        let instance = self.linker.instantiate_and_start(&mut store, &self.module).map_err(runtime_error)?;
        let run = instance.get_typed_func::<(), i32>(&store, &self.package.manifest().entrypoint).map_err(runtime_error)?;
        if run.call(&mut store, ()).map_err(runtime_error)? != 0 { return Err("PureTransformRuntimeFailed".into()); }
        let output = store.data_mut().output.take().ok_or("PureTransformRuntimeFailed")?;
        let result = invocation.verify_transform_result(&output).map_err(crate::err)?;
        if let TransformResult::Output(value) = &result {
            if value.bytes.len() > limit.min(handler.max_output_bytes as usize) {
                return Err("PureTransformResultInvalid".into());
            }
        }
        Ok(result)
    }
}
