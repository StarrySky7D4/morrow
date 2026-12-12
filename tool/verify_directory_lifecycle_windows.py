"""Qualify real directory guests and protected-owner failure/close paths on Windows.

Only fresh synthetic libraries are created. No account, firewall, VM, picker,
historical owner, or system policy is touched. All output stays on D build cache.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
from typing import NamedTuple

from verify_editor_windows import ROOT, pin, source_snapshot
from verify_structural_repairs import source_digest


class Method(NamedTuple):
    name: str
    language: str
    scope: str
    case: str | None = None


# Preserve the original nine method ordinals. Selected paths are supplied by
# the native test itself, never by the system picker.
METHODS = [
    Method(language.lower() + '_directory_guest_preserves_protected_owner_through_reclaim_and_reopen',
           language, 'actual-language-guest')
    for language in ('RUST', 'C', 'CPP')
] + [
    Method(name, 'RUST', 'protected-lifecycle', label)
    for name, label in [
        ('missing_directory_refusal_reclaims_original_owner_and_reopens', 'missing-directory'),
        ('capture_limit_refusal_reclaims_original_owner_and_reopens', 'capture-limit'),
        ('foreign_cursor_refusal_preserves_original_selection_and_guest', 'foreign-cursor'),
        ('replayed_page_refusal_preserves_next_page_and_explicit_finish', 'page-replay-and-finish'),
        ('cancel_unread_capture_reclaims_original_native_handles_and_owner', 'cancel-unread-capture'),
        ('invalid_guest_deadline_refuses_before_admission_without_losing_selection', 'invalid-guest-deadline'),
    ]
] + [
    Method(language.lower() + '_selected_directory_guest_retains_volume_ancestors_and_original_owner',
           language, 'selected-language-guest')
    for language in ('RUST', 'C', 'CPP')
] + [
    Method(name, 'RUST', 'selected-lifecycle', label)
    for name, label in [
        ('selected_directory_stale_revision_and_repeated_submission_cannot_rebind', 'selected-revision-and-submission'),
        ('selected_directory_reparse_ancestor_is_refused_without_traversal', 'selected-reparse-refused'),
        ('selected_directory_full_ancestor_chain_cannot_exceed_original_resource_limit', 'selected-original-resource-limit'),
    ]
]


# These tests are compiled into the same executable by include! and an
# explicitly named Rust submodule. Preserve their distinct receipt formats.
METHODS += [
    Method(f'private_directory_{language.lower()}_guest_roundtrip',
           language, 'private-protocol', language)
    for language in ('RUST', 'C', 'CPP')
] + [
    Method('private_directory_lost_start_is_observed_and_consumed_capture_is_not_replayed',
           'RUST', 'private-protocol', 'lost-start-consumed-capture'),
    Method('private_directory_preserves_unpaired_utf16_selection_and_explicit_finish',
           'RUST', 'private-protocol', 'raw-utf16-explicit-finish'),
] + [
    Method('retained_owner::' + name, 'RUST',
           'retained-lifecycle' if label else 'retained-refusal', label)
    for name, label in [
        ('invalid_metadata_and_preparation_keep_original_native_selection', None),
        ('stale_revision_burns_submission_without_taking_original_selection', None),
        ('revoked_file_list_approval_keeps_original_selection', None),
        ('existing_task_cannot_take_another_original_selection', 'other-task-retained-original'),
        ('product_gate_refusal_after_worker_creation_keeps_original_selection', None),
        ('accepted_original_selection_transfers_once_and_runs_real_guest', 'original-file-transferred-once'),
    ]
]


def require(condition, message):
    # Qualification must fail closed even when Python is invoked with -O.
    if not condition:
        raise ValueError(message)


def check_listing(text: str) -> None:
    expected = {method.name + ': test' for method in METHODS}
    lines = [line for line in text.splitlines() if line]
    require(len(METHODS) == len(expected) == 26 and len(lines) == len(expected) + 1
            and set(lines[:-1]) == expected and lines[-1] == f'{len(expected)} tests, 0 benchmarks',
            'Expected the complete directory_protected_sdk method list exactly once')


def check_method(method: Method, stdout: str, stderr: str, guest: dict, temporary: Path) -> Path:
    # libtest writes its result on stdout. Verify each native case's own
    # stderr contract; rejection before dispatch has no reopen marker.
    lines = [line for line in stdout.splitlines() if line]
    summary = (r'test result: ok\. 1 passed; 0 failed; 0 ignored; 0 measured; '
               rf'{len(METHODS) - 1} filtered out;(?: finished in \d+(?:\.\d+)?s)?')
    require(len(lines) == 3 and lines[:2] == ['running 1 test', f'test {method.name} ... ok']
            and re.fullmatch(summary, lines[-1]) and not re.search(r'^(test |running \d+ test)', stderr, re.M),
            'Unexpected libtest execution for ' + method.name)
    markers = [line for line in stderr.splitlines() if '_DIRECTORY_' in line]
    prefix = 'PROTECTED_DIRECTORY_STORE path='
    stores = [line.removeprefix(prefix) for line in markers if line.startswith(prefix)]
    require(len(stores) == 1, 'Expected one original store for ' + method.name)
    store = Path(stores[0])
    require(store.is_absolute() and store.parent.resolve() == temporary.resolve()
            and store.is_dir() and not store.is_symlink() and not store.is_junction()
            and store.resolve().parent == temporary.resolve(),
            'Expected a retained synthetic store under this run for ' + method.name)
    language = method.language
    identity = (f'PROTECTED_DIRECTORY_GUEST language={language} bytes={guest["bytes"]} '
                f'sha256={guest["sha256"]}')
    if method.scope == 'private-protocol':
        expected = [prefix + stores[0], identity,
                    f'PRIVATE_DIRECTORY_PASS case={method.case} capnp=true '
                    'original_owner_reclaimed=true independent_reopen=true']
    elif method.scope == 'retained-refusal':
        # The refusal tests assert retention and explicit close in-process.
        # They have no lifecycle/reopen marker. Never infer a guest invocation.
        expected = [prefix + stores[0], identity]
    elif method.case:
        expected = [prefix + stores[0], identity,
                    f'PROTECTED_DIRECTORY_LIFECYCLE_PASS case={method.case} protected_session=true '
                    'original_owner_reclaimed=true original_handles_closed=true old_task_not_revived=true '
                    f'store={stores[0]}']
    else:
        expected = [identity, prefix + stores[0],
                    f'PROTECTED_DIRECTORY_PASS language={language} actual_guest=true protected_session=true '
                    'root_and_child_closed=true approval_reopen=true original_owner_reclaimed=true '
                    'cancelled_capture_closed=true picker_provenance=false']
        if method.scope == 'selected-language-guest':
            expected.append(f'SELECTED_DIRECTORY_PASS language={language} actual_volume_root=true '
                            'retained_ancestors=true original_limits=true picker_time_identity=false')
    require(markers == expected, 'Missing, mismatched or duplicate native markers for ' + method.name)
    return store


def check_build(cc: dict) -> None:
    require(cc['status'] == 'PASS_NEW_C_CPP_WASM_BUILD_STATIC_ABI_ONLY'
            and all(cc[key] is True for key in ('original_inputs_unchanged', 'tools_unchanged', 'sysroot_unchanged')),
            'C/C++ build or original input verification failed')


def check_artifacts(original: dict, guests: dict) -> None:
    require(pin(Path(original['path'])) == original, 'Native test executable changed')
    for language in ('RUST', 'C', 'CPP'):
        guest = guests[language]
        current = pin(Path(guest['path']))
        require(current['bytes'] == guest['bytes'] and current['sha256'] == guest['sha256'],
                'Compiled guest changed: ' + language)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--wasi-sysroot', required=True, type=Path)
    args = parser.parse_args()
    output = args.output.absolute()
    cache = Path('D:/build_cache').resolve()
    target = Path(os.environ.get('CARGO_TARGET_DIR', '')).absolute()
    if (os.name != 'nt' or 'MORROW_DISPOSABLE_WINDOWS_TEST' in os.environ
            or output.exists() or not output.resolve().is_relative_to(cache)
            or not target.resolve().is_relative_to(cache)
            or Path(os.environ.get('CARGO_HOME', '')).resolve() != cache/'cargo'):
        parser.error('Fresh D output, D Cargo target/home and normal Windows host required')
    if shutil.disk_usage(cache).free < 8 * 1024**3:
        parser.error('Retain at least 8 GiB free cache space')
    output.mkdir(parents=True)
    (output/'tmp').mkdir()

    def save(name, value):
        with (output/name).open('x', encoding='utf-8') as stream:
            json.dump(value, stream, indent=2)

    before = source_snapshot()
    source = source_digest()
    save('source-before.json', before)
    save('driver.json', pin(Path(__file__)))
    environment = dict(os.environ, RUSTUP_TOOLCHAIN='1.96.0', CARGO_NET_OFFLINE='true',
        CARGO_INCREMENTAL='0', CARGO_BUILD_JOBS='1', TEMP=str(output/'tmp'),
        TMP=str(output/'tmp'), TMPDIR=str(output/'tmp'),
        CAPNP=r'C:\Users\Administrator\capnp-bin\capnp.exe')
    save('environment.json', {key: environment[key] for key in
        ('CARGO_HOME', 'CARGO_TARGET_DIR', 'TEMP', 'TMP', 'RUSTUP_TOOLCHAIN', 'CAPNP')})
    processes, methods, guests = [], [], {}
    failure = None

    def run(label, command):
        command = list(map(str, command))
        save(label+'-invocation.json', dict(command=command, cwd=str(ROOT)))
        print(json.dumps(dict(state='STARTED', phase=label)), flush=True)
        start = time.monotonic()
        with (output/(label+'.stdout')).open('xb') as out, (output/(label+'.stderr')).open('xb') as err:
            result = subprocess.run(command, cwd=ROOT, env=environment, stdout=out, stderr=err)
        record = dict(phase=label, exit_code=result.returncode, seconds=round(time.monotonic()-start, 3),
            stdout=pin(output/(label+'.stdout')), stderr=pin(output/(label+'.stderr')))
        save(label+'-process.json', record)
        processes.append(record)
        if result.returncode:
            raise RuntimeError(label+' failed; original evidence retained, no automatic replay')
        return record

    try:
        toolchain = Path('C:/Users/Administrator/.rustup/toolchains/1.96.0-x86_64-pc-windows-msvc/bin')
        llvm = Path('C:/Program Files/LLVM/bin')
        run('build-c-cpp', [sys.executable, ROOT/'tool/build_directory_guest_samples.py',
            '--source-root', ROOT, '--output', output/'c-cpp-build',
            '--cargo-home', environment['CARGO_HOME'], '--sysroot', args.wasi_sysroot,
            '--cargo', toolchain/'cargo.exe', '--clang', llvm/'clang.exe',
            '--clangxx', llvm/'clang++.exe', '--wasm-ld', llvm/'wasm-ld.exe',
            '--capnp', environment['CAPNP']])
        cc = json.loads((output/'c-cpp-build/result.json').read_bytes())
        check_build(cc)
        run('build-rust', [toolchain/'cargo.exe', 'build', '--manifest-path',
            ROOT/'extensions/fs-directory-request-v1/Cargo.toml', '--package',
            'morrow-fs-directory-request-guest', '--target', 'wasm32-unknown-unknown',
            '--release', '--locked', '--offline', '--target-dir', output/'rust-target'])
        paths = {'RUST': output/'rust-target/wasm32-unknown-unknown/release/morrow_fs_directory_request_guest.wasm',
            'C': output/'c-cpp-build/directory-c.wasm', 'CPP': output/'c-cpp-build/directory-cpp.wasm'}
        spec = importlib.util.spec_from_file_location('directory_build', ROOT/'tool/build_directory_guest_samples.py')
        builder = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(builder)
        for language, path in paths.items():
            guests[language] = dict(pin(path), static_abi=builder.inspect_wasm(path))
            if language in ('C', 'CPP'):
                artifact = cc['artifacts'][language.lower()]
                require(all(artifact[key] == guests[language][key] for key in ('bytes', 'sha256')),
                        'Guest differs from original C/C++ build: ' + language)
            environment[f'MORROW_{language}_DIRECTORY_REQUEST_WASM'] = str(path)
            environment[f'MORROW_{language}_DIRECTORY_REQUEST_WASM_SHA256'] = guests[language]['sha256']
        save('compiled-guests.json', guests)
        run('build-host', ['cargo', 'test', '--manifest-path', ROOT/'workbench_host/Cargo.toml',
            '--locked', '--offline', '--release', '--test', 'directory_protected_sdk',
            '--no-run', '--message-format=json'])
        executables = []
        for line in (output/'build-host.stdout').read_text(encoding='utf-8').splitlines():
            row = json.loads(line)
            if (row.get('reason') == 'compiler-artifact' and row.get('executable')
                    and row['target']['name'] == 'directory_protected_sdk' and row['profile']['test']):
                executables.append(Path(row['executable']))
        require(len(executables) == 1 and executables[0].resolve().is_relative_to(target.resolve()),
                'Expected exactly one directory_protected_sdk test executable under the Cargo target')
        executable = executables[0]
        original = pin(executable)
        save('executable.json', original)
        run('list', [executable, '--list'])
        listing = (output/'list.stdout').read_bytes() + (output/'list.stderr').read_bytes()
        (output/'methods-list.txt').write_bytes(listing)
        check_listing(listing.decode('utf-8'))
        check_artifacts(original, guests)
        stores = set()
        for ordinal, method in enumerate(METHODS, 1):
            label = f'actual-{ordinal:02d}'
            record = run(label, [executable, '--exact', method.name, '--ignored', '--test-threads=1', '--nocapture'])
            store = check_method(method, (output/(label+'.stdout')).read_text(encoding='utf-8'),
                                 (output/(label+'.stderr')).read_text(encoding='utf-8'),
                                 guests[method.language], output/'tmp')
            require(store.resolve() not in stores, 'Synthetic store reused across tests')
            stores.add(store.resolve())
            check_artifacts(original, guests)
            accepted = dict(method=method.name, scope=method.scope, language=method.language,
                            evidence=('retention-and-close-assertions' if method.scope == 'retained-refusal'
                                      else 'private-protocol-reopen' if method.scope == 'private-protocol'
                                      else 'protected-lifecycle' if method.case else 'guest-and-reopen'),
                            original_store=str(store), process=record)
            methods.append(accepted)
            save(label+'-accepted.json', accepted)
            print(json.dumps(dict(state='ACTUAL_METHOD_PASSED', method=method.name)), flush=True)
    except Exception as error:
        failure = dict(kind=type(error).__name__, detail=str(error))
    after = source_snapshot()
    save('source-after.json', after)
    unchanged = before == after and source_digest() == source
    if not unchanged:
        failure = failure or dict(kind='SourceDrift', detail='Complete source inventory changed')
    result = dict(status='PASS_SCOPED_WINDOWS_PROTECTED_DIRECTORY_LIFECYCLE' if failure is None else 'FAILED_NOT_ACCEPTED',
        commit=before['head'], source_digest=source, source_unchanged=unchanged, actual_methods=len(methods), methods=methods,
        processes=processes, compiled_guests=guests, failure=failure,
        original_protected_owner=failure is None, original_worker_join_and_native_handle_closure=failure is None,
        new_synthetic_libraries_only=True, account_or_policy_changes=0, vm_actions=0,
        native_picker_accepted=False, full_G04_accepted=False, full_SDK26_accepted=False,
        source_accepted=False, release_eligible=False)
    save('result.json', result)
    print(json.dumps(dict(status=result['status'], actual_methods=len(methods), failure=failure)), flush=True)
    return 0 if failure is None else 1


if __name__ == '__main__':
    raise SystemExit(main())
