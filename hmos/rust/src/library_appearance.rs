//! Presentation settings carried by a verified Windows content snapshot.
use crate::{Result, err};
#[cfg(unix)]
use morrow_core::store::DesktopSnapshotCards;
use morrow_core::{content::CardRecord, store::Store};
use serde::{Deserialize, Serialize};
#[cfg(any(unix, test))]
use {
    morrow_workbench_plugin::preferences,
    prost::Message,
    std::collections::{BTreeMap, BTreeSet},
};

const ID: &str = "morrow-host-windows-appearance-v1";
const TYPE: &str = "org.morrow.host.windows-appearance";
const VERSION: u32 = 1;
const TITLE: &str = "Windows workbench appearance";
const INVALID: &str = "LibraryMigrationAppearanceInvalid";
const MAX_PROFILE_BYTES: usize = 4 * 1024 * 1024;

#[derive(Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub(super) struct Profile {
    version: u32,
    appearance: Option<Appearance>,
    locale: Option<String>,
    font: Option<String>,
    texture_needs_selection: bool,
    font_needs_selection: bool,
}

#[derive(Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Appearance {
    theme: String,
    mode: String,
    opacity: f64,
    radius: f64,
    accent: String,
    grayscale: f64,
    lightness: f64,
    background: String,
    solid: String,
    // Earlier v1 profiles have only a resolved RGB value. Keep that value
    // as a custom color rather than guessing a preset from its hue.
    #[serde(default)]
    solid_tint: u32,
    canvas_liquid: bool,
    canvas_blur: f64,
    canvas_opacity: f64,
    canvas_color: String,
    media_playing: bool,
    visual_style: String,
    style_depth: f64,
    sidebar_expanded: bool,
    appearance_expanded: bool,
    daily: Vec<String>,
    materials: Vec<Material>,
}

#[derive(Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Material {
    id: String,
    enabled: bool,
    mode: String,
    blur: f64,
    opacity: f64,
    radius: f64,
    inherit_radius: bool,
    color: String,
    follow: String,
    depth: f64,
}

// The shared decoder validates the original Windows settings record. These
// fields were appended after that copy of the preferences model was frozen.
#[cfg(any(unix, test))]
#[derive(Message)]
struct StyleFields {
    #[prost(string, tag = "29")]
    visual_style: String,
    #[prost(double, optional, tag = "30")]
    style_depth: Option<f64>,
}

#[cfg(any(unix, test))]
#[derive(Message)]
struct FollowFields {
    #[prost(string, tag = "1")]
    id: String,
    #[prost(string, tag = "10")]
    follow_component: String,
    #[prost(double, optional, tag = "11")]
    style_depth: Option<f64>,
}

#[cfg(any(unix, test))]
#[derive(Message)]
struct ExtendedPreferences {
    #[prost(message, optional, tag = "2")]
    style: Option<StyleFields>,
    #[prost(message, repeated, tag = "9")]
    follow: Vec<FollowFields>,
}

#[cfg(any(unix, test))]
#[derive(Message)]
struct LocaleRecord {
    #[prost(uint32, tag = "1")]
    schema_version: u32,
    #[prost(string, tag = "2")]
    locale: String,
}

#[cfg(any(unix, test))]
fn rgb(present: bool, argb: u32) -> String {
    if present {
        format!("#{:06X}", argb & 0x00FF_FFFF)
    } else {
        String::new()
    }
}

#[cfg(any(unix, test))]
fn mode(glass: &str) -> String {
    match glass {
        "frosted" => "磨砂",
        "clear" => "超透",
        "liquid" => "液体玻璃",
        _ => "跟随主题",
    }
    .into()
}

#[cfg(any(unix, test))]
fn check_follows(materials: &[Material]) -> Result<()> {
    let links: BTreeMap<_, _> = materials
        .iter()
        .map(|material| (material.id.as_str(), material.follow.as_str()))
        .collect();
    let mut checked = BTreeSet::new();
    for id in links.keys() {
        let mut visiting = BTreeSet::new();
        let mut current = *id;
        while !current.is_empty() && !checked.contains(current) {
            if !visiting.insert(current) {
                return Err(INVALID.into());
            }
            current = links.get(current).copied().unwrap_or_default();
        }
        checked.extend(visiting);
    }
    Ok(())
}

#[cfg(any(unix, test))]
fn decode_appearance(body: &[u8]) -> Result<(Appearance, bool)> {
    let value = preferences::decode_persistent(body).map_err(|_| INVALID)?;
    let extensions = ExtendedPreferences::decode(body).map_err(|_| INVALID)?;
    let fields = extensions.style.ok_or(INVALID)?;
    let style = if fields.visual_style.is_empty() {
        "flat".into()
    } else {
        fields.visual_style
    };
    let depth = fields.style_depth.unwrap_or(1.0);
    if !matches!(
        style.as_str(),
        "flat" | "neumorphism" | "paper" | "clay" | "fluent" | "brutalist" | "industrial"
    ) || !(0.0..=2.0).contains(&depth)
        || value.components.len() != extensions.follow.len()
    {
        return Err(INVALID.into());
    }
    let mut materials = Vec::with_capacity(value.components.len());
    for (material, extension) in value.components.into_iter().zip(extensions.follow) {
        let depth = extension.style_depth.unwrap_or(-1.0);
        if material.id != extension.id
            || extension.follow_component.len() > 256
            || extension.style_depth.is_some() && !(0.0..=2.0).contains(&depth)
        {
            return Err(INVALID.into());
        }
        materials.push(Material {
            id: material.id,
            enabled: material.enabled,
            mode: mode(&material.mode),
            blur: material.blur,
            opacity: material.opacity * 100.0,
            radius: material.corner_radius,
            inherit_radius: !material.has_corner_radius,
            color: rgb(material.has_color, material.color),
            follow: extension.follow_component,
            depth,
        });
    }
    check_follows(&materials)?;
    let a = value.appearance.ok_or(INVALID)?;
    let lightness = if a.has_lightness {
        a.lightness * 100.0
    } else {
        88.5
    };
    let texture_needs_selection = a.background == "texture";
    let daily = ["给自己倒一杯水", "把一个想法写下来", "留十分钟，随便探索"]
        .into_iter()
        .filter(|id| value.completed.iter().any(|done| done == id))
        .map(str::to_owned)
        .collect();
    Ok((
        Appearance {
            theme: match a.theme.as_str() {
                "dark" => "深色",
                "custom" => "自定义",
                _ => "白色",
            }
            .into(),
            mode: mode(&a.glass),
            opacity: a.opacity * 100.0,
            radius: a.corner_radius,
            accent: rgb(a.has_theme_color, a.theme_color),
            grayscale: a.grayscale * 100.0,
            lightness,
            background: match a.background.as_str() {
                "solid" => "纯色",
                "transparent" => "透明",
                _ => "默认",
            }
            .into(),
            solid: rgb(a.has_custom_color, a.custom_color),
            solid_tint: a.solid_tint,
            canvas_liquid: a.liquid_canvas,
            canvas_blur: a.canvas_blur,
            canvas_opacity: a.canvas_opacity * 100.0,
            canvas_color: rgb(a.has_canvas_color, a.canvas_color),
            media_playing: a.media_playing,
            visual_style: style,
            style_depth: depth,
            sidebar_expanded: a.sidebar_expanded,
            appearance_expanded: a.appearance_expanded,
            daily,
            materials,
        },
        texture_needs_selection,
    ))
}

#[cfg(any(unix, test))]
fn decode_locale(body: &[u8]) -> Result<String> {
    if body.len() > 64 {
        return Err(INVALID.into());
    }
    let locale = LocaleRecord::decode(body).map_err(|_| INVALID)?;
    if locale.schema_version != 1
        || locale.encode_to_vec() != body
        || !matches!(
            locale.locale.as_str(),
            "system" | "zh" | "en" | "ja" | "ko" | "de" | "fr" | "es" | "pt" | "ru"
        )
    {
        return Err(INVALID.into());
    }
    Ok(locale.locale)
}

#[cfg(unix)]
pub(super) fn source_body(
    source: &DesktopSnapshotCards,
    id: &str,
    kind: &str,
) -> Result<Option<Vec<u8>>> {
    let Some(card) = source.verified_card(id).map_err(|_| INVALID)? else {
        return Ok(None);
    };
    let summary = card.summary();
    if summary.type_id != kind || summary.format_version != 1 || !card.attachments().is_empty() {
        return Err(INVALID.into());
    }
    Ok(Some(card.body()))
}

#[cfg(unix)]
pub(super) fn import(
    source: &DesktopSnapshotCards,
    store: &mut Store,
) -> Result<(bool, bool, bool)> {
    let (appearance, texture_needs_selection) =
        match source_body(source, "morrow-studio-preferences", "org.morrow.studio")? {
            Some(body) => {
                let (appearance, missing) = decode_appearance(&body)?;
                (Some(appearance), missing)
            }
            None => (None, false),
        };
    let locale = source_body(
        source,
        "morrow-ui-preferences",
        "org.morrow.host.ui-preferences",
    )?
    .map(|body| decode_locale(&body))
    .transpose()?;
    let (font, font_needs_selection) =
        match source_body(source, "morrow-ui-font", "org.morrow.host.ui-font")? {
            Some(body) => {
                let (family, missing) = crate::font::windows_font(&body).map_err(|_| INVALID)?;
                (Some(family), missing)
            }
            None => (None, false),
        };
    if appearance.is_none() && locale.is_none() && font.is_none() {
        return Ok((false, false, false));
    }
    let profile = Profile {
        version: VERSION,
        appearance,
        locale,
        font,
        texture_needs_selection,
        font_needs_selection,
    };
    let body = serde_json::to_vec(&profile).map_err(|_| INVALID)?;
    if body.len() > MAX_PROFILE_BYTES {
        return Err(INVALID.into());
    }
    let card = CardRecord::new(ID, TYPE, VERSION, TITLE, body).map_err(err)?;
    store
        .create_local("morrow-host-import-windows-appearance", &card)
        .map_err(err)?;
    Ok((true, texture_needs_selection, font_needs_selection))
}

pub(super) fn read(store: &Store) -> Result<Option<Profile>> {
    store
        .card(ID)
        .map_err(err)?
        .as_ref()
        .map(decode)
        .transpose()
}

pub(super) fn is_profile(card: &CardRecord) -> bool {
    card.summary().id == ID
}

pub(super) fn decode(card: &CardRecord) -> Result<Profile> {
    let summary = card.summary();
    let body = card.body();
    if summary.type_id != TYPE
        || summary.format_version != VERSION
        || summary.title != TITLE
        || !card.attachments().is_empty()
        || body.len() > MAX_PROFILE_BYTES
    {
        return Err(INVALID.into());
    }
    let profile: Profile = serde_json::from_slice(&body).map_err(|_| INVALID)?;
    if profile.version != VERSION
        || profile
            .appearance
            .as_ref()
            .is_some_and(|a| a.solid_tint > 3)
    {
        return Err(INVALID.into());
    }
    Ok(profile)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn profile_survives_reopen_and_does_not_enter_the_card_catalog() {
        use morrow_core::store::EventBudget;
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("hmos-development.sqlite");
        let mut store = Store::open(&path, EventBudget::default()).unwrap();
        let profile = Profile {
            version: VERSION,
            appearance: None,
            locale: Some("en".into()),
            font: None,
            texture_needs_selection: false,
            font_needs_selection: false,
        };
        let card = CardRecord::new(
            ID,
            TYPE,
            VERSION,
            TITLE,
            serde_json::to_vec(&profile).unwrap(),
        )
        .unwrap();
        store
            .create_local("morrow-host-import-windows-appearance", &card)
            .unwrap();
        drop(store);

        let reopened = Store::open(&path, EventBudget::default()).unwrap();
        assert_eq!(
            read(&reopened).unwrap().unwrap().locale.as_deref(),
            Some("en")
        );
        let mut workspace = crate::workspace::Source::open(&reopened, 1, true).unwrap();
        assert!(workspace.next_card().unwrap().is_none());
        workspace.finish().unwrap();
    }

    #[test]
    fn reads_windows_style_extensions_and_keeps_media_out_of_the_profile() {
        let mut body = preferences::Preferences {
            version: 1,
            appearance: Some(preferences::proto::Appearance {
                theme: "custom".into(),
                glass: "liquid".into(),
                background: "texture".into(),
                opacity: 0.75,
                corner_radius: 28.0,
                window_radius: 20.0,
                has_lightness: true,
                lightness: 0.42,
                has_theme_color: true,
                theme_color: 0xFF3A5279,
                ..Default::default()
            }),
            texture: Some(preferences::Source {
                location: "file:///C:/Pictures/test.png".into(),
                name: "test.png".into(),
                kind: "image".into(),
                local: true,
            }),
            completed: vec!["给自己倒一杯水".into(), "daily:missing-text".into()],
            ..Default::default()
        }
        .encode_to_vec();
        ExtendedPreferences {
            style: Some(StyleFields {
                visual_style: "clay".into(),
                style_depth: Some(0.0),
            }),
            ..Default::default()
        }
        .encode(&mut body)
        .unwrap();
        let (appearance, needs_texture) = decode_appearance(&body).unwrap();
        assert!(needs_texture);
        assert_eq!(appearance.background, "默认");
        assert_eq!(appearance.accent, "#3A5279");
        assert_eq!(appearance.lightness, 42.0);
        assert_eq!(appearance.visual_style, "clay");
        assert_eq!(appearance.style_depth, 0.0);
        assert_eq!(appearance.daily, ["给自己倒一杯水"]);
        assert!(
            !serde_json::to_string(&appearance)
                .unwrap()
                .contains("test.png")
        );
    }

    #[test]
    fn solid_tints_survive_theme_changes_and_legacy_profiles_keep_their_rgb() {
        let from_windows = |solid_tint, has_custom_color| {
            let body = preferences::Preferences {
                version: 1,
                appearance: Some(preferences::proto::Appearance {
                    theme: "dark".into(),
                    glass: "frosted".into(),
                    background: "solid".into(),
                    opacity: 0.76,
                    solid_tint,
                    has_custom_color,
                    custom_color: 0xffdde9e2,
                    ..Default::default()
                }),
                ..Default::default()
            }
            .encode_to_vec();
            decode_appearance(&body).map(|(a, _)| a)
        };
        for tint in 0..=3 {
            let json = serde_json::to_value(from_windows(tint, false).unwrap()).unwrap();
            assert_eq!(json["solidTint"], tint);
            assert_eq!(json["solid"], "");
        }
        assert!(from_windows(4, false).is_err());

        let profile = Profile {
            version: VERSION,
            appearance: Some(from_windows(2, true).unwrap()),
            locale: None,
            font: None,
            texture_needs_selection: false,
            font_needs_selection: false,
        };
        let read_profile = |value: &serde_json::Value| {
            let body = serde_json::to_vec(value).unwrap();
            decode(&CardRecord::new(ID, TYPE, VERSION, TITLE, body).unwrap())
                .map(|profile| profile.appearance.unwrap())
        };
        let mut saved = serde_json::to_value(profile).unwrap();
        let custom = read_profile(&saved).unwrap();
        assert_eq!(custom.solid, "#DDE9E2");
        assert_eq!(custom.solid_tint, 2);
        saved["appearance"]["solidTint"] = 4.into();
        assert!(read_profile(&saved).is_err());
        saved["appearance"]
            .as_object_mut()
            .unwrap()
            .remove("solidTint");
        let legacy = read_profile(&saved).unwrap();
        assert_eq!(legacy.solid, custom.solid);
        assert_eq!(legacy.solid_tint, 0);
    }

    #[test]
    fn rejects_noncanonical_or_unsupported_windows_locale_records() {
        let english = LocaleRecord {
            schema_version: 1,
            locale: "en".into(),
        };
        assert_eq!(decode_locale(&english.encode_to_vec()).unwrap(), "en");
        let mut unknown = english.encode_to_vec();
        unknown.extend([24, 1]);
        assert!(decode_locale(&unknown).is_err());
        assert!(
            decode_locale(
                &LocaleRecord {
                    schema_version: 1,
                    locale: "not-a-locale".into()
                }
                .encode_to_vec()
            )
            .is_err()
        );
    }
}
