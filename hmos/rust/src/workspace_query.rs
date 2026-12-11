//! Durable delivery for trusted-local workspace filters. The archive binds
//! the shared filter request to a card snapshot and the final membership.
//! The native filter runs locally and supplies no guest invocation evidence.
use crate::{Engine, Reply, Request, err, query_plan_v2, query_v2, workspace};
use morrow_core::{
    Error,
    read_archive::{Budget, Finish, Plan},
    read_capture::{MAX_STATES, Phase, State},
    store::Store,
};
use morrow_workbench_plugin::query_v2_codec;
use prost::Message;
use serde::Serialize;

const SUBJECT: &str = "morrow.hmos.workspace.query.v2";
const REQUEST_TYPE: &str = "morrow.workbench.query.filter.v2";
const CONTEXT_TYPE: &str = "morrow.hmos.query.readpoint.v1";
const CENSUS_TYPE: &str = "morrow.hmos.query.census.v1";
const RESPONSE_TYPE: &str = "morrow.hmos.query.membership.v1";
const CAPACITY_REASON: &str = "query_archive_capacity";

#[derive(Message)]
struct SnapshotContext {
    #[prost(uint32, tag = "1")]
    database_version: u32,
    #[prost(uint64, tag = "2")]
    operation_sequence: u64,
    #[prost(bytes = "vec", tag = "3")]
    operation_sha256: Vec<u8>,
}

#[derive(Message)]
struct Census {
    #[prost(uint64, tag = "1")]
    count: u64,
    #[prost(bytes = "vec", tag = "2")]
    sha256: Vec<u8>,
}

#[derive(Message)]
struct Membership {
    #[prost(string, repeated, tag = "1")]
    ids: Vec<String>,
}

#[derive(Debug, Serialize)]
pub(crate) struct QueryReply {
    operation: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    failure: Option<FailureKind>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
enum FailureKind {
    Unknown,
    Terminal,
    Capacity,
    CapacityTerminal,
}

struct Failure {
    kind: FailureKind,
    message: String,
}

impl Failure {
    fn unknown(message: impl std::fmt::Display) -> Self {
        Self {
            kind: FailureKind::Unknown,
            message: err(message),
        }
    }

    fn terminal(message: impl std::fmt::Display) -> Self {
        Self {
            kind: FailureKind::Terminal,
            message: err(message),
        }
    }

    fn capacity(terminal: bool) -> Self {
        let kind = if terminal {
            FailureKind::CapacityTerminal
        } else {
            FailureKind::Capacity
        };
        Self {
            kind,
            message: err(Error::ArchiveCapacity),
        }
    }
}

pub(crate) fn conditions(request: &Request) -> query_v2::Conditions {
    query_v2::Conditions {
        section: request.section.clone(),
        filter: request.filter.clone(),
        text: request.text.clone(),
        sort: request.sort.clone(),
    }
}

fn valid_operation(operation: &str) -> bool {
    operation.strip_prefix("query-").is_some_and(|suffix| {
        suffix.len() == 32
            && suffix
                .bytes()
                .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    })
}

fn matches_plan(state: &State, plan: &Plan) -> bool {
    state.plan() == plan && state.context_type() == CONTEXT_TYPE
}

fn deliver(store: &Store, plan: &Plan) -> Result<Vec<String>, Failure> {
    // lookup_read_capture already checks the capture/manifest association.
    let observed = store
        .lookup_read(SUBJECT, &plan.operation_id)
        .map_err(Failure::unknown)?
        .ok_or_else(|| Failure::unknown("WorkspaceQueryResultMissing"))?;
    let data = observed.data();
    if data.request_type != REQUEST_TYPE
        || data.request != plan.request
        || data.response_type != RESPONSE_TYPE
    {
        return Err(Failure::unknown("WorkspaceQueryResultMismatch"));
    }
    let result = Membership::decode(data.response.as_slice()).map_err(Failure::unknown)?;
    if result.ids.len() > workspace::WORKSPACE_CARD_LIMIT {
        return Err(Failure::unknown("WorkspaceQueryResultLimit"));
    }
    Ok(result.ids)
}

fn terminal(state: &State) -> Failure {
    if state.reason() == CAPACITY_REASON {
        Failure::capacity(true)
    } else {
        Failure::terminal(state.reason())
    }
}

impl Engine {
    pub(crate) fn workspace_query(&mut self, request: Request) -> Reply {
        let (mut reply, failure) = match self.read_workspace_query(&request) {
            Ok(ids) => (
                Reply {
                    ids,
                    ..Reply::empty(self.effect)
                },
                None,
            ),
            Err(error) => (
                Reply {
                    effect: self.effect,
                    ..Reply::failure(error.message)
                },
                Some(error.kind),
            ),
        };
        reply.query = Some(QueryReply {
            operation: request.operation,
            failure,
        });
        reply
    }

    fn read_workspace_query(&mut self, request: &Request) -> Result<Vec<String>, Failure> {
        if !self.workspace_mode
            || request.query_scope.as_deref() != Some(self.library_scope.as_str())
        {
            return Err(Failure::terminal("WorkspaceQueryScopeMismatch"));
        }
        if !valid_operation(&request.operation) {
            return Err(Failure::terminal("InvalidWorkspaceQueryOperation"));
        }
        let conditions = conditions(request);
        let encoded = query_v2_codec::encode_request(&query_v2::Request::Filter {
            conditions: conditions.clone(),
            candidates: vec![],
        })
        .map_err(Failure::terminal)?;
        let plan = Plan {
            operation_id: request.operation.clone(),
            subject: SUBJECT.into(),
            request_type: REQUEST_TYPE.into(),
            request: encoded,
            response_type: RESPONSE_TYPE.into(),
            // The readpoint and census are bound as metadata. There are no archived guest chunks.
            budget: Budget {
                max_parts: 1,
                max_bytes: 1024,
            },
        };
        self.recover_workspace_queries().map_err(Failure::unknown)?;
        let previous = self
            .host
            .store_local()
            .lookup_read_capture(SUBJECT, &request.operation)
            .map_err(Failure::unknown)?;
        if let Some(state) = previous {
            if !matches_plan(&state, &plan) {
                return Err(Failure::terminal("WorkspaceQueryOperationConflict"));
            }
            return match state.phase() {
                Phase::Ready => deliver(self.host.store_local(), &plan),
                Phase::Preparing => {
                    let ended = self
                        .end_workspace_query(&state, Phase::Interrupted, "query_interrupted")
                        .map_err(Failure::unknown)?;
                    Err(terminal(&ended))
                }
                _ => Err(terminal(&state)),
            };
        }

        let mut source = workspace::Source::open(self.host.store_local(), self.card_limit(), true)
            .map_err(Failure::unknown)?;
        let point = source.readpoint();
        let context = SnapshotContext {
            database_version: point.database_version,
            operation_sequence: point.operation_sequence,
            operation_sha256: point
                .operation_sha256
                .map(|digest| digest.to_vec())
                .unwrap_or_default(),
        }
        .encode_to_vec();
        let mut owner = [0; 32];
        getrandom::fill(&mut owner).map_err(Failure::unknown)?;
        let state = match self.host.store_local_mut().begin_read_capture(
            &plan,
            CONTEXT_TYPE,
            &context,
            owner,
        ) {
            Ok(state) => {
                self.effect = "committed";
                state
            }
            Err(Error::ArchiveCapacity) => return Err(Failure::capacity(true)),
            Err(Error::OperationConflict) => {
                return Err(Failure::terminal("WorkspaceQueryOperationConflict"));
            }
            Err(Error::Limit)
                if self
                    .host
                    .store_local()
                    .read_capture_usage()
                    .is_ok_and(|usage| usage.count >= MAX_STATES) =>
            {
                return Err(Failure::capacity(true));
            }
            Err(error) => {
                if error == Error::CommitUnknown {
                    self.effect = "unknown";
                }
                return Err(Failure::unknown(error));
            }
        };
        let result = query_plan_v2::execute(&conditions, &mut source)
            .and_then(|ids| Ok((ids, source.finish_census()?)));
        let (ids, census) = match result {
            Ok(result) => result,
            Err(error) => return Err(self.fail_workspace_query(&state, error, false)),
        };
        let finish = (|| -> morrow_core::Result<()> {
            let store = self.host.store_local_mut();
            let status = store
                .lookup_read_archive(SUBJECT, &request.operation)?
                .ok_or(Error::Integrity)?;
            store.finish_read_capture_local_authorized(
                SUBJECT,
                &request.operation,
                &state.token(),
                &Finish {
                    response: Membership { ids: ids.clone() }.encode_to_vec(),
                    part_count: 0,
                    logical_bytes: 0,
                    chain_sha256: status.chain_sha256,
                    metadata_type: CENSUS_TYPE.into(),
                    metadata: Census {
                        count: census.count,
                        sha256: census.sha256.to_vec(),
                    }
                    .encode_to_vec(),
                },
                &[],
                || Ok(()),
            )?;
            Ok(())
        })();
        match finish {
            Ok(()) => Ok(ids),
            Err(Error::CommitUnknown) => {
                self.effect = "unknown";
                // Resolve the persisted state before choosing whether the same operation can be retried.
                match self
                    .host
                    .store_local()
                    .lookup_read_capture(SUBJECT, &request.operation)
                {
                    Ok(Some(ready))
                        if ready.phase() == Phase::Ready && matches_plan(&ready, &plan) =>
                    {
                        self.effect = "committed";
                        deliver(self.host.store_local(), &plan)
                    }
                    _ => Err(Failure::unknown(Error::CommitUnknown)),
                }
            }
            Err(error) => {
                Err(self.fail_workspace_query(&state, err(&error), error == Error::ArchiveCapacity))
            }
        }
    }

    fn fail_workspace_query(&mut self, state: &State, error: String, capacity: bool) -> Failure {
        let reason = if capacity {
            CAPACITY_REASON
        } else {
            "query_execution_failed"
        };
        let ended = self
            .end_workspace_query(state, Phase::Failed, reason)
            .is_ok();
        if capacity {
            Failure::capacity(ended)
        } else if ended {
            Failure::terminal(error)
        } else {
            Failure::unknown(error)
        }
    }

    fn end_workspace_query(
        &mut self,
        state: &State,
        phase: Phase,
        reason: &str,
    ) -> morrow_core::Result<State> {
        let ended = self.host.store_local_mut().end_read_capture(
            SUBJECT,
            &state.plan().operation_id,
            &state.token(),
            phase,
            reason,
        );
        match ended {
            Ok(_) => self.effect = "committed",
            Err(Error::CommitUnknown) => self.effect = "unknown",
            _ => {}
        }
        ended
    }

    fn recover_workspace_queries(&mut self) -> morrow_core::Result<()> {
        if self.recovered_workspace_queries {
            return Ok(());
        }
        let mut after = String::new();
        // The library has a single owning Engine and the commands are serialized.
        // Any remaining preparing capture from this adapter has lost its snapshot.
        loop {
            let states = self.host.store_local().list_read_captures(&after, 128)?;
            let Some(last) = states.last() else {
                break;
            };
            after.clone_from(&last.plan().operation_id);
            for state in states {
                if state.plan().subject == SUBJECT
                    && state.context_type() == CONTEXT_TYPE
                    && state.phase() == Phase::Preparing
                {
                    self.end_workspace_query(&state, Phase::Interrupted, "query_interrupted")?;
                }
            }
        }
        self.recovered_workspace_queries = true;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use morrow_core::read_archive::RetentionBudget;

    fn open(path: &std::path::Path) -> Engine {
        let mut engine = Engine::open(path).unwrap();
        engine.workspace_mode = true;
        engine
    }

    fn command(sequence: u64) -> Request {
        Request {
            action: "workspace_query".into(),
            operation: format!("query-{sequence:032x}"),
            query_scope: Some(String::new()),
            section: "概览".into(),
            sort: "最近添加".into(),
            filter: "全部".into(),
            ..Request::default()
        }
    }

    fn create(engine: &mut Engine, id: &str) {
        let created = engine
            .execute(Request {
                action: "create".into(),
                operation: format!("seed-{id}"),
                id: id.into(),
                title: id.into(),
                category: "灵感".into(),
                stage: "待整理".into(),
                ..Request::default()
            })
            .unwrap();
        assert!(created.ok);
    }

    #[test]
    fn workspace_query_redelivers_committed_membership_after_reopen() {
        let root = tempfile::tempdir().unwrap();
        let path = root.path().join("hmos-development.sqlite");
        let mut engine = open(&path);
        create(&mut engine, "first");
        let first = engine.execute(command(1)).unwrap();
        assert!(first.ok, "{}", first.error);
        assert_eq!(first.ids, ["first"]);
        assert_eq!(first.effect, "committed");
        let state = engine
            .host
            .store_local()
            .lookup_read_capture(SUBJECT, &command(1).operation)
            .unwrap()
            .unwrap();
        let point = SnapshotContext::decode(state.context()).unwrap();
        assert_eq!(point.operation_sequence, 1);
        assert_eq!(point.operation_sha256.len(), 32);
        drop(engine);

        let mut engine = open(&path);
        create(&mut engine, "second");
        let retry = engine.execute(command(1)).unwrap();
        assert!(retry.ok, "{}", retry.error);
        assert_eq!(retry.ids, ["first"]);
        assert_eq!(retry.effect, "not_committed");
        let mut changed = command(1);
        changed.text = "second".into();
        let conflict = engine.execute(changed).unwrap();
        assert_eq!(conflict.query.unwrap().failure, Some(FailureKind::Terminal));
        let fresh = engine.execute(command(2)).unwrap();
        assert_eq!(fresh.ids, ["second", "first"]);
    }

    #[test]
    fn workspace_query_interrupts_stale_preparation_for_its_own_subject() {
        let root = tempfile::tempdir().unwrap();
        let path = root.path().join("hmos-development.sqlite");
        let mut engine = open(&path);
        let command = command(1);
        let bytes = query_v2_codec::encode_request(&query_v2::Request::Filter {
            conditions: conditions(&command),
            candidates: vec![],
        })
        .unwrap();
        let plan = Plan {
            operation_id: command.operation.clone(),
            subject: SUBJECT.into(),
            request_type: REQUEST_TYPE.into(),
            request: bytes,
            response_type: RESPONSE_TYPE.into(),
            budget: Budget {
                max_parts: 1,
                max_bytes: 1024,
            },
        };
        let store = engine.host.store_local_mut();
        store
            .begin_read_capture(&plan, CONTEXT_TYPE, &[], [7; 32])
            .unwrap();
        let mut other = plan.clone();
        other.operation_id = "other-preparing".into();
        other.subject = "foreign-query-adapter".into();
        store
            .begin_read_capture(&other, CONTEXT_TYPE, &[], [8; 32])
            .unwrap();
        drop(engine);

        let mut engine = open(&path);
        let interrupted = engine.execute(command).unwrap();
        assert_eq!(
            interrupted.query.unwrap().failure,
            Some(FailureKind::Terminal)
        );
        assert_eq!(interrupted.error, "query_interrupted");
        let store = engine.host.store_local();
        let owned = store
            .lookup_read_capture(SUBJECT, &plan.operation_id)
            .unwrap()
            .unwrap();
        assert_eq!(owned.phase(), Phase::Interrupted);
        let unrelated = store
            .lookup_read_capture(&other.subject, &other.operation_id)
            .unwrap()
            .unwrap();
        assert_eq!(unrelated.phase(), Phase::Preparing);
    }

    #[test]
    fn workspace_query_reports_archive_capacity_and_preserves_ready_results() {
        let root = tempfile::tempdir().unwrap();
        let mut engine = open(&root.path().join("hmos-development.sqlite"));
        create(&mut engine, "first");
        let store = engine.host.store_local_mut();
        store
            .set_read_archive_retention_budget(RetentionBudget {
                max_archives: 1,
                ..RetentionBudget::default()
            })
            .unwrap();
        assert!(engine.execute(command(1)).unwrap().ok);
        let denied = engine.execute(command(2)).unwrap();
        assert_eq!(
            denied.query.unwrap().failure,
            Some(FailureKind::CapacityTerminal)
        );
        assert_eq!(denied.error, "ArchiveCapacity");
        assert!(denied.ids.is_empty());
        assert_eq!(engine.execute(command(1)).unwrap().ids, ["first"]);
        let mut different_library = command(1);
        different_library.query_scope = Some("other-library".into());
        let mismatch = engine.execute(different_library).unwrap();
        assert_eq!(mismatch.query.unwrap().failure, Some(FailureKind::Terminal));
        assert!(mismatch.ids.is_empty());
    }
}
