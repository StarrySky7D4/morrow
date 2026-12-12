"""Verify autosave or a lost V2 editor reply after a Windows UI interruption.

Only the seed UI, identified by a live Flutter launcher, exact image, nonce,
parent chain and the verified supervised session, may be terminated. The host
and supervisor must exit by themselves. No fallback cleanup or repeat write.
"""
from __future__ import annotations

import argparse
import contextlib
import ctypes as c
from ctypes import wintypes as w
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import time

from verify_editor_windows import ROOT, check_windows_build_cache, pin, source_snapshot

TEST = 'integration_test/editor_draft_crash_windows_test.dart'
BIN = ROOT / 'build/windows/x64/runner/Debug'
UI = BIN / 'morrow_studio.exe'
SUPERVISOR = BIN / 'morrow-workbench-supervisor.exe'
HOST = BIN / 'morrow-workbench-host.exe'
ABRUPT = 0xC3000001


def require(condition, message):
    if not condition:
        raise ValueError(message)


class Entry(c.Structure):
    _fields_ = [('size', w.DWORD), ('usage', w.DWORD), ('pid', w.DWORD),
                ('heap', c.c_size_t), ('module', w.DWORD), ('threads', w.DWORD),
                ('parent', w.DWORD), ('priority', w.LONG), ('flags', w.DWORD),
                ('exe', w.WCHAR * 260)]


class Windows:
    """Keep handles open from identity verification through observed exit."""

    def __init__(self):
        k = c.WinDLL('kernel32', use_last_error=True)
        self.k = k
        timeptr = c.POINTER(c.c_uint64)
        for name, ret, args in (
            ('CreateToolhelp32Snapshot', w.HANDLE, (w.DWORD, w.DWORD)),
            ('Process32FirstW', w.BOOL, (w.HANDLE, c.POINTER(Entry))),
            ('Process32NextW', w.BOOL, (w.HANDLE, c.POINTER(Entry))),
            ('OpenProcess', w.HANDLE, (w.DWORD, w.BOOL, w.DWORD)),
            ('GetProcessTimes', w.BOOL, (w.HANDLE,) + (timeptr,) * 4),
            ('QueryFullProcessImageNameW', w.BOOL, (w.HANDLE, w.DWORD, w.LPWSTR, w.LPDWORD)),
            ('GetExitCodeProcess', w.BOOL, (w.HANDLE, w.LPDWORD)),
            ('WaitForSingleObject', w.DWORD, (w.HANDLE, w.DWORD)),
            ('TerminateProcess', w.BOOL, (w.HANDLE, w.UINT)),
            ('CloseHandle', w.BOOL, (w.HANDLE,)),
        ):
            fn = getattr(k, name)
            fn.argtypes = args
            fn.restype = ret

    def parents(self):
        snap = self.k.CreateToolhelp32Snapshot(2, 0)
        if snap in (None, c.c_void_p(-1).value):
            raise c.WinError(c.get_last_error())
        try:
            entry = Entry()
            entry.size = c.sizeof(entry)
            more = self.k.Process32FirstW(snap, c.byref(entry))
            table = {}
            while more:
                table[entry.pid] = entry.parent
                more = self.k.Process32NextW(snap, c.byref(entry))
            if c.get_last_error() != 18:  # ERROR_NO_MORE_FILES
                raise c.WinError(c.get_last_error())
            return table
        finally:
            self.k.CloseHandle(snap)

    def open(self, stack, pid, expected=None):
        require(type(pid) is int and 0 < pid < 2**32, 'invalid process identifier')
        # SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, plus terminate for UI only.
        handle = self.k.OpenProcess(0x101000 | int(expected == UI), False, pid)
        if not handle:
            raise c.WinError(c.get_last_error())
        stack.callback(self.k.CloseHandle, handle)
        size = w.DWORD(32768)
        image = c.create_unicode_buffer(size.value)
        times = [c.c_uint64() for _ in range(4)]
        if not self.k.QueryFullProcessImageNameW(handle, 0, image, c.byref(size)):
            raise c.WinError(c.get_last_error())
        if not self.k.GetProcessTimes(handle, *(c.byref(x) for x in times)):
            raise c.WinError(c.get_last_error())
        if expected is not None:
            require(Path(image.value) == expected and expected.resolve() == expected,
                    'unexpected process image')
        require(self.k.WaitForSingleObject(handle, 0) == 258, 'process not running')
        return handle, times[0].value

    def wait(self, handle, deadline):
        ms = int(max(0, deadline - time.monotonic()) * 1000)
        require(self.k.WaitForSingleObject(handle, ms) == 0, 'process has not exited')
        status = w.DWORD()
        if not self.k.GetExitCodeProcess(handle, c.byref(status)):
            raise c.WinError(c.get_last_error())
        return status.value


def lineage(parents, launcher, ui, supervisor, host):
    require(len({launcher, ui, supervisor, host}) == 4, 'non-unique process IDs')
    require(parents.get(supervisor) == ui and parents.get(host) == supervisor,
            'unexpected supervision tree')
    chain = [ui]
    while chain[-1] != launcher:
        parent = parents.get(chain[-1])
        require(parent and parent not in chain and len(chain) < 32,
                'UI is not a descendant of this Flutter launcher')
        chain.append(parent)
    return chain


IDENTITY = {
    'autosave': ('card_id', 'body_sha256', 'draft_id', 'generation', 'save_operation',
                 'request_sha256'),
    'committed': ('card_id', 'body_sha256', 'operation', 'digest_sha256',
                  'source_revision', 'committed_revision', 'task_id', 'draft_id',
                  'draft_generation', 'draft_operation'),
}


def validate(proof, phase, nonce, scenario='autosave'):
    require(scenario in IDENTITY and proof['scenario'] == scenario and
            phase in ('seed', 'recover') and proof['phase'] == phase and proof['nonce'] == nonce and
            proof['visible'] is True and proof['verified'] is True and
            Path(proof['executable']) == UI, 'wrong UI receipt')
    body = (f'C3 V2 😀  \nWindows  {nonce}\n最后一行' if scenario == 'committed'
            else f'  C3 草稿 😀\nWindows autosave {nonce}\n最后一行  ')
    require(proof['body_sha256'] == hashlib.sha256(body.encode()).hexdigest(),
            'editor content mismatch')
    for key in IDENTITY[scenario]:
        require(isinstance(proof.get(key), str) and proof[key], 'missing ' + key)
    if scenario == 'committed':
        require(proof['card_id'] == f'c3-editor-{nonce}' and
                re.fullmatch('[0-9a-f]{64}', proof['digest_sha256']) and
                all(re.fullmatch('[1-9][0-9]{0,19}', proof[k])
                    for k in ('source_revision', 'committed_revision', 'draft_generation')) and
                int(proof['committed_revision']) == int(proof['source_revision']) + 1,
                'missing original operation digest or unexpected revision')
        if phase == 'seed':
            require(type(proof['business_submissions']) is int and
                    proof['business_submissions'] == 1 and proof['reply_withheld'] is True and
                    proof['save_error_visible'] is True, 'missing lost-reply observation')
        else:
            require(proof['acknowledged'] is True and
                    proof['committed_draft_read_only'] is True and
                    proof['resume_rejected'] is True and
                    type(proof['remaining_recoveries']) is int and proof['remaining_recoveries'] == 0,
                    'original recovery was not acknowledged')
        return
    require(re.fullmatch('[1-9][0-9]*', proof['generation']) and
            re.fullmatch('[0-9a-f]{64}', proof['request_sha256']), 'invalid autosave proof')


def crash_seed(win, launcher, proof, save):
    with contextlib.ExitStack() as stack:
        ui, born = win.open(stack, proof['pid'], UI)
        sup, sborn = win.open(stack, proof['supervisor_pid'], SUPERVISOR)
        host, hborn = win.open(stack, proof['host_pid'], HOST)
        require(born <= sborn <= hborn and sborn == proof['supervisor_creation_filetime']
                and hborn == proof['host_creation_filetime'], 'supervised session mismatch')
        chain = lineage(win.parents(), launcher.pid, proof['pid'],
                        proof['supervisor_pid'], proof['host_pid'])
        child_time = born
        for ancestor in chain[1:]:
            _, created = win.open(stack, ancestor)
            require(created <= child_time, 'launcher ancestry has changed')
            child_time = created
        save('supervision.json', dict(ui_to_launcher=chain, ui_created=born,
                                     supervisor_created=sborn, host_created=hborn))
        require(launcher.poll() is None and
                all(win.k.WaitForSingleObject(h, 0) == 258 for h in (ui, sup, host)),
                'session exited before interruption')
        if not win.k.TerminateProcess(ui, ABRUPT):
            raise c.WinError(c.get_last_error())
        deadline = time.monotonic() + 90
        exits = dict(ui=win.wait(ui, deadline), supervisor=win.wait(sup, deadline),
                     host=win.wait(host, deadline))
        save('observed-exits.json', exits)
        require(exits['ui'] == ABRUPT, 'UI did not exit from the recorded interruption')


def pins():
    assets = BIN / 'data/flutter_assets'
    assembled = ROOT / 'build/flutter_assets/kernel_blob.bin'
    require(assets.resolve() == assets and
            pin(assets / 'kernel_blob.bin')['sha256'] == pin(assembled)['sha256'],
            'installed Windows kernel differs from Flutter assembly')
    files = [UI, SUPERVISOR, HOST, BIN / 'flutter_windows.dll',
             BIN / 'data/flutter_assets/kernel_blob.bin', BIN / 'plugins/workbench.morrowplugin']
    return [pin(path) for path in files]


def run(output, flutter, scenario):
    win = Windows()
    nonce = secrets.token_hex(16)
    env = os.environ.copy()
    for key in list(env):
        if key.startswith('MORROW_'):
            env.pop(key)
    env.update(RUSTUP_TOOLCHAIN='1.96.0', CARGO_NET_OFFLINE='true', CARGO_INCREMENTAL='0',
               CARGO_BUILD_JOBS='1', CMAKE_BUILD_PARALLEL_LEVEL='2',
               DART_DATA_HOME=str(output / 'dart-data'), MORROW_CRASH_ROOT=str(output),
               MORROW_CRASH_NONCE=nonce, MORROW_CRASH_CASE=scenario)
    command = [flutter, 'test', TEST, '-d', 'windows', '--no-pub', '--reporter', 'expanded']

    def save(name, data):
        with (output / name).open('x', encoding='utf8') as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
            f.write('\n')

    def phase(name):
        env['MORROW_CRASH_PHASE'] = name
        log = output / f'{name}.log'
        receipt = output / f'{name}.json'
        require(not receipt.exists(), 'stale phase proof')
        print('launch', name, flush=True)
        with log.open('xb') as stream:
            proc = subprocess.Popen(command, cwd=ROOT, stdout=stream,
                                    stderr=subprocess.STDOUT, env=env)
            save(f'{name}-launcher.json', dict(phase=name, pid=proc.pid, command=command))
            deadline = time.monotonic() + 600
            while not receipt.exists():
                require(proc.poll() is None or receipt.exists(), f'{name} exited early, inspect {log.name}')
                require(time.monotonic() < deadline, f'{name} did not become ready')
                time.sleep(0.2)
            proof = json.loads(receipt.read_bytes())
            validate(proof, name, nonce, scenario)
            require(Path(proof['library']) == output / 'library', 'library identity mismatch')
            artifacts = pins()
            save(f'{name}-artifacts.json', artifacts)
            if name == 'seed':
                require((output / 'library/workbench.db').is_file(), 'unexpected library')
                crash_seed(win, proc, proof, save)
            code = proc.wait(timeout=120)
            save(f'{name}-runner.json', dict(exit_code=code, intentional_ui_exit=name == 'seed'))
        if name == 'recover':
            require(proof['normal_shutdown'] is True and
                    proof['resource_recovery_confirmed'] is True and
                    proof['original_business_outcome'] == 'Unknown',
                    'missing explicit recovery, original outcome or normal shutdown')
            require(code == 0 and 'All tests passed!' in log.read_text(encoding='utf8', errors='replace'),
                    'recovery harness did not finish normally')
        return proof, artifacts

    status = dict(status='INCOMPLETE', scenario=scenario,
                  release_eligible=False, physical_input_accepted=False,
                  full_P3_accepted=False, managed_library=True, input='framework_injection')
    before = source_snapshot()
    save('source-before.json', before)
    try:
        require(not (output / 'library').exists(), 'fresh managed library required')
        first, originals = phase('seed')
        print('verified intentional UI exit and observed both child exits', flush=True)
        recovered, reopened = phase('recover')
        require(first['pid'] != recovered['pid'], 'expected two independent clients')
        require(originals == reopened, 'artifacts differ across launches')
        for key in IDENTITY[scenario]:
            require(first[key] == recovered[key], f'recovered {key} differs')
        status['status'] = ('WINDOWS_MANAGED_V2_LOST_REPLY_RESTART_SCOPED_PASS'
                            if scenario == 'committed'
                            else 'WINDOWS_MANAGED_AUTOSAVE_UI_INTERRUPTION_SCOPED_PASS')
    except Exception as error:
        status['failure'] = str(error)
    finally:
        after = source_snapshot()
        save('source-after.json', after)
        status['source_unchanged'] = before == after
        if before != after:
            status['status'] = 'INCOMPLETE'
        save('result.json', status)
        print(json.dumps(status), flush=True)
    return int(status['status'] == 'INCOMPLETE')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=Path, help='Fresh evidence directory')
    parser.add_argument('--scenario', choices=tuple(IDENTITY), default='autosave')
    args = parser.parse_args()
    flutter = shutil.which('flutter.bat')
    if os.name != 'nt' or not flutter:
        parser.error('Requires Windows and flutter.bat')
    output = args.output.absolute()
    if output.exists() or output.resolve() != output or output.is_relative_to(ROOT):
        parser.error('Choose a new directory outside the checkout with no redirected parents')
    check_windows_build_cache()
    output.mkdir(parents=True)
    return run(output, flutter, args.scenario)


if __name__ == '__main__':
    raise SystemExit(main())
