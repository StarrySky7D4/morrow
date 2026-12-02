use std::{collections::BTreeSet, time::Instant};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use morrow_core::{
    content::CardRecord,
    content_change::ContentChange,
    dispatch::HostRuntime,
    lifecycle::GrantKind,
    plugin_package::Package,
    response::Outcome,
    runtime::{Command, CreateContent, ReadContent},
    task::Invocation,
    transaction::{Lookup, Receipt},
};
use serde::Deserialize;
use serde_json::{Value, json};

use crate::{Result, draft_bridge::number, err, hex, plugin_card_task, pure_transform::{self, Runtime}};

const READ_LENGTH: u32 = 32_768;
const PERMISSIONS: [GrantKind; 4] = [
    GrantKind::CreateContent, GrantKind::EditContent, GrantKind::ReadContent, GrantKind::QueryOperation,
];

pub(crate) fn supports(package: &Package) -> bool {
    pure_transform::command_profile(package)
        && PERMISSIONS.iter().any(|kind| package.capabilities().contains(kind))
}

fn external_type(type_id: &str) -> bool {
    type_id != "idea" && type_id != "hmos-music-library" && !type_id.starts_with("org.morrow.host.")
}

pub(crate) fn is_external_card(card: &CardRecord) -> bool {
    let summary = card.summary();
    summary.format_version == 1 && external_type(&summary.type_id) && !summary.id.starts_with("morrow-host-")
}

#[derive(Clone, Copy, Deserialize)]
#[serde(rename_all = "camelCase")]
enum Kind {
    Create,
    Edit,
    Read,
    Lookup,
}

impl Kind {
    fn permission(self) -> GrantKind {
        match self {
            Self::Create => GrantKind::CreateContent,
            Self::Edit => GrantKind::EditContent,
            Self::Read => GrantKind::ReadContent,
            Self::Lookup => GrantKind::QueryOperation,
        }
    }
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    kind: Option<Kind>,
    card: String,
    operation: String,
    type_id: String,
    revision: String,
    title: String,
    body: String,
    preview: String,
    offset: String,
    lookup: String,
}

impl Request {
    fn command(self, kind: Kind) -> Result<Command> {
        if self.card.starts_with("morrow-host-") || self.operation.starts_with("morrow-host-") {
            return Err("PluginContentHostOwned".into());
        }
        let card_id = self.card;
        let operation_id = self.operation;
        Ok(match kind {
            Kind::Create => {
                if !external_type(&self.type_id) { return Err("PluginContentHostOwned".into()); }
                Command::CreateContent(CreateContent {
                    card_id, operation_id, type_id: self.type_id, format_version: 1,
                    title: self.title, body: self.body.into_bytes(),
                })
            }
            Kind::Edit => Command::EditContent(ContentChange {
                card_id, operation_id, expected_revision: number(&self.revision)?,
                title: self.title, body: self.body.into_bytes(), preview_text: self.preview, attachments: None,
            }),
            Kind::Read => Command::ReadContent(ReadContent {
                card_id, request_id: operation_id, expected_revision: number(&self.revision)?,
                offset: number(&self.offset)?, length: READ_LENGTH,
            }),
            Kind::Lookup => Command::QueryOperation {
                card_id, request_id: operation_id, operation_id: self.lookup,
            },
        })
    }
}

/// This slot owns the reviewed command. Confirmation only supplies the token and selection.
pub(crate) struct Review {
    token: String,
    digest: [u8; 32],
    registry_revision: u64,
    permission: GrantKind,
    command: Command,
}

impl Review {
    pub(crate) fn prepare(
        package: &Package, approved: &BTreeSet<GrantKind>, registry_revision: u64, request: Request,
    ) -> Result<(Self, Value)> {
        let kind = request.kind.ok_or("PluginContentTaskRequired")?;
        let permission = kind.permission();
        if !supports(package) || !approved.contains(&permission) {
            return Err("PluginCardPermissionRequired".into());
        }
        let command = request.command(kind)?;
        Invocation::new(command.request_id(), &command).map_err(|_| "PluginContentInputInvalid")?;
        let mut nonce = [0u8; 16];
        getrandom::fill(&mut nonce).map_err(err)?;
        let token = hex(&nonce);
        let preview = json!({"token": token, "card": command.card_id(), "operation": command.request_id()});
        Ok((Self { token, digest: package.digest(), registry_revision, permission, command }, preview))
    }

    pub(crate) fn has_token(&self, token: &str) -> bool { self.token == token }

    pub(crate) fn matches(&self, token: &str, digest: [u8; 32], registry_revision: u64) -> bool {
        self.has_token(token) && self.digest == digest && self.registry_revision == registry_revision
    }

    pub(crate) fn run(
        self, host: &mut HostRuntime, started: Instant, runtime: &Runtime, approved: &BTreeSet<GrantKind>,
        effect: &mut &'static str,
    ) -> Result<Value> {
        if !approved.contains(&self.permission) { return Err("PluginCardPermissionRequired".into()); }
        let command = self.command;
        let card = command.card_id();
        let operation = command.request_id();
        let writes = matches!(command, Command::CreateContent(_) | Command::EditContent(_));
        if writes && host.store_local().lookup(operation).map_err(err)? != Lookup::Absent {
            return Err("PluginCardCheckReceipt".into());
        }
        if matches!(command, Command::EditContent(_))
            && let Some(current) = host.store_local().card(card).map_err(err)?
            && !is_external_card(&current)
        {
            return Err("PluginContentHostOwned".into());
        }

        let outcome = plugin_card_task::exchange(host, started, runtime, approved, self.permission, &command, effect)?.outcome;
        let result = match outcome {
            Outcome::ContentCommitted(receipt) => {
                *effect = "committed";
                committed(&receipt)
            }
            Outcome::ContentChunk(chunk) => json!({
                "status": "chunk", "revision": chunk.revision.to_string(), "offset": chunk.offset.to_string(),
                "total": chunk.total_length.to_string(), "bytes": STANDARD.encode(&chunk.bytes),
                "digest": hex(&chunk.body_sha256),
            }),
            Outcome::OperationResult { operation_id, result, .. } => match result {
                Lookup::Committed(receipt) => committed(&receipt),
                Lookup::Absent => json!({"status": "absent", "lookup": operation_id}),
            },
            Outcome::Rejected(failure) => {
                *effect = "not_committed";
                json!({"status": "rejected", "failure": format!("{failure:?}")})
            }
            _ => return Err("PluginCardTaskReplyInvalid".into()),
        };
        Ok(json!({"card": card, "operation": operation, "result": result}))
    }
}

fn committed(receipt: &Receipt) -> Value {
    json!({"status": "committed", "receipt": plugin_card_task::receipt_value(receipt),
        "digest": hex(&receipt.content_sha256)})
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Engine, Reply};
    use morrow_workbench_plugin::tasks_v2;
    use prost::Message;
    use sha2::{Digest, Sha256};

    const STOCK: [&[u8]; 3] = [
        include_bytes!("../tests/fixtures/card-tasks/rust-task.mplugin"),
        include_bytes!("../tests/fixtures/card-tasks/c-task.mplugin"),
        include_bytes!("../tests/fixtures/card-tasks/cpp-task.mplugin"),
    ];

    fn execute(engine: &mut Engine, action: &str, plugin: Value) -> Result<Reply> {
        engine.execute(serde_json::from_value(json!({"action": action, "plugin": plugin})).unwrap())
    }

    #[test]
    fn windows_content_guests_create_edit_read_and_lookup_only_the_reviewed_command() {
        for archive in STOCK {
            let root = tempfile::tempdir().unwrap();
            let path = root.path().join("hmos-development.sqlite");
            let mut engine = Engine::open(&path).unwrap();
            let package = Package::decode(archive).unwrap();
            let id = &package.manifest().package_id;
            let digest = hex(&package.digest());
            let import = serde_json::from_value(json!({"action": "plugin_import",
                "plugin": {"revision":"0", "id":id, "digest":digest}})).unwrap();
            let imported = engine.import_from(import, &mut &archive[..]).unwrap().plugin.unwrap();
            let select = |revision: &Value| json!({"revision": revision, "id": id, "digest": digest});
            let enable = |engine: &mut Engine, revision: &Value, approved: Value| {
                let mut selection = select(revision);
                selection["approved"] = approved;
                selection["enabled"] = json!(true);
                execute(engine, "plugin_enable", selection).unwrap().plugin.unwrap()["revision"].clone()
            };
            let review = |engine: &mut Engine, revision: &Value, task: &Value| {
                let mut selection = select(revision);
                selection["contentTask"] = task.clone();
                execute(engine, "plugin_content_review", selection).map(|reply| reply.plugin.unwrap()["token"].clone())
            };
            let confirm = |engine: &mut Engine, revision: &Value, token: &Value| {
                let mut selection = select(revision);
                selection["contentReview"] = token.clone();
                execute(engine, "plugin_content_run", selection)
            };
            let run = |engine: &mut Engine, revision: &Value, task: Value| {
                let token = review(engine, revision, &task).unwrap();
                confirm(engine, revision, &token).unwrap().plugin.unwrap()["result"].clone()
            };

            let limited = enable(&mut engine, &imported["revision"], json!(["read-content"]));
            let create = json!({"kind":"create", "card":"reviewed-card", "operation":"create-1",
                "typeId":"org.morrow.sdk.text", "title":"First card", "body":"First body"});
            assert_eq!(review(&mut engine, &limited, &create).unwrap_err(), "PluginCardPermissionRequired");
            let approved = json!(["create-content","edit-content","read-content","operation"]);
            let current = enable(&mut engine, &limited, approved.clone());
            let token = review(&mut engine, &current, &create).unwrap();
            assert!(engine.host.store_local().card("reviewed-card").unwrap().is_none());
            assert_eq!(engine.host.store_local().lookup("create-1").unwrap(), Lookup::Absent);
            execute(&mut engine, "plugin_content_cancel", json!({"contentReview": token})).unwrap();
            assert_eq!(confirm(&mut engine, &current, &token).err().unwrap(), "PluginContentReviewChanged");

            let token = review(&mut engine, &current, &create).unwrap();
            let new_revision = enable(&mut engine, &current, json!(["edit-content", "operation"]));
            assert_eq!(confirm(&mut engine, &current, &token).err().unwrap(), "PluginLibraryRevisionChanged");
            assert_eq!(confirm(&mut engine, &new_revision, &token).err().unwrap(), "PluginContentReviewChanged");
            let current = enable(&mut engine, &new_revision, approved);
            let token = review(&mut engine, &current, &create).unwrap();
            let mut changed = select(&current);
            changed["contentReview"] = token.clone();
            changed["contentTask"] = json!({"kind":"create", "card":"different-card"});
            assert_eq!(execute(&mut engine, "plugin_content_run", changed).err().unwrap(), "PluginContentReviewChanged");
            let created = confirm(&mut engine, &current, &token).unwrap();
            assert_eq!(created.effect, "committed");
            let created = created.plugin.unwrap()["result"].clone();
            assert_eq!(created["receipt"]["revision"], "1");
            assert_eq!(confirm(&mut engine, &current, &token).err().unwrap(), "PluginContentReviewChanged");
            let stored = engine.host.store_local().card("reviewed-card").unwrap().unwrap();
            assert_eq!(stored.summary().type_id, "org.morrow.sdk.text");
            assert_eq!(stored.body(), b"First body");
            assert!(engine.host.store_local().card("different-card").unwrap().is_none());

            let body = "第二次编辑 😀";
            let edit = json!({"kind":"edit", "card":"reviewed-card", "operation":"edit-1", "revision":"1",
                "title":"Edited card", "body":body, "preview":"Updated preview"});
            let saved = run(&mut engine, &current, edit.clone());
            assert_eq!(saved["receipt"]["revision"], "2");
            assert_ne!(created["receipt"]["event"], saved["receipt"]["event"]);
            let stored = engine.host.store_local().card("reviewed-card").unwrap().unwrap();
            assert_eq!(stored.summary().title, "Edited card");
            assert_eq!(stored.summary().preview_text, "Updated preview");
            let mut stale = edit;
            stale["operation"] = json!("stale-edit");
            stale["title"] = json!("Stale title");
            assert_eq!(run(&mut engine, &current, stale)["status"], "rejected");
            assert_eq!(engine.host.store_local().lookup("stale-edit").unwrap(), Lookup::Absent);

            let props = tasks_v2::Properties { version: 2, category: "灵感".into(), stage: "待整理".into(), ..Default::default() };
            let idea = CardRecord::new("idea-a", "idea", 2, "Existing idea", props.encode_to_vec()).unwrap();
            engine.host.store_local_mut().create_local("seed-idea-a", &idea).unwrap();
            let token = review(&mut engine, &current, &json!({"kind":"edit", "card":"idea-a", "operation":"raw-edit",
                "revision":"1", "title":"Edited", "body":"invalid envelope"})).unwrap();
            assert_eq!(confirm(&mut engine, &current, &token).err().unwrap(), "PluginContentHostOwned");
            assert_eq!(engine.ids().unwrap(), ["idea-a"]);
            assert_eq!(engine.host.store_local().card("idea-a").unwrap().unwrap().encode(), idea.encode());

            drop(engine);
            let mut engine = Engine::open(&path).unwrap();
            let read = run(&mut engine, &current, json!({"kind":"read", "card":"reviewed-card", "operation":"read-1",
                "revision":"2", "offset":"0"}));
            assert_eq!(read["bytes"], STANDARD.encode(body.as_bytes()));
            assert_eq!(read["digest"], hex(&Sha256::digest(body.as_bytes())));
            let lookup = |card: &str, operation: &str| json!({"kind":"lookup", "card":card, "lookup":operation,
                "operation":format!("query-{operation}")});
            assert_eq!(run(&mut engine, &current, lookup("reviewed-card", "create-1")), created);
            assert_eq!(run(&mut engine, &current, lookup("reviewed-card", "edit-1")), saved);
            assert_eq!(run(&mut engine, &current, lookup("reviewed-card", "stale-edit"))["status"], "absent");
            assert_ne!(run(&mut engine, &current, lookup("other-card", "edit-1"))["status"], "committed");
        }
    }
}
