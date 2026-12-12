//! Query-local static preparation. Only the owner instantiates or runs a guest.
use super::{Fault, Limits, ObservationPreparation, Package, Runner};
use crate::package::PreparedPackage;
use std::{
    sync::{
        Arc,
        mpsc::{Receiver, SyncSender, sync_channel},
    },
    thread::{Builder, JoinHandle},
};

pub(super) struct Worker {
    digest: [u8; 32],
    module: Arc<[u8]>,
    requests: SyncSender<Limits>,
    replies: Receiver<Result<Runner, Fault>>,
    handle: JoinHandle<()>,
    pending: Option<Limits>,
}

impl Worker {
    fn start(package: &Package) -> Option<Self> {
        let module: Arc<[u8]> = Arc::from(package.module());
        let bytes = module.clone();
        let (requests, work) = sync_channel(1);
        let (finished, replies) = sync_channel(1);
        let handle = Builder::new()
            .name("morrow-query-prepare".into())
            .spawn(move || {
                while let Ok(limits) = work.recv() {
                    // Wasmi charges translation fuel on first use. Never share a
                    // module or engine between two observations.
                    if finished.send(Runner::new_task(&bytes, limits)).is_err() {
                        break;
                    }
                }
            })
            .ok()?;
        Some(Self {
            digest: package.digest(),
            module,
            requests,
            replies,
            handle,
            pending: None,
        })
    }

    pub(super) fn take(
        &mut self,
        package: &Package,
        limits: Limits,
    ) -> Option<Result<Runner, Fault>> {
        let pending = self.pending.take()?;
        let result = self.replies.recv().ok()?;
        (pending.fuel == limits.fuel
            && pending.memory_bytes == limits.memory_bytes
            && pending.host_calls == limits.host_calls
            && self.digest == package.digest()
            && self.module.as_ref() == package.module())
        .then_some(result)
    }
}

impl ObservationPreparation {
    /// Best effort only. A missing worker or a different next package or budget
    /// falls back to synchronous preparation at the original validation boundary.
    pub fn prepare_next(&mut self, package: &PreparedPackage, remaining: u64) {
        self.prepare_with(package, remaining, Worker::start)
    }

    fn prepare_with(
        &mut self,
        package: &PreparedPackage,
        remaining: u64,
        start: impl FnOnce(&Package) -> Option<Worker>,
    ) {
        if remaining == 0 || self.start_failed {
            return;
        }
        if self.worker.is_none() {
            self.worker = start(package.package());
        }
        let Some(worker) = &mut self.worker else {
            // Under resource pressure, avoid copying the module and requesting
            // a new OS thread for each remaining batch of this query.
            self.start_failed = true;
            return;
        };
        if worker.pending.is_some() || worker.digest != package.package().digest() {
            return;
        }
        let mut limits = package.limits();
        limits.fuel = limits.fuel.min(remaining);
        if worker.requests.try_send(limits).is_ok() {
            worker.pending = Some(limits);
        }
    }
}

impl Drop for ObservationPreparation {
    fn drop(&mut self) {
        if let Some(worker) = self.worker.take() {
            // Disconnect both directions before joining, including early errors
            // while a result is pending or the worker is idle between batches.
            drop(worker.requests);
            drop(worker.replies);
            let _ = worker.handle.join();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn package(id: &str) -> PreparedPackage {
        let wasm = wat::parse_str(
            r#"(module (memory (export "memory") 1)
               (func (export "morrow_run") (result i32) unreachable))"#,
        )
        .unwrap();
        let manifest = Package::manifest_for_task(id, "1.0.0", &wasm, vec![]);
        PreparedPackage::new(Package::build(manifest, &wasm).unwrap(), Limits::default()).unwrap()
    }

    #[test]
    fn failed_worker_start_keeps_only_this_query_synchronous() {
        let package = package("test.fallback");
        let mut preparation = ObservationPreparation::default();
        let mut attempts = 0;
        for remaining in [0, u64::MAX, 10, 1] {
            preparation.prepare_with(&package, remaining, |_| {
                assert_ne!(remaining, 0);
                attempts += 1;
                None
            });
            assert!(preparation.worker.is_none());
        }
        assert_eq!(attempts, 1);
        preparation.prepare_next(&package, u64::MAX);
        assert!(preparation.worker.is_none());
        assert!(
            preparation
                .runner(package.package(), package.limits())
                .is_ok()
        );

        let mut next = ObservationPreparation::default();
        next.prepare_next(&package, u64::MAX);
        assert!(next.worker.is_some());
    }

    #[test]
    fn one_worker_prepares_one_cold_runner_per_request_and_joins_with_pending_work() {
        let package = package("test.cold");
        let mut preparation = ObservationPreparation::default();
        preparation.prepare_next(&package, 0);
        assert!(preparation.worker.is_none());
        preparation.prepare_next(&package, u64::MAX);
        let worker = preparation.worker.as_ref().unwrap();
        let thread = worker.handle.thread().id();
        let module = Arc::downgrade(&worker.module);
        preparation.prepare_next(&package, 1);
        let worker = preparation.worker.as_mut().unwrap();
        assert!(
            worker
                .take(package.package(), package.limits())
                .unwrap()
                .is_ok()
        );
        assert!(worker.take(package.package(), package.limits()).is_none());
        preparation.prepare_next(&package, 1);
        assert_eq!(
            preparation.worker.as_ref().unwrap().handle.thread().id(),
            thread
        );
        drop(preparation);
        assert!(module.upgrade().is_none());
    }

    #[test]
    fn other_package_or_changed_limit_discards_preparation() {
        let first = package("test.first");
        let other = package("test.other");
        let mut preparation = ObservationPreparation::default();
        let limits = first.limits();
        for (package, next) in [
            (other.package(), limits),
            (first.package(), Limits { fuel: 1, ..limits }),
            (
                first.package(),
                Limits {
                    memory_bytes: limits.memory_bytes + 1,
                    ..limits
                },
            ),
            (
                first.package(),
                Limits {
                    host_calls: limits.host_calls + 1,
                    ..limits
                },
            ),
        ] {
            preparation.prepare_next(&first, limits.fuel);
            let worker = preparation.worker.as_mut().unwrap();
            assert!(worker.pending.is_some());
            assert!(worker.take(package, next).is_none());
            assert!(worker.pending.is_none());
        }
    }
}
