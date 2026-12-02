use std::{collections::BTreeSet, time::Instant};

use morrow_core::{
    Error,
    dispatch::{Connection, HostRuntime},
    lifecycle::GrantKind,
    plugin_package::{Package, proto::TransformHandler, registry::Registry},
    task::{MAX_VALUE_BYTES, Transform, TransformResult},
    transaction::{Lookup, versioned_content_command},
    versioned_content_change::VersionedContentChange,
};
use morrow_workbench_plugin::{cards_v2, tasks_v2};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::{
    Result, draft_bridge::number, err, hex,
    editor_field::{MAX_DESCRIPTION_GRAPHEMES, grapheme_count},
    plugin_card_task::{Request, receipt_value},
    plugin_form,
    pure_transform::{Runtime, validate_profile},
};

pub(crate) fn approved(permissions: &BTreeSet<GrantKind>) -> bool {
    permissions.contains(&GrantKind::ReadContent) && permissions.contains(&GrantKind::EditContent)
}

pub(crate) fn handlers(package: &Package) -> impl Iterator<Item = &TransformHandler> {
    let supported = validate_profile(package).is_ok();
    package.manifest().transform_handlers.iter().filter(move |handler| {
        supported && !matches!(handler.handler.as_str(), plugin_form::OPEN | plugin_form::EDIT)
            && matches!(handler.input_type.as_str(), "bytes" | "text.utf8")
            && matches!(handler.output_type.as_str(), "bytes" | "text.utf8")
    })
}

fn with_grant<T>(
    host: &mut HostRuntime, package: &Package, permissions: &BTreeSet<GrantKind>,
    kind: GrantKind, card: &str, now: u64, action: impl FnOnce(&mut HostRuntime, &Connection) -> Result<T>,
) -> Result<T> {
    let mut connection = host.connect_package_approved(package, permissions).map_err(err)?;
    let result = host.grant(&mut connection, kind, card, now.saturating_add(3000), now)
        .map_err(err).and_then(|()| action(host, &connection));
    let closed = host.disconnect(&connection);
    let result = result?;
    closed.map_err(err)?;
    Ok(result)
}

fn clock(started: Instant) -> impl Fn() -> u64 {
    move || (started.elapsed().as_millis().min(u64::MAX as u128) as u64).saturating_add(1)
}

/// Prepared only by the host from a correlated Wasm result and the selected card's exact source.
pub(crate) struct Proposal {
    card: String,
    card_revision: u64,
    digest: [u8; 32],
    registry_revision: u64,
    proof: String,
    change: VersionedContentChange,
}

impl Proposal {
    pub(crate) fn prepare(
        host: &mut HostRuntime, started: Instant, registry: &Registry, runtime: &Runtime,
        permissions: &BTreeSet<GrantKind>, request: &Request, handler_name: &str,
    ) -> Result<(Self, Value)> {
        if !approved(permissions) { return Err("PluginCardPermissionRequired".into()); }
        let package = runtime.package();
        let handler = handlers(package).find(|handler| handler.handler == handler_name)
            .ok_or("PluginCardEditHandlerRequired")?;
        let card_revision = number(&request.revision)?;
        if request.card.starts_with("morrow-host-") { return Err("PluginCardChanged".into()); }
        if host.store_local().lookup(&request.operation).map_err(err)? != Lookup::Absent {
            return Err("PluginCardCheckReceipt".into());
        }
        let clock = clock(started);
        let card = with_grant(host, package, permissions, GrantKind::ReadContent, &request.card, clock(), |host, connection| {
            host.read_content(connection, &request.card, clock).map_err(err)
        })?;
        let summary = card.summary();
        if summary.revision != card_revision || summary.type_id != "idea" || summary.format_version != 2 {
            return Err("PluginCardChanged".into());
        }
        let original = card.body();
        let properties = tasks_v2::decode(&request.card, &summary.title, &original).map_err(err)?;
        if properties.deleted { return Err("PluginCardChanged".into()); }
        let before = properties.description;
        let transform = Transform {
            handler: handler.handler.clone(), input_type: handler.input_type.clone(),
            output_type: handler.output_type.clone(), input: before.as_bytes().to_vec(),
        };
        let result = runtime.invoke_registered(host, registry, &request.operation, transform, MAX_VALUE_BYTES)?;
        let TransformResult::Output(output) = result else { return Err("PluginCardEditOutputInvalid".into()); };
        let after = String::from_utf8(output.bytes).map_err(|_| "PluginCardEditOutputInvalid")?;
        if after.contains('\0') || grapheme_count(&after) > MAX_DESCRIPTION_GRAPHEMES {
            return Err("PluginCardEditOutputInvalid".into());
        }
        if after == before { return Err("PluginCardEditUnchanged".into()); }

        // Keep the complete Workbench envelope, TaskIds, attachments, and unknown fields.
        let fields = cards_v2::Fields {
            title: summary.title.clone(), description: after.clone(), hypothesis: properties.hypothesis,
            conclusion: properties.conclusion, icon: properties.icon as u16, color: properties.color,
            assets: properties.assets.into_iter().map(|asset| morrow_workbench_plugin::Asset {
                id: asset.id, name: asset.name, kind: asset.kind, bytes: asset.bytes,
            }).collect(),
        };
        let edited = cards_v2::apply(&request.card, &summary.title, &original, &cards_v2::Command::Edit(fields))
            .map_err(|_| "PluginCardEditOutputInvalid")?;
        let change = VersionedContentChange {
            operation_id: request.operation.clone(), source_card: card.encode(), title: edited.title,
            body: edited.properties, preview_text: String::new(), attachments: None,
        };
        let digest = package.digest();
        let registry_revision = registry.revision();
        let command = versioned_content_command(&change).map_err(err)?;
        let proof = hex(&Sha256::new().chain_update(digest).chain_update(registry_revision.to_be_bytes())
            .chain_update(Sha256::digest(handler_name.as_bytes())).chain_update(command).finalize());
        let preview = json!({ "card": request.card, "revision": request.revision, "operation": request.operation,
            "handler": handler_name, "proof": proof, "before": before, "after": after });
        Ok((Self { card: request.card.clone(), card_revision, digest, registry_revision, proof, change }, preview))
    }

    pub(crate) fn matches(&self, request: &Request, proof: &str) -> bool {
        self.card == request.card && self.change.operation_id == request.operation && self.proof == proof
    }

    pub(crate) fn commit(
        &self, host: &mut HostRuntime, started: Instant, registry: &Registry, package: &Package,
        permissions: &BTreeSet<GrantKind>, request: &Request, effect: &mut &'static str,
    ) -> Result<Value> {
        if registry.revision() != self.registry_revision || package.digest() != self.digest {
            return Err("PluginLibraryRevisionChanged".into());
        }
        if self.card_revision != number(&request.revision)? { return Err("PluginCardEditChanged".into()); }
        if !approved(permissions) { return Err("PluginCardPermissionRequired".into()); }
        let current = host.store_local().card(&self.card).map_err(err)?.ok_or("PluginCardChanged")?;
        if current.encode() != self.change.source_card { return Err("PluginCardChanged".into()); }
        let clock = clock(started);
        let receipt = with_grant(host, package, permissions, GrantKind::EditContent, &self.card, clock(), |host, connection| {
            *effect = "unknown";
            let receipt = host.edit_versioned_content_guarded_with_evidence(connection, &self.change, &[], clock, |_| {
                if registry.revision() == self.registry_revision { Ok(()) } else { Err(Error::RevisionConflict) }
            }).map_err(err)?;
            *effect = "committed";
            Ok(receipt)
        })?;
        Ok(json!({ "card": self.card, "operation": self.change.operation_id, "kind": "edit",
            "result": { "receipt": receipt_value(&receipt) } }))
    }
}
