#[cfg(unix)]
#[test]
fn trusted_callback_runs_one_fixed_real_process_and_reports_exit_and_output_facts() {
    let mut f = Fixture::real_printf();
    f.propose();
    let permit = f.approve();
    let claim = f.claim(permit);
    let counter = AtomicUsize::new(0);
    let observed = f
        .host
        .execute_claimed(
            &mut f.runtime,
            &f.executor_connection,
            &f.executor,
            OP,
            claim,
            || 5,
            |intent| {
                counter.fetch_add(1, Ordering::SeqCst);
                if hash(&std::fs::read(&intent.program).map_err(|_| Error::Storage)?)
                    != intent.artifact_sha256
                {
                    return Err(Error::Denied);
                }
                let output = std::process::Command::new(&intent.program)
                    .args(&intent.argv)
                    .env_clear()
                    .envs(intent.env.iter().map(|v| (&v.name, &v.value)))
                    .current_dir(&intent.cwd)
                    .stdin(std::process::Stdio::null())
                    .output()
                    .map_err(|_| Error::Storage)?;
                Ok(ExecutionFacts {
                    exit_code: output.status.code(),
                    output_closed: true,
                    stdout_sha256: hash(&output.stdout),
                    stderr_sha256: hash(&output.stderr),
                    stdout_bytes: output.stdout.len() as u64,
                    stderr_bytes: output.stderr.len() as u64,
                })
            },
        )
        .unwrap();
    assert_eq!(observed, facts());
    assert_eq!(counter.load(Ordering::SeqCst), 1);
    let report = Request::new(
        "process-report",
        Action::Report {
            operation_id: OP.into(),
            claim,
            facts: observed,
        },
    )
    .unwrap();
    assert!(
        matches!(f.dispatch(&report,true,6),Outcome::Tool(info) if info.phase==ToolPhase::Reported && info.facts.as_ref().unwrap().exit_code==Some(0))
    );
    assert!(
        f.host
            .execute_claimed(
                &mut f.runtime,
                &f.executor_connection,
                &f.executor,
                OP,
                claim,
                || 7,
                |_| panic!("must not start second process")
            )
            .is_err()
    );
}
