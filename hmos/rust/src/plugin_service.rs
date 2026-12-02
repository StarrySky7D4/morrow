//! Local administration of the Windows service configuration and authority records.
use morrow_core::{
    Error,
    plugin_package::{Package, catalog::Catalog, io::IoCapability, registry::Registry},
    service_authority::{
        Record,
        proto::{self as auth, record::Kind},
    },
    service_config::{self, Config, proto as config},
    store::Store,
};
use serde::Deserialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

use crate::{
    Result,
    draft_bridge::number,
    err, hex,
    plugin_endpoints::{DAY_MS, fixed_digest, now_ms},
};

#[cfg(test)]
#[path = "plugin_service_tests.rs"]
mod tests;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields, rename_all = "camelCase")]
pub(crate) struct Request {
    after: String,
    snapshot: String,
    config_id: String,
    config_digest: String,
    config_revision: String,
    reference: String,
    expected_revision: String,
    registry_revision: String,
    package_id: String,
    package_digest: String,
    service: String,
    handler: String,
    retention_ms: String,
    principals: Vec<Principal>,
    principal_id: String,
    lifetime_days: u32,
    listen_address: String,
    tls_required: bool,
    method: String,
    path: String,
    query_path: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Principal {
    id: String,
    authentication_reference: String,
    scopes: Vec<Scope>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Scope {
    kind: i32,
    card_id: String,
    attachment_id: String,
}

const SERVICE_CAPABILITIES: [IoCapability; 2] =
    [IoCapability::HttpListen, IoCapability::HttpPublish];
const METHODS: [&str; 7] = ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"];

pub(crate) fn handlers(package: &Package) -> &[String] {
    package
        .io_declaration()
        .filter(|io| {
            io.service_schema_sha256 == morrow_core::service::schema_digest()
                && SERVICE_CAPABILITIES
                    .iter()
                    .all(|cap| package.io_capabilities().contains(cap))
        })
        .map_or(&[], |io| io.handlers.as_slice())
}

fn key(s: &str) -> Result<[u8; 32]> {
    fixed_digest(s).map_err(|_| "PluginServiceIdentityInvalid".into())
}

fn optional_key(s: &str) -> Result<Option<[u8; 32]>> {
    (!s.is_empty()).then(|| key(s)).transpose()
}

fn next_revision(previous: u64) -> Result<u64> {
    previous
        .checked_add(1)
        .filter(|revision| *revision <= i64::MAX as u64)
        .ok_or_else(|| "PluginServiceRevisionExhausted".into())
}

fn lifetime(days: u32) -> Result<(u64, u64)> {
    if !(1..=30).contains(&days) {
        return Err("PluginServiceLifetimeInvalid".into());
    }
    let now = now_ms()?;
    Ok((
        now,
        now.checked_add(u64::from(days) * DAY_MS)
            .ok_or("PluginServiceLifetimeInvalid")?,
    ))
}

fn random_key() -> Result<[u8; 32]> {
    for _ in 0..4 {
        let mut key = [0; 32];
        getrandom::fill(&mut key).map_err(err)?;
        if key != [0; 32] {
            return Ok(key);
        }
    }
    Err("PluginServiceIdentityUnavailable".into())
}

fn principals(values: Vec<Principal>) -> Result<Vec<config::Principal>> {
    if values.len() > service_config::MAX_PRINCIPALS
        || values.iter().map(|p| p.scopes.len()).sum::<usize>() > service_config::MAX_SCOPES
    {
        return Err("PluginServiceScopeLimit".into());
    }
    let mut principals = Vec::with_capacity(values.len());
    for value in values {
        let mut content_scopes: Vec<_> = value
            .scopes
            .into_iter()
            .map(|scope| config::ContentScope {
                kind: scope.kind,
                card_id: scope.card_id,
                attachment_id: scope.attachment_id,
            })
            .collect();
        content_scopes.sort_unstable_by(|a, b| {
            (a.kind, &a.card_id, &a.attachment_id).cmp(&(b.kind, &b.card_id, &b.attachment_id))
        });
        principals.push(config::Principal {
            id: value.id,
            authentication_reference: key(&value.authentication_reference)?.to_vec(),
            content_scopes,
        });
    }
    principals.sort_unstable_by(|a, b| a.id.cmp(&b.id));
    Ok(principals)
}

fn configuration_view(config: &Config) -> Value {
    let value = config.value();
    let principals: Vec<_> = value.principals.iter().map(|principal| {
        let scopes: Vec<_> = principal.content_scopes.iter().map(|scope| json!({
            "kind": scope.kind, "cardId": scope.card_id, "attachmentId": scope.attachment_id,
        })).collect();
        json!({"id": principal.id, "authenticationReference": hex(&principal.authentication_reference), "scopes": scopes})
    }).collect();
    json!({
        "id": value.id, "revision": value.revision.to_string(), "digest": hex(&config.digest()),
        "namespace": hex(&value.namespace), "retentionMs": value.retention_ms.to_string(),
        "service": value.service, "handler": value.handler, "packageDigest": hex(&value.package_sha256),
        "disabled": value.disabled, "principals": principals,
        "approvalReferences": value.approval_references.iter().map(|reference| hex(reference)).collect::<Vec<_>>(),
    })
}

fn authority_view(record: &Record) -> Value {
    let value = record.value();
    let (kind, principal, publication) = match value.kind.as_ref().expect("validated authority") {
        Kind::Authentication(auth) => ("authentication", Some(auth.principal_id.as_str()), None),
        Kind::Publication(p) => (
            "publication",
            None,
            Some(json!({
                "configId": p.config_id, "configDigest": hex(&p.config_sha256),
                "listenAddress": p.listen_address, "tlsRequired": p.tls_required,
                "method": p.method, "path": p.path, "queryPath": p.query_path,
            })),
        ),
    };
    json!({
        "reference": hex(&record.reference()), "revision": value.revision.to_string(),
        "createdMs": value.created_ms.to_string(), "expiresMs": value.expires_ms.to_string(),
        "disabled": value.disabled, "kind": kind, "principalId": principal, "publication": publication,
    })
}

struct Admin<'a> {
    store: &'a mut Store,
    catalog: &'a Catalog,
    registry: &'a Registry,
    effect: &'a mut &'static str,
}

impl Admin<'_> {
    fn package(&self, id: &str, digest: &[u8], revision: u64, handler: &str) -> Result<()> {
        if self.registry.revision() != revision {
            return Err("PluginServiceCatalogChanged".into());
        }
        let selection = self
            .registry
            .selection(id)
            .ok_or("PluginServicePackageMissing")?;
        if selection.digest != digest {
            return Err("PluginServicePackageChanged".into());
        }
        let package = self.catalog.load(selection.digest).map_err(err)?;
        if package.manifest().package_id != id
            || !handlers(&package).iter().any(|value| value == handler)
        {
            return Err("PluginServiceHandlerNotDeclared".into());
        }
        if !SERVICE_CAPABILITIES
            .iter()
            .all(|cap| selection.approved_io.contains(cap))
        {
            return Err("PluginServicePermissionsRequired".into());
        }
        Ok(())
    }

    fn principal_expiry(
        &self,
        principals: &[config::Principal],
        now: u64,
        expiry: u64,
    ) -> Result<u64> {
        if principals.is_empty() {
            return Err("PluginServicePrincipalRequired".into());
        }
        let mut expiry = expiry;
        for principal in principals {
            let reference = principal
                .authentication_reference
                .as_slice()
                .try_into()
                .map_err(|_| "PluginServiceIdentityInvalid")?;
            let record = self
                .store
                .load_service_authority(&reference)
                .map_err(err)?
                .ok_or("PluginServiceAuthenticationMissing")?;
            record.check_time(now).map_err(err)?;
            if !matches!(record.value().kind.as_ref(), Some(Kind::Authentication(a)) if a.principal_id == principal.id)
            {
                return Err("PluginServicePrincipalChanged".into());
            }
            expiry = expiry.min(record.value().expires_ms);
        }
        Ok(expiry)
    }

    fn write_result(&mut self, value: morrow_core::Result<()>) -> Result<()> {
        match value {
            Ok(()) => {
                *self.effect = "committed";
                Ok(())
            }
            Err(Error::CommitUnknown) => {
                *self.effect = "unknown";
                Err(err(Error::CommitUnknown))
            }
            Err(error) => Err(err(error)),
        }
    }

    fn issue_authentication(&mut self, args: Request, expected: u64) -> Result<Value> {
        let next = next_revision(expected)?;
        let (created, expires) = lifetime(args.lifetime_days)?;
        let reference = match optional_key(&args.reference)? {
            Some(reference) => {
                let old = self
                    .store
                    .load_service_authority(&reference)
                    .map_err(err)?
                    .ok_or("PluginServiceAuthenticationMissing")?;
                if old.value().revision != expected {
                    return Err("PluginServiceAuthorityChanged".into());
                }
                if !matches!(old.value().kind.as_ref(), Some(Kind::Authentication(a)) if a.principal_id == args.principal_id)
                {
                    return Err("PluginServicePrincipalChanged".into());
                }
                reference
            }
            None => {
                if expected != 0 {
                    return Err("PluginServiceAuthorityChanged".into());
                }
                self.unused_authority_reference()?
            }
        };
        let mut entropy = Zeroizing::new([0; 32]);
        getrandom::fill(&mut *entropy).map_err(err)?;
        if *entropy == [0; 32] {
            return Err("PluginServiceEntropyUnavailable".into());
        }
        let mut token = Zeroizing::new(String::with_capacity(64));
        use std::fmt::Write;
        for byte in entropy.iter() {
            write!(&mut *token, "{byte:02x}").map_err(err)?;
        }
        let record = Record::encode(auth::Record {
            schema_version: 1,
            reference: reference.to_vec(),
            revision: next,
            created_ms: created,
            expires_ms: expires,
            disabled: false,
            kind: Some(Kind::Authentication(auth::Authentication {
                principal_id: args.principal_id,
                token_sha256: Sha256::digest(token.as_bytes()).to_vec(),
            })),
        })
        .map_err(err)?;
        let write = self.store.save_service_authority_local(&record, expected);
        self.write_result(write)?;
        Ok(json!({"authority": authority_view(&record), "token": token.as_str()}))
    }

    fn unused_authority_reference(&self) -> Result<[u8; 32]> {
        let reference = random_key()?;
        if self
            .store
            .load_service_authority(&reference)
            .map_err(err)?
            .is_some()
        {
            return Err("PluginServiceIdentityCollision".into());
        }
        Ok(reference)
    }

    fn save_configuration(&mut self, args: Request, expected: u64) -> Result<Value> {
        let digest = key(&args.package_digest)?;
        self.package(
            &args.package_id,
            &digest,
            number(&args.registry_revision)?,
            &args.handler,
        )?;
        let (id, namespace, references) = if args.config_id.is_empty() {
            if expected != 0 {
                return Err("PluginServiceConfigurationChanged".into());
            }
            (
                format!("service-{}", hex(&random_key()?)),
                random_key()?.to_vec(),
                vec![self.unused_authority_reference()?.to_vec()],
            )
        } else {
            let old = self
                .store
                .load_service_config(&args.config_id)
                .map_err(err)?
                .ok_or("PluginServiceConfigurationMissing")?;
            if old.value().revision != expected || old.value().service != args.service {
                return Err("PluginServiceConfigurationChanged".into());
            }
            (
                args.config_id,
                old.value().namespace.clone(),
                old.value().approval_references.clone(),
            )
        };
        let config = Config::encode(config::Configuration {
            schema_version: 1,
            id,
            revision: next_revision(expected)?,
            namespace,
            retention_ms: number(&args.retention_ms)?,
            service: args.service,
            handler: args.handler,
            package_sha256: digest.to_vec(),
            disabled: false,
            principals: principals(args.principals)?,
            approval_references: references,
        })
        .map_err(err)?;
        self.principal_expiry(&config.value().principals, now_ms()?, u64::MAX)?;
        let write = self.store.save_service_config_local(&config, expected);
        self.write_result(write)?;
        Ok(json!({"configuration": configuration_view(&config)}))
    }

    fn save_publication(&mut self, args: Request, expected: u64) -> Result<Value> {
        let reference = key(&args.reference)?;
        let digest = key(&args.config_digest)?;
        let config = self
            .store
            .load_service_config(&args.config_id)
            .map_err(err)?
            .ok_or("PluginServiceConfigurationMissing")?;
        let value = config.value();
        if value.disabled
            || value.revision != number(&args.config_revision)?
            || config.digest() != digest
            || !value
                .approval_references
                .iter()
                .any(|saved| saved.as_slice() == reference)
        {
            return Err("PluginServiceConfigurationChanged".into());
        }
        self.package(
            &args.package_id,
            &value.package_sha256,
            number(&args.registry_revision)?,
            &value.handler,
        )?;
        let (created, expires) = lifetime(args.lifetime_days)?;
        let expires = self.principal_expiry(&value.principals, created, expires)?;
        if !METHODS.contains(&args.method.as_str()) {
            return Err("PluginServiceMethodInvalid".into());
        }
        let record = Record::encode(auth::Record {
            schema_version: 1,
            reference: reference.to_vec(),
            revision: next_revision(expected)?,
            created_ms: created,
            expires_ms: expires,
            disabled: false,
            kind: Some(Kind::Publication(auth::Publication {
                config_id: args.config_id,
                config_sha256: digest.to_vec(),
                listen_address: args.listen_address,
                tls_required: args.tls_required,
                method: args.method,
                path: args.path,
                query_path: args.query_path,
            })),
        })
        .map_err(err)?;
        let write = self.store.save_service_authority_local(&record, expected);
        self.write_result(write)?;
        Ok(json!({"authority": authority_view(&record)}))
    }

    fn disable_configuration(&mut self, id: &str, expected: u64) -> Result<Value> {
        let mut config = self
            .store
            .load_service_config(id)
            .map_err(err)?
            .ok_or("PluginServiceConfigurationMissing")?;
        if config.value().revision != expected {
            return Err("PluginServiceConfigurationChanged".into());
        }
        if !config.value().disabled {
            let mut value = config.value().clone();
            value.revision = next_revision(expected)?;
            value.disabled = true;
            config = Config::encode(value).map_err(err)?;
            let write = self.store.save_service_config_local(&config, expected);
            self.write_result(write)?;
        }
        *self.effect = "committed";
        Ok(json!({"configuration": configuration_view(&config)}))
    }

    fn disable_authority(&mut self, reference: [u8; 32], expected: u64) -> Result<Value> {
        let mut record = self
            .store
            .load_service_authority(&reference)
            .map_err(err)?
            .ok_or("PluginServiceAuthorityMissing")?;
        if record.value().revision != expected {
            return Err("PluginServiceAuthorityChanged".into());
        }
        if !record.value().disabled {
            let mut value = record.value().clone();
            value.revision = next_revision(expected)?;
            value.disabled = true;
            record = Record::encode(value).map_err(err)?;
            let write = self.store.save_service_authority_local(&record, expected);
            self.write_result(write)?;
        }
        *self.effect = "committed";
        Ok(json!({"authority": authority_view(&record)}))
    }
}

pub(crate) fn execute(
    store: &mut Store,
    catalog: &Catalog,
    registry: &Registry,
    action: &str,
    args: Request,
    effect: &mut &'static str,
) -> Result<Value> {
    match action {
        "plugin_service_configurations" => {
            let page = store
                .list_service_configs_local(
                    (!args.after.is_empty()).then_some(args.after.as_str()),
                    optional_key(&args.snapshot)?,
                    1,
                )
                .map_err(err)?;
            return Ok(
                json!({"configurations": page.configs.iter().map(configuration_view).collect::<Vec<_>>(),
                "snapshot": hex(&page.snapshot), "after": page.next}),
            );
        }
        "plugin_service_authorities" => {
            let page = store
                .list_service_authorities_local(
                    optional_key(&args.after)?,
                    optional_key(&args.snapshot)?,
                    2,
                )
                .map_err(err)?;
            return Ok(
                json!({"authorities": page.records.iter().map(authority_view).collect::<Vec<_>>(),
                "snapshot": hex(&page.snapshot), "after": page.next.map(|reference| hex(&reference))}),
            );
        }
        _ => {}
    }
    let expected = number(&args.expected_revision)?;
    let mut admin = Admin {
        store,
        catalog,
        registry,
        effect,
    };
    match action {
        "plugin_service_issue_authentication" => admin.issue_authentication(args, expected),
        "plugin_service_save_configuration" => admin.save_configuration(args, expected),
        "plugin_service_save_publication" => admin.save_publication(args, expected),
        "plugin_service_disable_configuration" => {
            admin.disable_configuration(&args.config_id, expected)
        }
        "plugin_service_disable_authority" => {
            admin.disable_authority(key(&args.reference)?, expected)
        }
        _ => Err("UnknownPluginAction".into()),
    }
}
