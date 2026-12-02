//! The exact saved HTTP resources selected for one approved service run.
use std::{collections::{BTreeMap, BTreeSet}, time::{Duration, Instant}};

use morrow_core::{
    io::{self, Header, HttpOutcome, Status},
    io_evidence::{Kind as MaterialKind, Material},
    io_intent::{Command, ObservationSource, Phase, Record as Intent},
    outbound_authority::{Record, proto::{Endpoint, record::Kind}},
    plugin_package::{Package, io::IoCapability, registry::Selection},
    service_resources::{self, Directory},
    store::{ServiceAuthorityResource, Store},
};
use morrow_network_listener::Error as NetworkError;
use serde::Deserialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

use crate::{Result, draft_bridge::number, err, hex, http_client, plugin_credentials, plugin_endpoints};
use super::{job::Context, with_owner};

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Selected {
    reference: String,
    revision: String,
}

struct ApprovedEndpoint {
    record: Record,
    policy: Endpoint,
    credential: Option<Record>,
}

#[derive(Default)]
pub(super) struct Plan {
    endpoints: BTreeMap<[u8; 32], ApprovedEndpoint>,
    library: [u8; 32],
    scope: Option<Header>,
    directory: Option<Header>,
    pub(super) expires: Option<u64>,
}

impl Plan {
    pub(super) fn resolve(
        store: &Store, package: &Package, selection: &Selection, requested: &[Selected], now: u64,
    ) -> Result<Self> {
        if requested.len() > selection_limit(package) { return Err("PluginServiceEndpointLimit".into()); }
        if requested.is_empty() { return Ok(Self::default()); }
        let permitted = |cap| selection.approved_io.contains(&cap) && package.io_capabilities().contains(&cap);
        if !permitted(IoCapability::HttpRequest) { return Err("PluginServiceEndpointApprovalRequired".into()); }

        let mut endpoints = BTreeMap::new();
        let mut expires = u64::MAX;
        for selected in requested {
            let reference = plugin_endpoints::fixed_digest(&selected.reference)?;
            if endpoints.contains_key(&reference) { return Err("PluginServiceEndpointDuplicate".into()); }
            let record = plugin_endpoints::load(store, &reference, number(&selected.revision)?)?;
            record.check_time(now).map_err(err)?;
            let Some(Kind::Endpoint(policy)) = record.value().kind.as_ref() else {
                return Err("PluginServiceEndpointChanged".into());
            };
            if policy.package_id != package.manifest().package_id || policy.package_sha256 != package.digest() {
                return Err("PluginServiceEndpointChanged".into());
            }
            expires = expires.min(record.value().expires_ms);
            let credential = if policy.credential_reference.is_empty() {
                None
            } else {
                if !permitted(IoCapability::CredentialUse) { return Err("PluginEndpointCredentialApprovalRequired".into()); }
                let reference = policy.credential_reference.as_slice().try_into().map_err(err)?;
                let (credential, until) = plugin_credentials::active_for_endpoint(store, selection, &policy.origin, &reference, now)?;
                expires = expires.min(until);
                Some(credential)
            };
            let policy = policy.clone();
            endpoints.insert(reference, ApprovedEndpoint { record, policy, credential });
        }

        // Same canonical selection hash as Windows StoredHttpEndpoint::selection_digest.
        let mut hash = Sha256::new();
        hash.update(b"morrow.service.outbound-selection.v1\0");
        hash.update((endpoints.len() as u64).to_le_bytes());
        for (reference, endpoint) in &endpoints {
            hash.update(reference);
            hash.update(endpoint.record.canonical_digest());
            if let Some(credential) = &endpoint.credential {
                hash.update([1]);
                hash.update(credential.canonical_digest());
            } else {
                hash.update([0]);
            }
        }
        let scope: [u8; 32] = hash.finalize().into();
        let directory = if package.manifest().required_features.iter().any(|feature| feature == service_resources::FEATURE) {
            Some(Directory {
                scope_sha256: scope,
                endpoints: endpoints.iter().map(|(reference, endpoint)| service_resources::Endpoint {
                    reference: hex(reference),
                    credential: hex(&endpoint.policy.credential_reference).into_bytes(),
                    methods: endpoint.policy.methods.clone(),
                    max_request_bytes: endpoint.policy.max_request_bytes,
                    max_response_bytes: endpoint.policy.max_response_bytes,
                    timeout_ms: endpoint.policy.timeout_ms,
                    response_frame_limit: endpoint.policy.max_frame_bytes,
                }).collect(),
            }.to_header().map_err(err)?)
        } else { None };
        Ok(Self {
            endpoints, library: store.tls_store_identity().map_err(err)?,
            scope: Some(Header { name: "morrow-outbound-scope".into(), value: hex(&scope).into_bytes() }),
            directory, expires: Some(expires),
        })
    }

    pub(super) fn allows(&self, approved: &BTreeSet<IoCapability>) -> bool {
        self.endpoints.is_empty() || (approved.contains(&IoCapability::HttpRequest) &&
            (approved.contains(&IoCapability::CredentialUse) || self.endpoints.values().all(|endpoint| endpoint.credential.is_none())))
    }

    pub(super) fn dependencies(&self) -> impl Iterator<Item = ServiceAuthorityResource> + '_ {
        self.endpoints.values().flat_map(|endpoint| {
            std::iter::once(endpoint.record.reference()).chain(endpoint.credential.iter().map(Record::reference))
        }).collect::<BTreeSet<_>>().into_iter().map(ServiceAuthorityResource::Outbound)
    }

    pub(super) fn headers(&self) -> impl Iterator<Item = Header> + '_ {
        self.scope.iter().chain(&self.directory).cloned()
    }

    pub(super) fn view(&self) -> Vec<Value> {
        self.endpoints.iter().map(|(reference, endpoint)| json!({
            "reference": hex(reference), "revision": endpoint.record.value().revision.to_string(),
            "origin": endpoint.policy.origin, "methods": endpoint.policy.methods,
            "usesCredential": endpoint.credential.is_some(),
        })).collect()
    }

    pub(super) fn call(
        &self, context: &Context, network: &tokio::runtime::Handle, wire: &[u8], response_budget: usize,
    ) -> Result<Vec<u8>> {
        context.check().map_err(err)?;
        let request = io::Request::decode(wire).map_err(err)?;
        let io::Action::SubmitHttp(submission) = request.action() else { return Err("PluginServiceEndpointDenied".into()); };
        let reference = plugin_endpoints::fixed_digest(std::str::from_utf8(&submission.endpoint).map_err(err)?)?;
        let endpoint = self.endpoints.get(&reference).ok_or("PluginServiceEndpointDenied")?;
        let policy = &endpoint.policy;
        let target = http_client::validate(policy, submission).map_err(|_| "PluginServiceEndpointDenied")?;
        let max_frame = response_budget.min(policy.max_frame_bytes as usize);
        let minimum = io::Response::encode_http(&request, &HttpOutcome {
            status: Status::OutcomeUnknown, http_status: 0, headers: Vec::new(), body: Vec::new(),
        }).map_err(err)?;
        if request.bytes().len() > policy.max_frame_bytes as usize || minimum.len() > max_frame {
            return Err("PluginServiceOutboundFrameLimit".into());
        }
        let operation = std::str::from_utf8(&submission.operation_id).map_err(err)?;
        let command = Command {
            operation_id: operation.to_owned(), subject: policy.package_id.clone(),
            package_sha256: policy.package_sha256.as_slice().try_into().map_err(err)?,
            capability: IoCapability::HttpRequest, protocol_sha256: io::schema_digest(),
            request_sha256: request.digest(), request_bytes: request.bytes().len() as u64,
            response_limit: policy.max_frame_bytes,
            approval_sha256: endpoint.approval_digest(),
            target_sha256: Sha256::digest(target.as_str().as_bytes()).into(),
        };
        let timeout = if submission.deadline_ms == 0 { policy.timeout_ms } else { policy.timeout_ms.min(submission.deadline_ms) };
        let deadline = (Instant::now() + Duration::from_millis(timeout)).min(context.deadline).min(context.live.deadline);
        let mut boundary = None;
        let outcome = network.block_on(async {
            tokio::select! {
                biased;
                _ = context.live.stop.cancelled() => Err(Status::Revoked),
                _ = context.cancel.cancelled() => Err(Status::Cancelled),
                _ = wait_revoked(context) => Err(Status::Revoked),
                result = tokio::time::timeout_at(deadline.into(), http_client::send(
                    policy, submission.clone(), target,
                    || {
                        boundary = Some(with_owner(context.identity, || context.check(), |host, _, _| {
                            claim(host.store_local_mut(), &command, &request, || context.authorize()).map_err(|_| NetworkError::Denied)
                        }).map_err(|_| Status::Denied)?);
                        context.check().map_err(|_| Status::Revoked)
                    }, None,
                    || {
                        context.check().map_err(|_| Status::Revoked)?;
                        endpoint.credential.as_ref().map(|record| {
                            plugin_credentials::open_for_endpoint(&self.library, record, &command.package_sha256, &policy.origin)
                                .map_err(|_| Status::Denied)
                        }).transpose()
                    },
                )) => result.map_err(|_| Status::Expired)?,
            }
        });
        let boundary = boundary.ok_or("PluginServiceOutboundDenied")?;
        let outcome = outcome.map_err(|_| "PluginServiceOutboundOutcomeUnknown")?;
        let frame = io::Response::encode_http(&request, &outcome).map_err(err)?;
        if frame.len() > max_frame { return Err("PluginServiceOutboundOutcomeUnknown".into()); }
        with_owner(context.identity, || Ok(()), |host, _, _| {
            observe(host.store_local_mut(), &boundary, &frame).map_err(|_| NetworkError::Transport)
        }).map_err(err)?;
        context.check().map_err(err)?;
        Ok(frame)
    }
}

pub(super) fn selection_limit(package: &Package) -> usize {
    package.io_declaration().and_then(|declaration| declaration.budget.as_ref())
        .map_or(0, |budget| (budget.max_resources as usize).min(service_resources::MAX_ENDPOINTS))
}

impl ApprovedEndpoint {
    fn approval_digest(&self) -> [u8; 32] {
        let mut hash = Sha256::new();
        hash.update(b"Morrow/HMOS/service-outbound-approval/v1\0");
        hash.update(self.record.canonical_digest());
        if let Some(credential) = &self.credential { hash.update(credential.canonical_digest()); }
        hash.finalize().into()
    }
}

async fn wait_revoked(context: &Context) {
    while context.check().is_ok() { tokio::time::sleep(Duration::from_millis(25)).await; }
}

fn claim(
    store: &mut Store, command: &Command, request: &io::Request, authorize: impl Fn() -> morrow_core::Result<()>,
) -> morrow_core::Result<Intent> {
    authorize()?;
    let prepared = match store.lookup_io_intent(&command.subject, &command.operation_id)? {
        Some(record) => {
            record.matches_command(command)?;
            if record.phase() != Phase::Prepared { return Err(morrow_core::Error::OperationConflict); }
            record
        }
        None => store.append_io_intent_local_authorized(&Intent::prepared(command.clone())?, &authorize)?,
    };
    store.reserve_io_intent_followup(command, &authorize)?;
    store.reserve_io_materials(command, &authorize)?;
    let material = Material::encode(MaterialKind::Request, &command.operation_id, &command.subject, command.request_sha256, request.bytes())?;
    store.store_io_material(&command.subject, MaterialKind::Request, &material, &authorize)?;
    store.claim_io_dispatch_local_authorized(&prepared.propose_dispatch_boundary()?, authorize)
}

fn observe(store: &mut Store, boundary: &Intent, frame: &[u8]) -> morrow_core::Result<()> {
    let command = boundary.command();
    let current = store.lookup_io_intent(&command.subject, &command.operation_id)?.ok_or(morrow_core::Error::NotFound)?;
    if current.raw() != boundary.raw() { return Err(morrow_core::Error::OperationConflict); }
    let material = Material::encode(MaterialKind::Response, &command.operation_id, &command.subject, command.request_sha256, frame)?;
    let observed = boundary.propose_observation(material.payload_sha256(), ObservationSource::OriginalResponse)?;
    store.store_io_material(&command.subject, MaterialKind::Response, &material, || Ok(()))?;
    store.append_io_intent_local_authorized(&observed, || Ok(()))?;
    Ok(())
}
