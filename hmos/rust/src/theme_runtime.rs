use std::collections::BTreeMap;

use morrow_core::{plugin_package::{DEPENDENCY_CALLS_FEATURE, Package}, task::Transform};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use crate::{Result, hex, pure_transform::{self, Runtime}};

pub(crate) const DESCRIBE: &str = "theme.describe";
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
    if !package.capabilities().is_empty() || !manifest.dependencies.is_empty()
        || manifest.required_features.iter().any(|feature| feature == DEPENDENCY_CALLS_FEATURE)
    {
        return Err("ThemePackageProfile".into());
    }
    pure_transform::validate_profile(package).map_err(|_| "ThemePackageProfile")?;
    package.transform_handler(&request(DESCRIBE, vec![])).map_err(|_| "ThemePackageProfile")?;
    Ok(())
}

pub(crate) fn render(package: Package) -> Result<ThemeRender> {
    validate_profile(&package)?;
    let runtime = Runtime::new(package)?;
    let json = runtime.invoke("theme-render", request(DESCRIBE, vec![]), DESCRIPTION_LIMIT)?;
    let description = ThemeDescription::parse(&json, &runtime.package().manifest().package_id)?;
    let mut artwork = Vec::new();
    if let Some(expected) = &description.artwork {
        artwork.reserve_exact(expected.bytes);
        while artwork.len() < expected.bytes {
            let offset = artwork.len();
            let size = (expected.bytes - offset).min(ARTWORK_CHUNK);
            let chunk = runtime.invoke("theme-render", request(ARTWORK, (offset as u32).to_le_bytes().into()), size)?;
            if chunk.len() != size { return Err("ThemeArtworkInvalid".into()); }
            artwork.extend_from_slice(&chunk);
        }
        if hex(&Sha256::digest(&artwork)) != expected.sha256 { return Err("ThemeArtworkInvalid".into()); }
    }
    Ok(ThemeRender { description, artwork })
}
