use std::{sync::Mutex, time::{Duration, Instant}};

use morrow_core::{
    lifecycle::GrantKind,
    plugin_package::{Package, registry::Selection as PluginSelection},
    service_authority::proto::{Publication, record::Kind},
    service_config::{Config, proto::ContentScope},
    store::{ServiceAuthorityLease, ServiceAuthorityResource as Resource, Store},
};
use sha2::{Digest, Sha256};
use tokio_util::sync::CancellationToken;

use crate::{Result, err, plugin_endpoints::now_ms};
use super::{outbound, tls_validity::TlsValidity, vault};

pub(super) struct Live {
    lease: ServiceAuthorityLease,
    clock: Mutex<u64>,
    expires_ms: u64,
    pub(super) deadline: Instant,
    pub(super) stop: CancellationToken,
}

impl Live {
    pub(super) fn check(&self) -> morrow_core::Result<()> {
        if self.stop.is_cancelled() || Instant::now() >= self.deadline {
            return Err(morrow_core::Error::Invalid("service stopped"));
        }
        self.lease.check()?;
        let mut clock = self.clock.lock().map_err(|_| morrow_core::Error::Integrity)?;
        let now = now_ms().map_err(|_| morrow_core::Error::Invalid("service clock"))?;
        if now < *clock || now >= self.expires_ms {
            self.stop.cancel();
            return Err(morrow_core::Error::Invalid("service time changed"));
        }
        *clock = now;
        self.lease.check()?;
        if self.stop.is_cancelled() || Instant::now() >= self.deadline {
            return Err(morrow_core::Error::Invalid("service stopped"));
        }
        Ok(())
    }
}

pub(super) struct Principal {
    pub(super) id: String,
    pub(super) verifier: [u8; 32],
    pub(super) scopes: Vec<ContentScope>,
}

pub(super) fn grant_kind(kind: i32) -> Result<GrantKind> {
    match kind {
        1 => Ok(GrantKind::Rename),
        2 => Ok(GrantKind::ReadSummary),
        3 => Ok(GrantKind::QueryOperation),
        4 => Ok(GrantKind::ReadAttachment),
        5 => Ok(GrantKind::CreateContent),
        6 => Ok(GrantKind::EditContent),
        7 => Ok(GrantKind::ReadContent),
        _ => Err("PluginServiceScopeInvalid".into()),
    }
}

// The Store validates this canonical ordering before publishing a configuration.
// Keep the exact Windows service_content scope identity for request correlation.
pub(super) fn scope_digest(scopes: &[ContentScope]) -> [u8; 32] {
    fn text(hash: &mut Sha256, value: &str) {
        hash.update((value.len() as u32).to_le_bytes());
        hash.update(value.as_bytes());
    }
    let mut hash = Sha256::new();
    hash.update(b"Morrow/service-content-scopes/v1\0");
    hash.update((scopes.len() as u32).to_le_bytes());
    for scope in scopes {
        hash.update([scope.kind as u8]);
        text(&mut hash, &scope.card_id);
        if scope.attachment_id.is_empty() {
            hash.update([0]);
        } else {
            hash.update([1]);
            text(&mut hash, &scope.attachment_id);
        }
    }
    hash.finalize().into()
}

pub(super) struct Resolved {
    pub(super) config: Config,
    pub(super) publication: Publication,
    pub(super) principals: Vec<Principal>,
    pub(super) live: Live,
    pub(super) outbound: outbound::Plan,
    pub(super) protected_tls: Option<vault::Opened>,
}

pub(super) enum TlsChoice<'a> {
    Temporary(TlsValidity),
    Saved(&'a vault::Choice),
}

pub(super) struct Selection<'a> {
    pub(super) configuration: &'a str,
    pub(super) config_revision: u64,
    pub(super) config_digest: [u8; 32],
    pub(super) publication: [u8; 32],
    pub(super) publication_revision: u64,
    pub(super) package_digest: [u8; 32],
}

pub(super) fn resolve(
    store: &mut Store,
    selection: Selection<'_>,
    lifetime: Duration,
    tls: Option<TlsChoice<'_>>,
    package: &Package,
    plugin: &PluginSelection,
    outbound: &[outbound::Selected],
) -> Result<Resolved> {
    let denied = "PluginServiceApprovalChanged";
    let lease = store.pin_service_authority().map_err(err)?;
    let config = store.load_service_config(selection.configuration).map_err(err)?.ok_or(denied)?;
    let value = config.value();
    if value.disabled || value.principals.is_empty() || config.digest() != selection.config_digest
        || value.revision != selection.config_revision || value.package_sha256 != selection.package_digest
        || !value.approval_references.iter().any(|value| value.as_slice() == selection.publication)
    {
        return Err(denied.into());
    }
    let approval = store.load_service_authority(&selection.publication).map_err(err)?.ok_or(denied)?;
    let now = now_ms()?;
    approval.check_time(now).map_err(err)?;
    let Some(Kind::Publication(publication)) = approval.value().kind.as_ref() else {
        return Err(denied.into());
    };
    if approval.value().revision != selection.publication_revision
        || publication.config_id != value.id || publication.config_sha256 != selection.config_digest
        || publication.tls_required != tls.is_some()
    {
        return Err(denied.into());
    }
    let mut expires = approval.value().expires_ms;
    let mut dependencies = vec![
        Resource::Configuration(value.id.clone()),
        Resource::Inbound(selection.publication),
    ];
    let mut principals = Vec::with_capacity(value.principals.len());
    for principal in &value.principals {
        let reference: [u8; 32] = principal.authentication_reference.as_slice().try_into().map_err(err)?;
        let authentication = store.load_service_authority(&reference).map_err(err)?.ok_or(denied)?;
        authentication.check_time(now).map_err(err)?;
        let Some(Kind::Authentication(auth)) = authentication.value().kind.as_ref() else {
            return Err(denied.into());
        };
        if auth.principal_id != principal.id { return Err(denied.into()); }
        expires = expires.min(authentication.value().expires_ms);
        dependencies.push(Resource::Inbound(reference));
        principals.push(Principal {
            id: principal.id.clone(),
            verifier: auth.token_sha256.as_slice().try_into().map_err(err)?,
            scopes: principal.content_scopes.clone(),
        });
    }
    let outbound = outbound::Plan::resolve(store, package, plugin, outbound, now)?;
    dependencies.extend(outbound.dependencies());
    if let Some(until) = outbound.expires { expires = expires.min(until); }
    let (validity, protected_tls) = match tls {
        Some(TlsChoice::Temporary(validity)) => (Some(validity), None),
        Some(TlsChoice::Saved(choice)) => {
            let opened = vault::open(store, choice)?;
            dependencies.push(Resource::TlsIdentity(opened.reference));
            (Some(opened.validity), Some(opened))
        }
        None => (None, None),
    };
    if let Some(validity) = validity {
        let (before, after) = validity.authority_window()?;
        if now < before || now >= after { return Err("PluginServiceTlsExpired".into()); }
        expires = expires.min(after);
    }
    let lifetime = lifetime.min(Duration::from_millis(expires.checked_sub(now).ok_or(denied)?));
    let live = Live {
        lease: store.narrow_service_authority(&lease, &dependencies).map_err(err)?,
        clock: Mutex::new(now),
        expires_ms: expires,
        deadline: Instant::now().checked_add(lifetime).ok_or(denied)?,
        stop: CancellationToken::new(),
    };
    live.check().map_err(err)?;
    Ok(Resolved { config, publication: publication.clone(), principals, live, outbound, protected_tls })
}
