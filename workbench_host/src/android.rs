use crate::Result;
use morrow_core::{
    dispatch::Connection,
    plugin_package::Package,
    task::{Invocation, TransformResult},
    task_evidence::{
        self, Evidence,
        proto::{ExecutionBudget, TaskEvidence},
    },
};
use morrow_plugin_runtime::Limits;

impl crate::Workbench {
    /// Local import operations use a fingerprint of the original card and its files.
    /// The original receipt remains authoritative after the destination card changes.
    pub fn android_legacy_card_status(&self, card: &str, operation: &str) -> Result<&'static str> {
        use morrow_core::transaction::{self, Lookup, proto::command::Action};

        let fingerprint = operation.strip_prefix("android-legacy-v1-")
            .ok_or("invalid Android legacy import operation")?;
        if fingerprint.len() != 64
            || !fingerprint.bytes().all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
        {
            return Err("invalid Android legacy import fingerprint".into());
        }
        let store = self.local_state()?.host.store_local();
        if matches!(store.lookup_for_card(card, operation)?, Lookup::Committed(_)) {
            let (commit, receipt) = store.operation_commit(card, operation)?
                .ok_or("Android legacy import commit missing")?;
            if receipt.revision != 1 || !matches!(
                transaction::decode_command(&commit.command)?.action,
                Some(Action::CreateCard(_))
            ) {
                return Err("invalid Android legacy import receipt".into());
            }
            return Ok("imported");
        }
        if store.card(card)?.is_some() || !matches!(store.lookup(operation)?, Lookup::Absent) {
            return Ok("conflict");
        }
        Ok("missing")
    }
}

type Transport = dyn FnMut(&[u8]) -> Result<Vec<u8>> + Send;

pub(crate) struct AndroidGuest {
    pub(crate) connection: Connection,
    transport: Box<Transport>,
}

impl AndroidGuest {
    pub(crate) fn limits() -> Limits {
        Limits::default()
    }

    pub(crate) fn new(
        connection: Connection,
        transport: impl FnMut(&[u8]) -> Result<Vec<u8>> + Send + 'static,
    ) -> Self {
        Self {
            connection,
            transport: Box::new(transport),
        }
    }

    pub(crate) fn run(
        &mut self,
        package: &Package,
        invocation: &Invocation,
        capture: bool,
    ) -> Result<(Vec<u8>, Option<Evidence>)> {
        let limits = Self::limits();
        let budget = ExecutionBudget {
            fuel: limits.fuel,
            memory_bytes: limits.memory_bytes as u64,
            host_calls: limits.host_calls,
        };
        task_evidence::validate_plan(package, invocation, &budget)?;
        let frame = (self.transport)(invocation.bytes())?;
        let (fuel, completion) = frame
            .split_at_checked(8)
            .ok_or("missing isolated execution budget")?;
        let fuel_remaining = u64::from_le_bytes(fuel.try_into()?);
        if fuel_remaining > budget.fuel {
            return Err("isolated execution exceeded its fuel budget".into());
        }
        let output = match invocation.verify_transform_result(completion)? {
            TransformResult::Output(output) => output.bytes,
            TransformResult::Failure(failure) => return Err(failure.message.into()),
        };
        let declared =
            package.transform_handler(invocation.transform().ok_or("missing transform")?)?;
        if output.len() > declared.max_output_bytes as usize {
            return Err("isolated guest output exceeds its declaration".into());
        }
        // The transport delivers a successful Wasmi completion with no broker calls.
        let evidence = capture
            .then(|| {
                task_evidence::encode(TaskEvidence {
                    schema_version: task_evidence::VERSION,
                    package_archive: package.archive().to_vec(),
                    invocation: invocation.bytes().to_vec(),
                    budget: Some(budget),
                    backend: task_evidence::BACKEND.into(),
                    completion: completion.to_vec(),
                    exit_code: Some(0),
                    fuel_remaining,
                    ..Default::default()
                })
            })
            .transpose()?;
        Ok((output, evidence))
    }
}
