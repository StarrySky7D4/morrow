//! Correlate each broker dispatch with the exact live import and its reservation.
use super::*;

impl RouteContext<'_> {
    /// Validate a host-issued endpoint grant against this exact managed import.
    /// The returned monitor can be moved into an asynchronous transport without
    /// borrowing the host or keeping worker-state locks alive.
    pub fn authorize_http(
        &mut self,
        grant: &crate::http_io::HttpGrant,
    ) -> io_execution::Result<crate::http_io::HttpCallGuard> {
        if self.http_guard.is_some() {
            return Err(io_execution::Error::Duplicate);
        }
        let authority = self
            .control
            .authority
            .as_ref()
            .ok_or(io_execution::Error::Denied)?;
        let guard = grant
            .authorize(
                self.host,
                self.instance,
                self.lease,
                self.request,
                self.cancel.clone(),
                Arc::clone(&authority.clock),
            )?
            .with_service_validity(self.service_validity)?
            .with_service_content(self.service_content)?;
        self.http_guard = Some(guard.clone());
        Ok(guard)
    }
    fn prepare_dispatch(&mut self, command: &Command) -> io_execution::Result<()> {
        use io_execution::{Error, storage};
        if let Some(validity) = self.service_validity {
            validity.check()?;
        }
        if self.used {
            return Err(Error::Duplicate);
        }
        self.used = true;
        let prepared = Record::prepared(command.clone()).map_err(storage)?;
        let authority = self.control.authority.as_ref().ok_or(Error::Denied)?;
        let child = {
            let mut state = self.control.lock();
            let next = state
                .bytes
                .checked_add(command.response_limit)
                .filter(|n| *n <= self.control.limits.max_total_bytes)
                .ok_or(Error::Limit)?;
            let child = authority.with_execution_time(|now| {
                self.lease
                    .reserve_call(
                        self.host,
                        self.instance,
                        command,
                        self.request,
                        self.cancel.clone(),
                        now,
                    )
                    .map_err(Error::from)
            })?;
            state.bytes = next;
            *self.reserved = command.response_limit;
            child
        };
        let authorize = || {
            if let Some(validity) = self.service_validity {
                validity
                    .check()
                    .map_err(|_| morrow_core::Error::Invalid("expired service request"))?;
            }
            authority
                .with_execution_time(|now| {
                    if let Some(access) = self.service_content {
                        access.check_at(now)?;
                    }
                    child.check(now).map_err(Error::from)
                })
                .map_err(|_| morrow_core::Error::Invalid("inactive IO job"))
        };
        if let Some(stored) = self
            .host
            .store_local()
            .lookup_io_intent(&command.subject, &command.operation_id)
            .map_err(storage)?
        {
            stored.matches_command(command).map_err(storage)?;
            match stored.phase() {
                IntentPhase::Prepared => {}
                IntentPhase::OutcomeUnknown => {
                    self.uncertain = true;
                    return Err(Error::OutcomeUnknown);
                }
                IntentPhase::Observed => return Err(Error::Dispatched),
                IntentPhase::CancelledBeforeDispatch => return Err(Error::Cancelled),
                IntentPhase::InvalidPhase => return Err(Error::Integrity),
            }
        } else {
            self.host
                .store_local_mut()
                .append_io_intent_local_authorized(&prepared, authorize)
                .map_err(storage)?;
        }
        self.host
            .store_local_mut()
            .reserve_io_intent_followup(command, authorize)
            .map_err(storage)?;
        self.host
            .store_local_mut()
            .reserve_io_materials(command, authorize)
            .map_err(storage)?;
        let material = Material::encode(
            Kind::Request,
            &command.operation_id,
            &command.subject,
            command.request_sha256,
            self.request.bytes(),
        )
        .map_err(storage)?;
        self.host
            .store_local_mut()
            .store_io_material(&command.subject, Kind::Request, &material, authorize)
            .map_err(storage)?;
        authority.with_execution_time(|now| {
            self.broker
                .begin_in_job(self.host, self.instance, child, now)
        })?;
        Ok(())
    }
    /// Prepare one owned transport for the worker. No external effect starts
    /// until the adapter returns `RouteStart::Deferred`. No host borrow leaves
    /// this scope. Cancellation waits for actual transport exit before reclaim.
    pub fn defer_dispatch(
        &mut self,
        command: &Command,
        backend: impl FnOnce(&[u8]) -> Result<Vec<u8>, ()> + Send + 'static,
    ) -> io_execution::Result<()> {
        self.prepare_dispatch(command)?;
        self.uncertain = true;
        let guard = deferred::Guard {
            control: Arc::clone(self.control),
            validity: self.service_validity.cloned(),
            content: self.service_content.cloned(),
        };
        let ticket = match self.broker.claim_in_job(
            self.host,
            self.instance,
            &command.operation_id,
            |live| guard.check(live),
        ) {
            Ok(ticket) => ticket,
            Err(error) => {
                self.broker.retire(&command.operation_id);
                return Err(error);
            }
        };
        let request = self.request.bytes().to_vec();
        let execution_guard = guard.clone();
        self.deferred = Some(deferred::PendingDispatch {
            operation: command.operation_id.clone(),
            guard,
            run: Box::new(move || {
                ticket.execute(
                    |raw| {
                        let response = backend(raw)?;
                        let request = Request::decode(&request).map_err(|_| ())?;
                        Response::decode_http(&request, &response).map_err(|_| ())?;
                        Ok(response)
                    },
                    &mut |live| execution_guard.check(live),
                )
            }),
        });
        Ok(())
    }
    /// Persist the exact framed request, commit the send boundary, and execute
    /// one bounded HTTP-frame backend once. Resource selection remains the
    /// trusted router's responsibility; this method does not create its grant.
    pub fn dispatch(
        &mut self,
        command: &Command,
        backend: impl FnOnce(&[u8]) -> Result<Vec<u8>, ()>,
    ) -> io_execution::Result<Vec<u8>> {
        use io_execution::Error;
        self.prepare_dispatch(command)?;
        let authority = self.control.authority.as_ref().ok_or(Error::Denied)?;
        self.uncertain = true;
        let result = self.broker.dispatch_in_job(
            self.host,
            self.instance,
            &command.operation_id,
            |raw| {
                if let Some(validity) = self.service_validity {
                    validity.check().map_err(|_| ())?;
                }
                if let Some(access) = self.service_content {
                    authority
                        .with_execution_time(|now| access.check_at(now).map_err(Error::from))
                        .map_err(|_| ())?;
                }
                let response = backend(raw)?;
                Response::decode_http(self.request, &response).map_err(|_| ())?;
                Ok(response)
            },
            |live| {
                if let Some(validity) = self.service_validity {
                    validity.check()?;
                }
                authority.with_execution_time(|now| {
                    if let Some(access) = self.service_content {
                        access.check_at(now)?;
                    }
                    live.check_liveness(now)
                })
            },
        );
        // Forget only live bookkeeping, never durable Unknown/Observed history.
        self.broker.retire(&command.operation_id);
        if let Ok(response) = &result {
            self.uncertain = false;
            self.expected = Some(response.clone());
        }
        result
    }
}
