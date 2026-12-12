"""Measure owned Windows Release UI processes against isolated fixture copies."""
import argparse
from contextlib import closing
import ctypes
from ctypes import wintypes
import json
import math
from pathlib import Path
import shutil
import sqlite3
import stat
import subprocess
import time


LIMIT_SECONDS = 45
MILESTONES = ('binding', 'desktop', 'host', 'storage', 'runApp', 'first_frame',
              'workbench_build', 'workbench_frame', 'revealed_frame')


class ProcessMemoryCounters(ctypes.Structure):
    _fields_ = [('cb', wintypes.DWORD), ('PageFaultCount', wintypes.DWORD),
                ('PeakWorkingSetSize', ctypes.c_size_t), ('WorkingSetSize', ctypes.c_size_t),
                ('QuotaPeakPagedPoolUsage', ctypes.c_size_t), ('QuotaPagedPoolUsage', ctypes.c_size_t),
                ('QuotaPeakNonPagedPoolUsage', ctypes.c_size_t), ('QuotaNonPagedPoolUsage', ctypes.c_size_t),
                ('PagefileUsage', ctypes.c_size_t), ('PeakPagefileUsage', ctypes.c_size_t)]


class Windows:
    def __init__(self):
        self.user = ctypes.WinDLL('user32', use_last_error=True)
        self.callback = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
        self.user.IsWindowVisible.argtypes = [wintypes.HWND]
        self.user.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
        self.user.EnumWindows.argtypes = [self.callback, wintypes.LPARAM]
        self.memory = ctypes.WinDLL('psapi', use_last_error=True).GetProcessMemoryInfo
        self.memory.argtypes = [wintypes.HANDLE, ctypes.POINTER(ProcessMemoryCounters), wintypes.DWORD]
        self.memory.restype = wintypes.BOOL

    def visible(self, pid):
        found = []

        @self.callback
        def visit(hwnd, _):
            owner = wintypes.DWORD()
            self.user.GetWindowThreadProcessId(hwnd, ctypes.byref(owner))
            if owner.value == pid and self.user.IsWindowVisible(hwnd):
                found.append(hwnd)
            return True

        if not self.user.EnumWindows(visit, 0):
            raise ctypes.WinError(ctypes.get_last_error())
        return bool(found)

    def ui_peak(self, proc):
        # Popen retains the original Windows process handle. Never reopen a PID.
        counters = ProcessMemoryCounters()
        counters.cb = ctypes.sizeof(counters)
        if not self.memory(int(proc._handle), ctypes.byref(counters), counters.cb):
            raise ctypes.WinError(ctypes.get_last_error())
        return counters.PeakWorkingSetSize


def validate_timings(data):
    """Validate the Dart probe's clock independently of the external process clock."""
    def duration(record, name):
        value = record.get(name)
        if type(value) not in (int, float) or not math.isfinite(value) or value < 0:
            raise ValueError(f'Missing or invalid startup timing: {name}')

    if not isinstance(data, dict):
        raise ValueError('Expected a startup timing object')
    if 'error' in data:
        raise ValueError(f"Startup probe error: {data['error']}")
    for stage in MILESTONES:
        duration(data, stage)
    # Desktop and host start concurrently. workbench_build is a post-frame
    # callback and can be delivered after its corresponding raster timestamp.
    if not (data['binding'] <= min(data['desktop'], data['host'])
            and max(data['desktop'], data['host']) <= data['storage'] <= data['runApp']
            and data['runApp'] <= data['workbench_build'] <= data['revealed_frame']
            and data['runApp'] <= data['workbench_frame'] <= data['revealed_frame']
            and data['binding'] <= data['first_frame'] <= data['workbench_frame']):
        raise ValueError('Inconsistent startup timing order')
    frames = data.get('transition_frames')
    if not isinstance(frames, list):
        raise ValueError('Missing or invalid transition_frames')
    for frame in frames:
        if not isinstance(frame, dict):
            raise ValueError('Invalid transition frame')
        duration(frame, 'build_ms')
        duration(frame, 'raster_ms')


def closed_snapshot(fixture):
    # Offline ownership is an explicit caller assertion. These checks catch
    # unsafe journals and changes during copy, not the absence of every writer.
    if fixture.absolute() != fixture.resolve(strict=True):
        raise ValueError('Closed fixture must be an ordinary directory without redirects')
    snapshot = {}
    for suffix in ('', '-wal', '-journal', '-shm'):
        path = fixture / ('workbench.db' + suffix)
        try:
            info = path.lstat()
        except FileNotFoundError:
            if not suffix:
                raise
            continue
        if (not stat.S_ISREG(info.st_mode) or
                getattr(info, 'st_file_attributes', 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT):
            raise ValueError(f'Closed fixture requires an ordinary file: {path.name}')
        if suffix in ('-wal', '-journal') and info.st_size:
            raise ValueError(f'Closed fixture has nonempty journal: {path.name}')
        if not suffix and not info.st_size:
            raise ValueError('Empty closed fixture database')
        snapshot[suffix] = (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns)
    return snapshot


def copy_fixture(fixture, target, *, closed_fixture=False):
    before = closed_snapshot(fixture) if closed_fixture else None
    uri = (fixture.resolve() / 'workbench.db').as_uri() + '?mode=ro'
    if closed_fixture:
        uri += '&immutable=1'
    with closing(sqlite3.connect(uri, uri=True)) as source:
        with closing(sqlite3.connect(target / 'workbench.db')) as destination:
            source.backup(destination)
    shutil.copy2(fixture / 'workbench.db.audit-key', target / 'workbench.db.audit-key')
    shutil.copytree(fixture / 'plugin-manager', target / 'plugin-manager')
    if closed_fixture and closed_snapshot(fixture) != before:
        raise ValueError('Closed fixture changed during copy')


def elapsed_ms(start):
    return (time.perf_counter() - start) * 1000


def sample_peak(win, proc, row, *, exited=False):
    # Some Windows versions stop serving counters after exit. Keep the latest
    # live high-water mark and distinguish it from a successful final sample.
    try:
        peak = win.ui_peak(proc)
    except OSError as error:
        row['ui_peak_last_error'] = str(error)
        return
    if peak > 0:
        row['ui_peak_working_set_bytes'] = max(row['ui_peak_working_set_bytes'] or 0, peak)
        row['ui_peak_samples'] += 1
        row['ui_peak_sampled_after_exit'] = exited


def process(command, log_path, row, seconds, win=None):
    """Observe only our Popen child. Record cleanup separately from its original failure."""
    row.update(pid=None, exit_code=None, process_total_ms=None, termination_requested=False,
               observation_timed_out=False)
    with log_path.open('xb') as log:
        started = time.perf_counter()
        proc = subprocess.Popen(command, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
                                stdout=log, stderr=log)
        row['pid'] = proc.pid
        try:
            if win is None:
                proc.wait(timeout=seconds)
            else:
                deadline = started + seconds
                while proc.poll() is None:
                    if time.perf_counter() >= deadline:
                        raise subprocess.TimeoutExpired(command, seconds)
                    sample_peak(win, proc, row)
                    if row['first_visible_ms'] is None and win.visible(proc.pid):
                        row['first_visible_ms'] = elapsed_ms(started)
                    time.sleep(min(.01, max(0, deadline - time.perf_counter())))
        except subprocess.TimeoutExpired:
            row['observation_timed_out'] = True
            raise
        finally:
            if proc.poll() is None:
                row['termination_requested'] = True
                try:
                    proc.kill()  # The original Popen handle only, never descendants.
                    proc.wait(timeout=30)
                except OSError as error:
                    row['cleanup_error'] = str(error)
                except subprocess.TimeoutExpired:
                    row['cleanup_error'] = 'Owned child exit unconfirmed after termination request'
            row['exit_code'] = proc.poll()
            row['process_total_ms'] = elapsed_ms(started)
            if win is not None and row['exit_code'] is not None:
                sample_peak(win, proc, row, exited=True)
    if row['exit_code'] != 0:
        raise RuntimeError(f"Process exited with code {row['exit_code']}")


def measure(args, target, win):
    row = dict(managed=args.managed, closed_fixture=args.closed_fixture,
               observe_seconds=args.observe_seconds,
               startup_limit_seconds=LIMIT_SECONDS, first_visible_ms=None,
               ui_peak_working_set_bytes=None, ui_peak_samples=0,
               ui_peak_sampled_after_exit=False, pid=None, exit_code=None,
               process_total_ms=None, termination_requested=False, observation_timed_out=False)
    start = time.perf_counter()
    stage = 'copy'
    report = target / 'timings.json'
    failures = []
    try:
        try:
            copy_fixture(args.fixture, target, closed_fixture=args.closed_fixture)
        finally:
            row['fixture_copy_ms'] = elapsed_ms(start)
        exe = args.exe.resolve()
        if args.managed:
            # Preserve the canonical registry route, never the fixture's active selection.
            stage = 'register'
            row['registration'] = {}
            process([str(exe.parent / 'morrow-workbench-host.exe'),
                     '--activate-library', str(target), str(target)],
                    target / 'register.log', row['registration'], 60)
        stage = 'ui'
        process([str(exe), f'--data-directory={target}', f'--startup-check={report}',
                 *(['--managed-library'] if args.managed else [])],
                target / 'process.log', row, args.observe_seconds, win)
    except (Exception, KeyboardInterrupt) as error:
        failures.append(f'{stage}: {type(error).__name__}: {error}')

    if row['pid'] is not None:
        try:
            data = json.loads(report.read_text(encoding='utf-8'))
            # Preserve partial timings on Dart failure. An inner report must
            # never override the process identity or external measurements.
            if isinstance(data, dict):
                for name in (*MILESTONES, 'transition_frames', 'error'):
                    if name in data:
                        json.dumps(data[name], allow_nan=False)
                        row[name] = data[name]
            validate_timings(data)
            if row['process_total_ms'] is None or data['revealed_frame'] > row['process_total_ms']:
                raise ValueError('Dart reveal exceeds observed process lifetime')
        except (OSError, ValueError, OverflowError, RecursionError) as error:
            failures.append(f'timings: {error}')
        if row['first_visible_ms'] is None:
            failures.append('No visible window observed for the owned UI')
        if row['ui_peak_working_set_bytes'] is None:
            failures.append('No UI peak working set observation')
    row['startup_limit_exceeded'] = (
        row['observation_timed_out'] or
        (row['process_total_ms'] is not None and row['process_total_ms'] > LIMIT_SECONDS * 1000)
    )
    if row['startup_limit_exceeded']:
        failures.append(f'UI process exceeded the {LIMIT_SECONDS}s startup limit')
    row['run_total_ms'] = elapsed_ms(start)
    row['abort_reason'] = '; '.join(failures) or None
    row['passed'] = not failures
    return row


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--exe', type=Path, required=True)
    parser.add_argument('--fixture', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--runs', type=int, default=3)
    parser.add_argument('--managed', action='store_true',
                        help='Register each isolated copy and measure the normal active-library route')
    parser.add_argument('--closed-fixture', action='store_true',
                        help='Confirm the fixture will remain offline. Use immutable SQLite reads '
                             'and reject a nonempty WAL or rollback journal. Default reads include WAL.')
    parser.add_argument('--observe-seconds', type=int, default=LIMIT_SECONDS,
                        help='Diagnostic observation window, 45..900 s. The startup limit remains 45 s.')
    args = parser.parse_args(argv)
    if args.runs < 1:
        parser.error('--runs must be positive')
    if not LIMIT_SECONDS <= args.observe_seconds <= 900:
        parser.error('--observe-seconds must be between 45 and 900')
    win = Windows()
    output = args.output.resolve()
    if output.is_relative_to((args.fixture / 'plugin-manager').resolve()):
        parser.error('Output must not be inside the copied plugin manager')
    if args.closed_fixture and output.is_relative_to(args.fixture.resolve()):
        parser.error('Output must be outside the closed fixture')
    output.mkdir(parents=True, exist_ok=False)
    results = []
    for index in range(args.runs):
        target = output / str(index)
        target.mkdir()
        row = measure(args, target, win)
        results.append(row)
        (target / 'result.json').write_text(json.dumps(row, indent=2, allow_nan=False), encoding='utf-8')
        (output / 'summary.json').write_text(json.dumps(results, indent=2, allow_nan=False), encoding='utf-8')
        print(json.dumps(row, allow_nan=False), flush=True)
        if not row['passed']:
            return 1
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
