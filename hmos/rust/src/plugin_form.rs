use std::sync::atomic::{AtomicU64, Ordering};

use morrow_core::{
    dispatch::HostRuntime,
    plugin_package::{Package, registry::Registry},
    task::{Transform, TransformResult},
    ui::{self, Document, Event, EventKind, Kind, Tone},
};
use serde::Deserialize;
use serde_json::{Value, json};

use crate::{Result, err, pure_transform::Runtime};

pub(crate) const OPEN: &str = "ui.form";
pub(crate) const EDIT: &str = "ui.edit";
const OPEN_TYPE: &str = "text.utf8";
const EDIT_TYPE: &str = "morrow.ui.event.v1";
const DOCUMENT_TYPE: &str = "morrow.ui.document.v1";
const SEED_LIMIT: usize = 32;
static GENERATION: AtomicU64 = AtomicU64::new(0);

pub(crate) fn supports(package: &Package) -> bool {
    [(OPEN, OPEN_TYPE, SEED_LIMIT), (EDIT, EDIT_TYPE, ui::MAX_BYTES)]
        .into_iter()
        .all(|(name, input, budget)| {
            package.manifest().transform_handlers.iter().any(|handler| {
                handler.handler == name
                    && handler.input_type == input
                    && handler.output_type == DOCUMENT_TYPE
                    && handler.max_input_bytes as usize >= budget
                    && handler.max_output_bytes as usize == ui::MAX_BYTES
            })
        })
}

#[derive(Clone, Copy, Deserialize)]
#[serde(rename_all = "camelCase")]
enum IntentKind { Activate, EditText, SetToggle }

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct Request {
    view: String,
    generation: String,
    revision: String,
    serial: String,
    node: String,
    action: String,
    kind: Option<IntentKind>,
    text: String,
    checked: bool,
}

fn counter(value: &str) -> Option<u64> {
    let number = value.parse::<u64>().ok()?;
    (number.to_string() == value).then_some(number)
}

impl Request {
    fn event(self) -> Option<Event> {
        let kind = match self.kind? {
            IntentKind::Activate => EventKind::Activate,
            IntentKind::EditText => EventKind::EditText,
            IntentKind::SetToggle => EventKind::SetToggle,
        };
        Some(Event {
            view: self.view,
            generation: counter(&self.generation)?,
            revision: counter(&self.revision)?,
            serial: counter(&self.serial)?,
            node: self.node,
            action: self.action,
            kind,
            text: self.text,
            checked: self.checked,
        })
    }
}

pub(crate) struct Form {
    runtime: Runtime,
    session: ui::Session,
    view: String,
    generation: u64,
    serial: u64,
}

impl Form {
    pub(crate) fn open(host: &mut HostRuntime, registry: &Registry, package: Package, seed: String) -> Result<(Self, Value)> {
        if !supports(&package) { return Err("PluginFormUnavailable".into()); }
        if seed.len() > SEED_LIMIT { return Err("PluginFormInputLimit".into()); }
        let generation = GENERATION.fetch_update(Ordering::Relaxed, Ordering::Relaxed, |n| n.checked_add(1))
            .map_err(|_| "PluginFormGenerationLimit")? + 1;
        let view = format!("plugin-ui-{generation}");
        let mut form = Self {
            runtime: Runtime::new(package)?,
            session: ui::Session::new(&view, generation).map_err(err)?,
            view,
            generation,
            serial: 0,
        };
        let reply = form.render(host, registry, OPEN, OPEN_TYPE, seed.into_bytes());
        Ok((form, reply))
    }

    pub(crate) fn package(&self) -> &Package { self.runtime.package() }

    pub(crate) fn matches(&self, request: &Request) -> bool {
        request.view == self.view && counter(&request.generation) == Some(self.generation)
    }

    pub(crate) fn submit(&mut self, host: &mut HostRuntime, registry: &Registry, request: Request) -> Result<Value> {
        if !self.matches(&request) { return Err("PluginFormChanged".into()); }
        let Some(bytes) = request.event().and_then(|event| event.encode().ok()) else {
            return Ok(self.failure("rejected", ""));
        };
        let Ok(event) = self.session.accept(&bytes) else { return Ok(self.failure("rejected", "")); };
        self.serial = event.serial;
        Ok(self.render(host, registry, EDIT, EDIT_TYPE, bytes))
    }

    fn render(&mut self, host: &mut HostRuntime, registry: &Registry, handler: &str, input_type: &str, input: Vec<u8>) -> Value {
        let transform = Transform { handler: handler.into(), input_type: input_type.into(), output_type: DOCUMENT_TYPE.into(), input };
        let task = format!("{}-{}", self.view, self.serial);
        let outcome = self.runtime.invoke_registered(host, registry, &task, transform, ui::MAX_BYTES);
        let output = match outcome {
            Ok(TransformResult::Output(output)) => output,
            Ok(TransformResult::Failure(failure)) => return self.failure("plugin", &failure.message),
            Err(_) => {
                self.session.close();
                return self.failure("execution", "");
            }
        };
        let Ok(document) = Document::decode(&output.bytes) else { return self.failure("invalidDocument", ""); };
        let nodes: Vec<Value> = document.nodes().iter().map(node_value).collect();
        if self.session.replace(self.session.revision(), document).is_err() { return self.failure("invalidDocument", ""); }
        self.reply(Some(nodes), None)
    }

    fn failure(&self, kind: &str, message: &str) -> Value {
        self.reply(None, Some(json!({"kind": kind, "message": message})))
    }

    fn reply(&self, nodes: Option<Vec<Value>>, failure: Option<Value>) -> Value {
        json!({"view": self.view, "generation": self.generation.to_string(),
            "revision": self.session.revision().to_string(), "serial": self.serial.to_string(), "nodes": nodes, "failure": failure})
    }
}

fn node_value(node: &ui::Node) -> Value {
    let kind = match node.kind {
        Kind::Column => "column",
        Kind::Row => "row",
        Kind::Text => "text",
        Kind::Button => "button",
        Kind::TextInput => "textInput",
        Kind::Toggle => "toggle",
    };
    let tone = match node.tone {
        Tone::Normal => "normal",
        Tone::Muted => "muted",
        Tone::Emphasis => "emphasis",
    };
    json!({"id": node.id, "parent": node.parent, "kind": kind, "label": node.label, "text": node.text,
        "action": node.action, "enabled": node.enabled, "checked": node.checked, "maxBytes": node.max_bytes, "tone": tone})
}
