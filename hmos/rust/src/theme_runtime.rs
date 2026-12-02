use std::collections::BTreeMap;

use morrow_core::{
    plugin_package::Package,
    task::{Invocation, MAX_TASK_BYTES, Transform, TransformResult},
};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use wasmi::{Caller, Config, Engine, Linker, Memory, Module, Store, StoreLimits, StoreLimitsBuilder};

use crate::{Result, hex};

const DESCRIBE: &str = "theme.describe";
const ARTWORK: &str = "theme.artwork";
pub(crate) const ARTWORK_CHUNK: usize = 32 * 1024;
const ARTWORK_LIMIT: usize = 1024 * 1024;
const DESCRIPTION_LIMIT: usize = 16 * 1024;

#[derive(Serialize, Deserialize)]
pub(crate) struct ThemeTokens {
    background: String,
    surface: String,
    ink: String,
    muted: String,
    accent: String,
    secondary: String,
    line: String,
    radius: f64,
}

impl ThemeTokens {
    fn valid(&self) -> bool {
        (0.0..=32.0).contains(&self.radius)
            && [&self.background, &self.surface, &self.ink, &self.muted, &self.accent, &self.secondary, &self.line]
                .into_iter()
                .all(|value| value.len() == 7 && value.starts_with('#') && value.as_bytes()[1..].iter().all(u8::is_ascii_hexdigit))
    }
}

#[derive(Serialize, Deserialize)]
pub(crate) struct Artwork {
    pub(crate) bytes: usize,
    pub(crate) sha256: String,
    width: u32,
    height: u32,
}

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct ThemeDescription {
    schema_version: u32,
    id: String,
    name: BTreeMap<String, String>,
    description: BTreeMap<String, String>,
    caption: BTreeMap<String, String>,
    light: ThemeTokens,
    dark: ThemeTokens,
    pub(crate) artwork: Option<Artwork>,
}

impl ThemeDescription {
    fn parse(raw: &[u8], expected_id: &str) -> Result<Self> {
        if raw.len() > DESCRIPTION_LIMIT { return Err("ThemeDescriptionLimit".into()); }
        let theme: Self = serde_json::from_slice(raw).map_err(|_| "ThemeDescriptionInvalid")?;
        let valid_labels = [&theme.name, &theme.description, &theme.caption].into_iter().all(|labels| {
            labels.get("zh").is_some_and(|s| !s.is_empty())
                && labels.get("en").is_some_and(|s| !s.is_empty())
                && labels.values().all(|s| !s.contains('\0') && s.encode_utf16().count() <= 256)
        });
        if theme.schema_version != 1 || theme.id != expected_id || !valid_labels || !theme.light.valid() || !theme.dark.valid() {
            return Err("ThemeDescriptionInvalid".into());
        }
        if theme.artwork.as_ref().is_some_and(|art| {
            !(1..=ARTWORK_LIMIT).contains(&art.bytes)
                || !(1..=2048).contains(&art.width) || !(1..=2048).contains(&art.height)
                || art.sha256.len() != 64 || !art.sha256.bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
        }) {
            return Err("ThemeArtworkInvalid".into());
        }
        Ok(theme)
    }
}

pub(crate) struct ThemeRender {
    pub(crate) description: ThemeDescription,
    pub(crate) artwork: Vec<u8>,
}

fn request(handler: &str, input: Vec<u8>) -> Transform {
    let (input_type, output_type) = if handler == DESCRIBE {
        ("morrow.ui.theme.request.v1", "morrow.ui.theme.v1")
    } else {
        ("morrow.ui.theme.chunk.v1", "bytes")
    };
    Transform { handler: handler.into(), input_type: input_type.into(), output_type: output_type.into(), input }
}

pub(crate) fn validate_profile(package: &Package) -> Result<()> {
    let manifest = package.manifest();
    if manifest.guest_abi_version != 2 || !package.capabilities().is_empty()
        || !package.io_capabilities().is_empty() || !manifest.dependencies.is_empty()
        || package.io_declaration().is_some()
    {
        return Err("ThemePackageProfile".into());
    }
    package.transform_handler(&request(DESCRIBE, vec![])).map_err(|_| "ThemePackageProfile")?;
    Ok(())
}

struct Exchange {
    limits: StoreLimits,
    input: Option<Vec<u8>>,
    output: Option<Vec<u8>>,
}

fn transport_error() -> wasmi::Error { wasmi::Error::new("Theme task transport") }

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
    { return Err(transport_error()); }
    let mut output = vec![0; length as usize];
    guest_memory(&caller)?.read(&caller, offset as usize, &mut output).map_err(|_| transport_error())?;
    caller.data_mut().output = Some(output);
    Ok(0)
}

fn runtime_error(_: impl std::fmt::Display) -> String { "ThemeRuntimeFailed".into() }

struct Runtime<'a> {
    package: &'a Package,
    module: Module,
    linker: Linker<Exchange>,
}

impl<'a> Runtime<'a> {
    fn new(package: &'a Package) -> Result<Self> {
        validate_profile(package)?;
        let mut config = Config::default();
        config.consume_fuel(true);
        let engine = Engine::new(&config);
        let module = Module::new(&engine, package.module()).map_err(runtime_error)?;
        let mut linker = Linker::new(&engine);
        // These are the entire host interface for theme providers.
        linker.func_wrap("morrow_task_v1", "read_input", read_input).map_err(runtime_error)?;
        linker.func_wrap("morrow_task_v1", "complete", complete).map_err(runtime_error)?;
        Ok(Self { package, module, linker })
    }

    fn invoke(&self, transform: Transform, limit: usize) -> Result<Vec<u8>> {
        let handler = self.package.transform_handler(&transform).map_err(|_| "ThemePackageProfile")?;
        let budget = self.package.manifest().budget.as_ref().ok_or("ThemePackageProfile")?;
        if budget.host_calls < 2 { return Err("ThemePackageProfile".into()); }
        let invocation = Invocation::new_transform("theme-render", transform).map_err(|_| "ThemeTaskInvalid")?;
        let limits = StoreLimitsBuilder::new().memory_size(budget.memory_bytes as usize)
            .memories(1).tables(1).table_elements(1024).instances(1).build();
        let mut store = Store::new(self.module.engine(), Exchange {
            limits, input: Some(invocation.bytes().into()), output: None,
        });
        store.limiter(|state| &mut state.limits);
        store.set_fuel(budget.fuel).map_err(runtime_error)?;
        let instance = self.linker.instantiate_and_start(&mut store, &self.module).map_err(runtime_error)?;
        let run = instance.get_typed_func::<(), i32>(&store, &self.package.manifest().entrypoint).map_err(runtime_error)?;
        if run.call(&mut store, ()).map_err(runtime_error)? != 0 { return Err("ThemeRuntimeFailed".into()); }
        let output = store.data_mut().output.take().ok_or("ThemeRuntimeFailed")?;
        match invocation.verify_transform_result(&output).map_err(|_| "ThemeResponseInvalid")? {
            TransformResult::Output(value) if value.bytes.len() <= limit.min(handler.max_output_bytes as usize) => Ok(value.bytes),
            _ => Err("ThemeResponseInvalid".into()),
        }
    }
}

pub(crate) fn render(package: &Package) -> Result<ThemeRender> {
    let runtime = Runtime::new(package)?;
    let json = runtime.invoke(request(DESCRIBE, vec![]), DESCRIPTION_LIMIT)?;
    let description = ThemeDescription::parse(&json, &package.manifest().package_id)?;
    let mut artwork = Vec::new();
    if let Some(expected) = &description.artwork {
        artwork.reserve_exact(expected.bytes);
        while artwork.len() < expected.bytes {
            let offset = artwork.len();
            let size = (expected.bytes - offset).min(ARTWORK_CHUNK);
            let chunk = runtime.invoke(request(ARTWORK, (offset as u32).to_le_bytes().into()), size)?;
            if chunk.len() != size { return Err("ThemeArtworkInvalid".into()); }
            artwork.extend_from_slice(&chunk);
        }
        if hex(&Sha256::digest(&artwork)) != expected.sha256 { return Err("ThemeArtworkInvalid".into()); }
    }
    Ok(ThemeRender { description, artwork })
}
