//! Temporary Windows scheduling hint for the thread opening a supervised library.
//! Never change the process, worker threads, priority classes or the power plan.
use std::mem::size_of;
use windows_sys::Win32::System::{
    Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS},
    Threading::{
        GetCurrentProcess, GetCurrentThread, GetProcessInformation, GetThreadInformation,
        PROCESS_POWER_THROTTLING_CURRENT_VERSION, PROCESS_POWER_THROTTLING_STATE,
        ProcessPowerThrottling, SetThreadInformation, THREAD_POWER_THROTTLING_CURRENT_VERSION,
        THREAD_POWER_THROTTLING_EXECUTION_SPEED, THREAD_POWER_THROTTLING_STATE,
        ThreadPowerThrottling,
    },
};

type ThreadPolicy = THREAD_POWER_THROTTLING_STATE;
type ProcessPolicy = PROCESS_POWER_THROTTLING_STATE;

const AUTOMATIC: ThreadPolicy = ThreadPolicy {
    Version: THREAD_POWER_THROTTLING_CURRENT_VERSION,
    ControlMask: 0,
    StateMask: 0,
};

const INTERACTIVE: ThreadPolicy = ThreadPolicy {
    ControlMask: THREAD_POWER_THROTTLING_EXECUTION_SPEED,
    ..AUTOMATIC
};

fn eligible(power: SYSTEM_POWER_STATUS, process: ProcessPolicy, thread: ThreadPolicy) -> bool {
    // Unknown power source, energy saver, unsupported versions and any explicit
    // policy (including EcoQoS) all leave scheduling entirely to Windows.
    power.ACLineStatus == 1
        && power.SystemStatusFlag == 0
        && process.Version == PROCESS_POWER_THROTTLING_CURRENT_VERSION
        && process.ControlMask == 0
        && process.StateMask == 0
        && thread.Version == AUTOMATIC.Version
        && thread.ControlMask == 0
        && thread.StateMask == 0
}

fn current_policy() -> Option<ThreadPolicy> {
    let mut thread = AUTOMATIC;
    // SAFETY: the pseudo-handle belongs to the calling thread. The class, size
    // and writable storage match, and the call retains neither handle nor data.
    let ok = unsafe {
        GetThreadInformation(
            GetCurrentThread(),
            ThreadPowerThrottling,
            (&raw mut thread).cast(),
            size_of::<ThreadPolicy>() as u32,
        )
    };
    (ok != 0).then_some(thread)
}

fn can_request() -> bool {
    let mut power = SYSTEM_POWER_STATUS::default();
    let mut process = ProcessPolicy {
        Version: PROCESS_POWER_THROTTLING_CURRENT_VERSION,
        ..Default::default()
    };
    // SAFETY: both outputs are initialized and sized for their respective
    // synchronous APIs. The process pseudo-handle is borrowed for this call.
    let ok = unsafe {
        GetSystemPowerStatus(&raw mut power) != 0
            && GetProcessInformation(
                GetCurrentProcess(),
                ProcessPowerThrottling,
                (&raw mut process).cast(),
                size_of::<ProcessPolicy>() as u32,
            ) != 0
    };
    ok && current_policy().is_some_and(|thread| eligible(power, process, thread))
}

fn set_current(policy: ThreadPolicy) -> bool {
    // SAFETY: a current-thread pseudo-handle is valid throughout this synchronous
    // call. The pointer refers to a fully initialized matching structure.
    unsafe {
        SetThreadInformation(
            GetCurrentThread(),
            ThreadPowerThrottling,
            (&raw const policy).cast(),
            size_of::<ThreadPolicy>() as u32,
        ) != 0
    }
}

fn still_ours(policy: ThreadPolicy) -> bool {
    policy.Version == INTERACTIVE.Version
        && policy.ControlMask == INTERACTIVE.ControlMask
        && policy.StateMask == INTERACTIVE.StateMask
}

// A later, different explicit request belongs to its caller. If a second query
// fails, still attempt to undo our own successful request on this thread.
fn restore_if_unchanged(
    observed: Option<ThreadPolicy>,
    set: impl FnOnce(ThreadPolicy) -> bool,
) -> bool {
    if observed.is_some_and(|policy| !still_ours(policy)) {
        return true;
    }
    set(AUTOMATIC)
}

/// Run the synchronous startup operation exactly once. A hint is optional:
/// unsupported systems and failed requests take the unmodified path.
pub fn with_startup_qos<T>(open: impl FnOnce() -> T) -> T {
    with_policy(can_request(), current_policy, set_current, open)
}

fn with_policy<T>(
    request: bool,
    read: impl Fn() -> Option<ThreadPolicy>,
    set: impl Fn(ThreadPolicy) -> bool,
    open: impl FnOnce() -> T,
) -> T {
    // Keep this guard private and on this stack. A thread pseudo-handle used
    // after moving a public guard to a different thread would target its caller.
    struct Restore<F: Fn() -> bool>(F);
    impl<F: Fn() -> bool> Drop for Restore<F> {
        fn drop(&mut self) {
            if !(self.0)() {
                // Never replace a database error or panic while unwinding.
                use std::io::Write;
                let _ = writeln!(
                    std::io::stderr(),
                    "Unable to restore the startup thread scheduling hint"
                );
            }
        }
    }

    let _restore =
        (request && set(INTERACTIVE)).then(|| Restore(|| restore_if_unchanged(read(), &set)));
    open()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{cell::RefCell, panic::catch_unwind};

    fn masks(policy: ThreadPolicy) -> (u32, u32, u32) {
        (policy.Version, policy.ControlMask, policy.StateMask)
    }

    #[test]
    fn only_known_mains_power_with_automatic_scheduling_is_eligible() {
        let mains = SYSTEM_POWER_STATUS {
            ACLineStatus: 1,
            ..Default::default()
        };
        let auto = ProcessPolicy {
            Version: PROCESS_POWER_THROTTLING_CURRENT_VERSION,
            ..Default::default()
        };
        assert!(eligible(mains, auto, AUTOMATIC));
        for status in [0, 255] {
            assert!(!eligible(
                SYSTEM_POWER_STATUS {
                    ACLineStatus: status,
                    ..mains
                },
                auto,
                AUTOMATIC
            ));
        }
        for flag in [1, 255] {
            assert!(!eligible(
                SYSTEM_POWER_STATUS {
                    SystemStatusFlag: flag,
                    ..mains
                },
                auto,
                AUTOMATIC
            ));
        }
        for (version, control, state) in [
            (0, 0, 0),
            (2, 0, 0),
            (1, 1, 0),
            (1, 1, 1),
            (1, 0, 1),
            (1, 4, 0),
        ] {
            let thread = ThreadPolicy {
                Version: version,
                ControlMask: control,
                StateMask: state,
            };
            let process = ProcessPolicy {
                Version: version,
                ControlMask: control,
                StateMask: state,
            };
            assert!(!eligible(mains, auto, thread));
            assert!(!eligible(mains, process, AUTOMATIC));
        }
    }

    #[test]
    fn skipped_or_rejected_request_never_resets_the_existing_policy() {
        for offer in [false, true] {
            let calls = RefCell::new(Vec::new());
            let value = with_policy(
                offer,
                || Some(INTERACTIVE),
                |policy| {
                    calls.borrow_mut().push(masks(policy));
                    false
                },
                || {
                    calls.borrow_mut().push((0, 0, 0));
                    42
                },
            );
            assert_eq!(value, 42);
            let mut expected = Vec::new();
            if offer {
                expected.push((1, 1, 0));
            }
            expected.push((0, 0, 0));
            assert_eq!(calls.into_inner(), expected);
        }
    }

    #[test]
    fn automatic_policy_is_restored_before_success_or_error_is_returned() {
        for result in [Ok(27), Err("open failed")] {
            let calls = RefCell::new(Vec::new());
            let answer = with_policy(
                true,
                || Some(INTERACTIVE),
                |policy| {
                    calls.borrow_mut().push(masks(policy));
                    true
                },
                || {
                    calls.borrow_mut().push((0, 0, 0));
                    result
                },
            );
            assert_eq!(answer, result);
            assert_eq!(calls.into_inner(), [(1, 1, 0), (0, 0, 0), (1, 0, 0)]);
        }
    }

    #[test]
    fn unwind_restores_on_the_original_thread() {
        let calls = std::sync::Mutex::new(Vec::new());
        let id = std::thread::current().id();
        let result = catch_unwind(|| {
            with_policy(
                true,
                || Some(INTERACTIVE),
                |policy| {
                    calls
                        .lock()
                        .unwrap()
                        .push((std::thread::current().id(), masks(policy)));
                    true
                },
                || panic!("open failed"),
            )
        });
        assert!(result.is_err());
        assert_eq!(*calls.lock().unwrap(), [(id, (1, 1, 0)), (id, (1, 0, 0))]);
    }

    #[test]
    fn restore_respects_a_new_policy_and_handles_a_failed_readback() {
        let eco = ThreadPolicy {
            StateMask: THREAD_POWER_THROTTLING_EXECUTION_SPEED,
            ..INTERACTIVE
        };
        for observed in [
            eco,
            AUTOMATIC,
            ThreadPolicy {
                Version: 2,
                ..INTERACTIVE
            },
        ] {
            assert!(restore_if_unchanged(Some(observed), |_| panic!(
                "overrode a newer policy"
            )));
        }
        for observed in [Some(INTERACTIVE), None] {
            let mut calls = Vec::new();
            let restored = restore_if_unchanged(observed, |policy| {
                calls.push(masks(policy));
                false
            });
            assert!(!restored);
            assert_eq!(calls, [(1, 0, 0)]);
        }
    }

    #[test]
    fn native_startup_scope_leaves_the_calling_thread_unchanged() {
        let before = current_policy().map(masks);
        let result = with_startup_qos(|| {
            let during = current_policy().map(masks);
            assert!(during == before || during == Some(masks(INTERACTIVE)));
            with_startup_qos(|| assert_eq!(current_policy().map(masks), during));
            assert_eq!(current_policy().map(masks), during);
            123
        });
        assert_eq!(result, 123);
        assert_eq!(current_policy().map(masks), before);
    }
}
