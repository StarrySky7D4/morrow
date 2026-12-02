use std::{collections::BTreeSet, time::Instant};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use morrow_core::{
    dispatch::HostRuntime,
    lifecycle::{GrantKind, InstancePhase},
    response::{Outcome, Response},
    runtime::{Command, ReadAttachment, ReadContent, RenameRequest},
    task::Invocation,
    transaction::{Lookup, Receipt},
};
use morrow_workbench_plugin::tasks_v2;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::{Result, draft_bridge::number, err, pure_transform::Runtime};

const CHUNK_BYTES: u32 = 4096;
const TASK_LIFETIME_MS: u64 = 3000;

#[derive(Clone, Copy, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub(crate) enum Kind { Summary, Rename, Operation, Attachment, Content }

impl Kind {
    fn permission(self) -> GrantKind {
        match self {
            Self::Summary => GrantKind::ReadSummary,
            Self::Rename => GrantKind::Rename,
            Self::Operation => GrantKind::QueryOperation,
            Self::Attachment => GrantKind::ReadAttachment,
            Self::Content => GrantKind::ReadContent,
        }
    }
}

pub(crate) fn available(approved: &BTreeSet<GrantKind>) -> Vec<Kind> {
    [Kind::Summary, Kind::Rename, Kind::Operation, Kind::Attachment, Kind::Content]
        .into_iter().filter(|kind| approved.contains(&kind.permission())).collect()
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    pub(crate) card: String,
    pub(crate) revision: String,
    pub(crate) operation: String,
    kind: Option<Kind>,
    title: String,
    attachment: String,
    offset: String,
    lookup: String,
}

impl Request {
    fn command(&self, kind: Kind, revision: u64) -> Result<Command> {
        let card_id = self.card.clone();
        let operation_id = self.operation.clone();
        Ok(match kind {
            Kind::Summary => Command::ReadSummary { request_id: operation_id, card_id },
            Kind::Rename => Command::Rename(RenameRequest {
                operation_id, card_id, expected_revision: revision, title: self.title.clone(),
            }),
            Kind::Operation => Command::QueryOperation { request_id: operation_id, card_id, operation_id: self.lookup.clone() },
            Kind::Attachment => Command::ReadAttachment(ReadAttachment {
                request_id: operation_id, card_id, attachment_id: self.attachment.clone(),
                expected_revision: revision, offset: number(&self.offset)?, length: CHUNK_BYTES,
            }),
            Kind::Content => Command::ReadContent(ReadContent {
                request_id: operation_id, card_id, expected_revision: revision,
                offset: number(&self.offset)?, length: CHUNK_BYTES,
            }),
        })
    }
}

pub(crate) fn receipt_value(receipt: &Receipt) -> Value {
    json!({"card": receipt.card_id, "operation": receipt.operation_id,
        "revision": receipt.revision.to_string(), "event": receipt.event_id})
}

fn lookup_value(lookup: Lookup) -> Value {
    match lookup {
        Lookup::Committed(receipt) => json!({"status": "committed", "receipt": receipt_value(&receipt)}),
        Lookup::Absent => json!({"status": "absent"}),
    }
}

pub(crate) fn status(host: &HostRuntime, request: &Request) -> Result<Value> {
    let lookup = host.store_local().lookup_for_card(&request.card, &request.operation).map_err(err)?;
    Ok(json!({"card": request.card, "operation": request.operation, "lookup": lookup_value(lookup)}))
}

fn chunk(bytes: &[u8], offset: u64, total: u64) -> Value {
    json!({"bytes": STANDARD.encode(bytes), "offset": offset.to_string(),
        "next": (offset + bytes.len() as u64).to_string(), "total": total.to_string()})
}

fn outcome_value(outcome: Outcome) -> Result<Value> {
    match outcome {
        Outcome::Summary(summary) => Ok(json!({"title": summary.title, "preview": summary.preview_text})),
        Outcome::ContentChunk(data) => Ok(chunk(&data.bytes, data.offset, data.total_length)),
        Outcome::AttachmentChunk(data) => Ok(chunk(&data.bytes, data.offset, data.total_length)),
        Outcome::OperationResult { result, .. } => Ok(lookup_value(result)),
        Outcome::Rejected(failure) => Ok(json!({"failure": format!("{failure:?}")})),
        _ => Err("PluginCardTaskReplyInvalid".into()),
    }
}

pub(crate) fn run(
    host: &mut HostRuntime, started: Instant, runtime: &Runtime, approved: &BTreeSet<GrantKind>,
    request: &Request, effect: &mut &'static str,
) -> Result<Value> {
    let kind = request.kind.ok_or("PluginCardTaskRequired")?;
    let permission = kind.permission();
    if !approved.contains(&permission) { return Err("PluginCardPermissionRequired".into()); }

    let revision = number(&request.revision)?;
    let card = host.store_local().card(&request.card).map_err(err)?.ok_or("PluginCardChanged")?;
    let summary = card.summary();
    if request.card.starts_with("morrow-host-") || summary.type_id != "idea"
        || summary.format_version != 2 || summary.revision != revision
    {
        return Err("PluginCardChanged".into());
    }
    let properties = tasks_v2::decode(&summary.id, &summary.title, &card.body()).map_err(err)?;
    if properties.deleted { return Err("PluginCardChanged".into()); }
    let command = request.command(kind, revision)?;
    let rename = matches!(&command, Command::Rename(_));
    if let Command::Rename(rename) = &command {
        if rename.title == summary.title { return Err("PluginCardTitleUnchanged".into()); }
        tasks_v2::decode(&summary.id, &rename.title, &card.body()).map_err(|_| "PluginCardTitleInvalid")?;
        if host.store_local().lookup(rename.operation_id.as_str()).map_err(err)? != Lookup::Absent {
            return Err("PluginCardCheckReceipt".into());
        }
    }
    if let Command::ReadAttachment(attachment) = &command {
        if !properties.assets.iter().any(|asset| asset.id == attachment.attachment_id) {
            return Err("PluginCardAttachmentChanged".into());
        }
    }
    let completed = exchange(host, started, runtime, approved, permission, &command, effect);
    let base = |value: Value| json!({
        "card": request.card, "operation": request.operation, "kind": kind, "result": value,
    });
    if rename && *effect == "unknown" {
        // A guest can stop after dispatch. The store receipt is authoritative.
        let lookup = host.store_local().lookup_for_card(&request.card, &request.operation).map_err(err)?;
        if let Lookup::Committed(receipt) = lookup {
            *effect = "committed";
            let confirmed = completed.is_ok_and(|response| response.outcome == Outcome::Renamed(receipt.clone()));
            return Ok(base(json!({"receipt": receipt_value(&receipt), "guestConfirmed": confirmed})));
        }
    }
    let result = completed?;
    if rename && matches!(&result.outcome, Outcome::Rejected(_)) { *effect = "not_committed"; }
    Ok(base(outcome_value(result.outcome)?))
}

pub(crate) fn exchange(
    host: &mut HostRuntime, started: Instant, runtime: &Runtime, approved: &BTreeSet<GrantKind>,
    permission: GrantKind, command: &Command, effect: &mut &'static str,
) -> Result<Response> {
    let invocation = Invocation::new(command.request_id(), command).map_err(err)?;
    let mut connection = host.connect_package_approved(runtime.package(), approved).map_err(err)?;
    let clock = || (started.elapsed().as_millis().min(u64::MAX as u128) as u64).saturating_add(1);
    let now = clock();
    let expires = now.saturating_add(TASK_LIFETIME_MS);
    let grant = if let Command::ReadAttachment(attachment) = command {
        host.grant_attachment(&mut connection, command.card_id(), &attachment.attachment_id, expires, now)
    } else {
        host.grant(&mut connection, permission, command.card_id(), expires, now)
    };
    if let Err(error) = grant {
        host.disconnect(&connection).map_err(err)?;
        return Err(err(error));
    }

    let mut invoked = false;
    let mut response = None;
    let writes = matches!(command, Command::Rename(_) | Command::CreateContent(_) | Command::EditContent(_));
    let execution = runtime.run_command(&invocation, &mut |input| {
        if invoked || input != invocation.command_bytes() { return Err("PluginCardTaskRequestChanged".into()); }
        invoked = true;
        if writes { *effect = "unknown"; }
        let bytes = host.dispatch_guarded(&connection, input, clock, |current, _| {
            if current == command { Ok(()) } else { Err(morrow_core::Error::Integrity) }
        }).map_err(err)?;
        response = Some(bytes.clone());
        Ok(bytes)
    });
    let live = host.connection_phase(&connection) == Ok(InstancePhase::Ready) && clock() < expires;
    let closed = host.disconnect(&connection);
    match (execution, response) {
        (Ok(completion), Some(response)) if live && closed.is_ok() => {
            invocation.verify_completion(&completion, &response).map_err(|_| "PluginCardTaskReplyInvalid".into())
        }
        (Err(error), _) => Err(error),
        _ => Err("PluginCardTaskExecutionFailed".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Engine, Reply};
    use morrow_core::{content::{Attachment, CardRecord}, plugin_package::Package};
    use prost::Message;

    const STOCK: [&[u8]; 3] = [
        include_bytes!("../tests/fixtures/card-tasks/rust-task.mplugin"),
        include_bytes!("../tests/fixtures/card-tasks/c-task.mplugin"),
        include_bytes!("../tests/fixtures/card-tasks/cpp-task.mplugin"),
    ];

    fn execute(engine: &mut Engine, action: Value) -> Result<Reply> {
        engine.execute(serde_json::from_value(action).unwrap())
    }

    #[test]
    fn windows_card_guests_run_one_approved_command_on_the_reviewed_card() {
        for archive in STOCK {
            let root = tempfile::tempdir().unwrap();
            let mut engine = Engine::open(&root.path().join("hmos-development.sqlite")).unwrap();
            let mut properties = tasks_v2::Properties {
                version: 2, description: "Card task fixture".into(), category: "灵感".into(), stage: "待整理".into(),
                ..Default::default()
            };
            let payload = b"fixture attachment";
            let store = engine.host.store_local_mut();
            let blob = store.stage_blob(&mut &payload[..], payload.len() as u64, None, 0).unwrap();
            properties.assets.push(Default::default());
            let metadata = properties.assets.last_mut().unwrap();
            metadata.id = "sample".into();
            metadata.name = "sample.txt".into();
            metadata.kind = "file".into();
            metadata.bytes = blob.byte_length;
            let body = properties.encode_to_vec();
            let card = CardRecord::new_with_attachments("card-a", "idea", 2, "Before", body.clone(), &[Attachment {
                id: "sample".into(), display_name: "sample.txt".into(), media_type: "text/plain".into(),
                byte_length: blob.byte_length, sha256: blob.sha256,
            }]).unwrap();
            store.create_local("seed-a", &card).unwrap();
            properties.assets.clear();
            let unrelated = CardRecord::new("card-b", "idea", 2, "Unrelated", properties.encode_to_vec()).unwrap();
            store.create_local("seed-b", &unrelated).unwrap();

            let package = Package::decode(archive).unwrap();
            let digest = crate::hex(&package.digest());
            let id = &package.manifest().package_id;
            let inspect = json!({"action":"plugin_inspect", "plugin":{"revision":"0"}});
            let preview = engine.import_from(serde_json::from_value(inspect).unwrap(), &mut &archive[..]).unwrap().plugin.unwrap();
            assert_eq!(preview["preview"]["commandOnly"], true);
            let import = json!({"action":"plugin_import", "plugin":{"revision":"0", "id":id, "digest":digest}});
            let imported = engine.import_from(serde_json::from_value(import).unwrap(), &mut &archive[..]).unwrap().plugin.unwrap();
            let configure = |revision: &Value, approved: Value| json!({"action":"plugin_enable", "plugin":{
                "revision":revision, "id":id, "digest":digest, "enabled":true, "approved":approved
            }});
            let enabled = execute(&mut engine, configure(&imported["revision"], json!(["summary"]))).unwrap().plugin.unwrap();
            let rename = json!({"card":"card-a", "revision":"1", "kind":"rename", "operation":"rename-a", "title":"Renamed 🌈"});
            let run = |revision: &Value, task: Value| json!({"action":"plugin_card_run", "plugin":{
                "revision":revision, "id":id, "digest":digest, "cardTask":task
            }});
            assert_eq!(execute(&mut engine, run(&enabled["revision"], rename.clone())).err().unwrap(), "PluginCardPermissionRequired");
            let enabled = execute(&mut engine, configure(&enabled["revision"],
                json!(["rename","summary","attachment","operation","read-content"]))).unwrap().plugin.unwrap();
            let revision = &enabled["revision"];
            let catalog = execute(&mut engine, json!({"action":"plugin_card_catalog","plugin":{}})).unwrap().plugin.unwrap();
            assert_eq!(catalog["entries"][0]["commands"], json!(["summary","rename","operation","attachment","content"]));

            let summary = run(revision, json!({"card":"card-a","revision":"1","kind":"summary","operation":"summary-a"}));
            assert_eq!(execute(&mut engine, summary).unwrap().plugin.unwrap()["result"]["title"], "Before");
            let attachment = run(revision, json!({"card":"card-a","revision":"1","kind":"attachment",
                "operation":"attachment-a","attachment":"sample","offset":"4"}));
            let bytes = execute(&mut engine, attachment).unwrap().plugin.unwrap();
            assert_eq!(bytes["result"]["bytes"], STANDARD.encode(&payload[4..]));
            let content = run(revision, json!({"card":"card-a","revision":"1","kind":"content","operation":"content-a","offset":"0"}));
            assert_eq!(execute(&mut engine, content).unwrap().plugin.unwrap()["result"]["bytes"], STANDARD.encode(&body));
            let mut stale = rename.clone();
            stale["revision"] = json!("2");
            assert_eq!(execute(&mut engine, run(revision, stale)).err().unwrap(), "PluginCardChanged");

            let renamed = execute(&mut engine, run(revision, rename.clone())).unwrap();
            assert_eq!(renamed.effect, "committed");
            let renamed = renamed.plugin.unwrap();
            assert_eq!(renamed["result"]["receipt"]["revision"], "2");
            assert_eq!(renamed["result"]["guestConfirmed"], true);
            assert!(execute(&mut engine, run(revision, rename)).is_err());
            let current = engine.host.store_local().card("card-a").unwrap().unwrap();
            assert_eq!(current.summary().title, "Renamed 🌈");
            assert_eq!(current.body(), body);
            assert_eq!(current.attachments(), card.attachments());
            assert_eq!(engine.host.store_local().card("card-b").unwrap().unwrap().summary().title, "Unrelated");

            let query = run(revision, json!({"card":"card-a","revision":"2","kind":"operation",
                "operation":"query-rename-a","lookup":"rename-a"}));
            assert_eq!(execute(&mut engine, query).unwrap().plugin.unwrap()["result"]["status"], "committed");
            let status = execute(&mut engine, json!({"action":"plugin_card_status",
                "plugin":{"cardTask":{"card":"card-a","operation":"rename-a"}}})).unwrap().plugin.unwrap();
            assert_eq!(status["lookup"]["receipt"], renamed["result"]["receipt"]);
        }
    }
}
