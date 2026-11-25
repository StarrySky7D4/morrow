use super::{AccountState, Error, Provider, Result, Selection, Service, Workbench, selected};
use morrow_core::plugin_package::registry::ApprovedOAuthService;

impl Workbench {
    pub(super) fn saved_oauth_services(&self, sel: &Selection) -> Result<Vec<Service>> {
        let state = self.local_state()?;
        let choice = state
            .manager
            .as_ref()
            .and_then(|m| m.selection(&sel.package))
            .filter(|s| s.digest == sel.digest)
            .ok_or(Error::NotApproved)?;
        let library = state.host.store_local().tls_store_identity()?;
        let mut services = Vec::new();
        for s in &choice.oauth_services {
            let provider = Provider::reviewed(
                &s.issuer,
                &s.authorize,
                &s.token,
                &s.resource,
                &s.client_id,
                &s.scopes,
            )?;
            let key = provider.identity(&library, &sel.digest)?;
            // A copied registry cannot approve a service for a different library.
            if s.key == key {
                services.push(Service {
                    key,
                    name: s.name.clone(),
                    package: sel.package.clone(),
                    digest: sel.digest,
                    provider,
                });
            }
        }
        Ok(services)
    }

    pub(super) fn selected_oauth_service(&self, sel: &Selection, key: [u8; 32]) -> Result<Service> {
        if let Some(service) = self
            .saved_oauth_services(sel)?
            .into_iter()
            .find(|s| s.key == key)
        {
            return Ok(service);
        }
        self.oauth_accounts.service(sel, key)
    }

    pub(crate) fn approve_oauth_service(
        &mut self,
        sel: &Selection,
        name: String,
        provider: Provider,
    ) -> Result<[u8; 32]> {
        self.product_gate().check()?;
        let state = self.local_state_mut()?;
        selected(state, sel, true)?;
        if name.trim().is_empty() || name.len() > 100 || name.chars().any(char::is_control) {
            return Err(Error::Invalid.into());
        }
        let key =
            provider.identity(&state.host.store_local().tls_store_identity()?, &sel.digest)?;
        let (issuer, authorize, token, resource, client_id, scopes) = provider.review_fields();
        let approved = ApprovedOAuthService {
            key: key.into(),
            name,
            issuer: issuer.into(),
            authorize: authorize.into(),
            token: token.into(),
            resource: resource.into(),
            client_id: client_id.into(),
            scopes,
        };
        state.host.prepare_write()?;
        let manager = state.manager.as_mut().ok_or(Error::NotApproved)?;
        let mut services = manager
            .selection(&sel.package)
            .ok_or(Error::NotApproved)?
            .oauth_services
            .clone();
        match services.binary_search_by(|s| s.key.as_slice().cmp(&key)) {
            Ok(index) if services[index] == approved => return Ok(key),
            Ok(_) => return Err(Error::Invalid.into()),
            Err(index) => services.insert(index, approved),
        }
        manager.set_oauth_services(&sel.package, sel.digest, sel.revision, services)?;
        Ok(key)
    }

    pub(crate) fn remove_oauth_service(&mut self, sel: &Selection, key: [u8; 32]) -> Result<()> {
        self.product_gate().check()?;
        selected(self.local_state_mut()?, sel, false)?;
        if self
            .oauth_accounts
            .job
            .as_ref()
            .is_some_and(|j| j.service == key && j.worker.is_some())
        {
            return Err(Error::Busy.into());
        }
        // End every account's existing resource access before forgetting how to withdraw it.
        let mut cursor = None;
        let mut snapshot = None;
        loop {
            let (rows, current, next) = self.oauth_account_page(sel, key, cursor, snapshot)?;
            if rows.iter().any(|row| row.state != AccountState::SignedOut) {
                return Err(Error::Busy.into());
            }
            let Some(after) = next else { break };
            cursor = Some(after);
            snapshot = Some(current);
        }
        let state = self.local_state_mut()?;
        state.host.prepare_write()?;
        let manager = state.manager.as_mut().ok_or(Error::NotApproved)?;
        let mut services = manager
            .selection(&sel.package)
            .ok_or(Error::NotApproved)?
            .oauth_services
            .clone();
        let index = services
            .binary_search_by(|s| s.key.as_slice().cmp(&key))
            .map_err(|_| Error::NotApproved)?;
        services.remove(index);
        manager.set_oauth_services(&sel.package, sel.digest, sel.revision, services)?;
        Ok(())
    }
}
