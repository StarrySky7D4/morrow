"""Run the headless Windows plugin runtime suite with fresh, shallow fixtures."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from verify_structural_repairs import revision, source_digest


ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(r'D:\build_cache')
RECEIPT = ROOT / 'docs/qualification/evidence/resume-20261105-watch/cold-watch-build.json'
LANGUAGES = ('rust', 'c', 'cpp')
REQUIRED = (
    'directory_io::watch::picker::tests::cancellation_after_confirmation_retires_the_same_captured_objects',
    'fs_watch_worker::close_refusal_tests::actual_close_refusal_retains_original_whole_owner_and_shared_capacity',
    'actual_intermediate_junction_is_refused_before_final_native_open',
    'deep_ancestry_is_rejected_without_bypassing_the_original_eight_resource_ceiling',
    'original_selected_transaction_replaces_exact_bytes_once_and_records_durable_outcome',
    'dropping_live_reader_reaps_process_before_releasing_retired_allocation',
    'abnormal_exit_is_not_inferred_from_reply_error_but_reaped_by_actual_child',
    'malformed_reply_while_child_is_live_retains_pin_until_actual_stop',
    *(f'{language}_sdk_receives_actual_original_frames' for language in LANGUAGES),
)


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def pinned_modules(directory: Path) -> dict[str, bytes]:
    # Take only names and byte identities from the historical receipt.
    # Never follow its original machine-specific paths or reuse its outcomes.
    rows = json.loads(RECEIPT.read_bytes())['SDK_modules']
    modules = {}
    for language in LANGUAGES:
        name = f'watch-{language}.wasm'
        row, = [r for r in rows if r['path'].replace('\\', '/').split('/')[-1] == name]
        path = directory / name
        if not path.is_file() or path.stat().st_size != row['bytes']:
            raise ValueError(f'Missing or wrong-sized watch module: {path}')
        data = path.read_bytes()
        if sha(data) != row['sha256']:
            raise ValueError(f'Watch module digest mismatch: {path}')
        modules[name] = data
    return modules


def prepare(cache: Path, modules: dict[str, bytes]) -> tuple[Path, dict[str, str]]:
    if not cache.is_dir() or cache.resolve() != cache or (cache / '.git').exists():
        raise ValueError(f'Expected an ordinary build cache outside Git: {cache}')
    # The volume, cache, run and test directory consume four ancestor handles.
    # An extra "tmp" component changes the resource limits exercised by the tests.
    run = Path(tempfile.mkdtemp(prefix='morrow-rt-', dir=cache))
    print(f'Runtime evidence directory: {run}', flush=True)
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith('MORROW_')}
    env.update(TEMP=str(run), TMP=str(run), TMPDIR=str(run),
               RUST_TEST_THREADS='1', CARGO_TERM_COLOR='never')
    for role in ('worker', 'native', 'picker'):
        folder = run / role
        folder.mkdir()
        env[f'MORROW_WATCH_{role.upper()}_EVIDENCE'] = str(folder)
    wasm = run / 'wasm'
    wasm.mkdir()
    for name, data in modules.items():
        with (wasm / name).open('xb') as stream:
            stream.write(data)
    env['MORROW_WATCH_SDK_MODULES'] = str(wasm)
    return run, env


def check_log(text: str) -> dict[str, int]:
    results = re.findall(
        r'^test result: ok\. (\d+) passed; 0 failed; (\d+) ignored; 0 measured; 0 filtered out;',
        text, re.MULTILINE)
    passed = re.findall(r'^test (\S+) \.\.\. ok$', text, re.MULTILINE)
    ignored = re.findall(r'^test \S+ \.\.\. ignored\b', text, re.MULTILINE)
    if (len(results) != text.count('test result:') or ' ... FAILED' in text
            or sum(int(p) for p, _ in results) != len(passed)
            or sum(int(i) for _, i in results) != len(ignored)):
        raise ValueError('Incomplete or filtered cargo test output')
    for name in REQUIRED:
        if passed.count(name) != 1:
            raise ValueError(f'Expected one passing test: {name}')
    return dict(groups=len(results), passed=len(passed), ignored=len(ignored))


def require_lines(path: Path, *lines: str) -> None:
    actual = path.read_text(encoding='utf-8').splitlines()
    for expected in lines:
        key = expected.split('=', 1)[0] + '='
        if [line for line in actual if line.startswith(key)] != [expected]:
            raise ValueError(f'{path.name} lacks one exact {expected!r}')


def check_evidence(run: Path) -> dict[str, str]:
    joins = list((run / 'native').glob('*-join.txt'))
    if not {'events-join.txt', 'junction-parent-join.txt'} <= {p.name for p in joins}:
        raise ValueError('Missing native worker join evidence')
    for path in joins:
        require_lines(path, 'original_join_returned=true', 'original_worker_succeeded=true')
    require_lines(run / 'picker' / 'native-preflight-cancel.txt',
                  'native_bridge_preflight=true', 'shown_native_dialog=false')
    for path in (run / 'picker').glob('*.txt'):
        require_lines(path, 'shown_native_dialog=false')
    # A successful test of failed close must still record the unresolved owner.
    worker = run / 'worker'
    require_lines(worker / 'native-close-refusal-exit.txt',
                  'original_join_returned=true', 'unknown=true', 'native_complete=false')
    for language in LANGUAGES:
        require_lines(worker / f'{language}-exit.txt', 'original_join_returned=true',
                      'result=Ok(())', 'unknown=false', 'owner_returned=true', 'native_complete=true',
                      'disconnect=Some(Ok(()))', 'maintenance=Some(Ok(()))')
        remaining = None
        for index in (1, 2):
            frame = worker / f'{language}-frame{index}.capnp'
            record = frame.with_suffix('.txt').read_text(encoding='utf-8')
            match = re.fullmatch(
                rf'sequence={index}\nexecution=Report \{{ outcome: Ok\(0\), host_calls: 2, '
                r'fuel_remaining: (\d+) \}\n?', record)
            if not match or (remaining is not None and int(match[1]) >= remaining):
                raise ValueError(f'Invalid delivery record: {frame.name}')
            remaining = int(match[1])
            if not frame.read_bytes():
                raise ValueError(f'Empty observation: {frame.name}')
    return {p.relative_to(run).as_posix(): sha(p.read_bytes())
            for role in ('worker', 'picker', 'native')
            for p in sorted((run / role).iterdir())}


def save(path: Path, value: dict) -> None:
    with path.open('x', encoding='utf-8') as stream:
        json.dump(value, stream, indent=2)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--watch-modules', type=Path, required=True,
                        help='Directory holding the pinned watch-{rust,c,cpp}.wasm files')
    args = parser.parse_args()
    if sys.platform != 'win32':
        parser.error('This suite requires Windows and D:\\build_cache.')
    try:
        modules = pinned_modules(args.watch_modules)
    except (ValueError, OSError, KeyError) as error:
        parser.error(str(error))
    commit, digest = revision(), source_digest()
    run, env = prepare(CACHE, modules)
    cmd = ['cargo', 'test', '--locked', '--offline', '--release',
           '--manifest-path', 'plugin_runtime/Cargo.toml', '--features', 'packages',
           '--no-fail-fast', '--', '--test-threads=1']
    report = dict(commit=commit, source_digest=digest, command=cmd, release_eligible=False,
                  modules={k: sha(v) for k, v in modules.items()}, status='INCOMPLETE')
    save(run / 'plan.json', report)
    log = run / 'cargo.log'
    try:
        if pinned_modules(run / 'wasm') != modules:
            raise ValueError('Staged watch modules differ from supplied modules')
        with log.open('xb') as stream:
            report['exit_code'] = subprocess.call(
                cmd, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT)
        report['log_sha256'] = sha(log.read_bytes())
        if report['exit_code']:
            raise ValueError(f'cargo test failed, see {log}')
        report['tests'] = check_log(log.read_text(encoding='utf-8', errors='replace'))
        report['evidence'] = check_evidence(run)
        if (pinned_modules(run / 'wasm') != modules or revision() != commit
                or source_digest() != digest):
            raise ValueError('Source or watch modules changed during verification')
        report['status'] = 'PASS'
    except (OSError, ValueError, KeyError) as error:
        report['status'] = 'FAIL'
        report['error'] = str(error)
        print(error, file=sys.stderr)
        return 1
    finally:
        save(run / 'result.json', report)
    print(f"Headless runtime checks passed: {report['tests']}")
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
