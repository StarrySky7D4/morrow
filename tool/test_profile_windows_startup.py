"""Windows startup controller tests with fake processes, clocks and Win32 calls."""
from contextlib import closing, redirect_stderr, redirect_stdout
import ctypes
import io
import json
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

if __package__:
    from . import profile_windows_startup as probe
else:
    import profile_windows_startup as probe


def timings():
    return dict(binding=1, desktop=20, host=10, storage=30, runApp=31, first_frame=7,
                workbench_build=41, workbench_frame=40, revealed_frame=50,
                transition_frames=[dict(build_ms=1.5, raster_ms=0.5)])


class TimingTests(unittest.TestCase):
    def test_parallel_branches_and_post_frame_callback(self):
        probe.validate_timings(timings())
        probe.validate_timings({**timings(), 'desktop': 10, 'host': 20, 'first_frame': 38})

    def test_missing_stages_malformed_durations_and_probe_errors_are_not_success(self):
        for key in timings():
            with self.subTest(key=key), self.assertRaises(ValueError):
                probe.validate_timings({k: v for k, v in timings().items() if k != key})
        for value in (True, '10', None, -1, float('nan'), float('inf')):
            with self.subTest(value=value), self.assertRaises(ValueError):
                probe.validate_timings({**timings(), 'host': value})
        for changed in [dict(error='failed'), dict(storage=5), dict(workbench_frame=29),
                        dict(first_frame=51), dict(transition_frames=[{}]),
                        dict(transition_frames=[dict(build_ms=-1, raster_ms=0)])]:
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                probe.validate_timings({**timings(), **changed})

    def test_uses_original_pointer_width_handle_and_peak_counter(self):
        proc = Mock(pid=72, _handle=0x123456789)
        win = object.__new__(probe.Windows)

        def memory(handle, destination, size):
            self.assertEqual(handle, proc._handle)
            self.assertEqual(size, ctypes.sizeof(probe.ProcessMemoryCounters))
            counters = ctypes.cast(destination, ctypes.POINTER(probe.ProcessMemoryCounters)).contents
            self.assertEqual(counters.cb, size)
            counters.WorkingSetSize = 123
            counters.PeakWorkingSetSize = 456
            return True

        win.memory = memory
        self.assertEqual(win.ui_peak(proc), 456)


class FixtureTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name).resolve()
        self.fixture = root / 'fixture'
        self.target = root / 'copy'
        self.fixture.mkdir()
        self.target.mkdir()
        self.db = self.fixture / 'workbench.db'
        (self.fixture / 'workbench.db.audit-key').write_bytes(b'fake')
        (self.fixture / 'plugin-manager').mkdir()
        with closing(sqlite3.connect(self.db)) as db:
            self.assertEqual(db.execute('PRAGMA journal_mode=WAL').fetchone()[0], 'wal')
            db.execute('CREATE TABLE sample(n INTEGER)')
            db.execute('INSERT INTO sample VALUES (1)')
            db.commit()

    def copied_values(self):
        with closing(sqlite3.connect(self.target / 'workbench.db')) as db:
            return db.execute('SELECT n FROM sample ORDER BY n').fetchall()

    def test_closed_wal_mode_copy_never_creates_sidecars(self):
        before = probe.closed_snapshot(self.fixture)
        self.assertEqual(set(before), {''})
        probe.copy_fixture(self.fixture, self.target, closed_fixture=True)
        self.assertEqual(self.copied_values(), [(1,)])
        self.assertEqual(probe.closed_snapshot(self.fixture), before)

    def test_immutable_requires_empty_wal_and_rollback_journal_before_open(self):
        for suffix in ('-wal', '-journal'):
            with self.subTest(suffix=suffix):
                sidecar = self.fixture / ('workbench.db' + suffix)
                sidecar.write_bytes(b'pending')
                with patch.object(probe.sqlite3, 'connect') as connect:
                    with self.assertRaisesRegex(ValueError, 'nonempty journal'):
                        probe.copy_fixture(self.fixture, self.target, closed_fixture=True)
                    connect.assert_not_called()
                self.assertEqual(sidecar.read_bytes(), b'pending')
                sidecar.unlink()

    def test_closed_copy_accepts_empty_sidecars_without_mutation(self):
        for suffix in ('-wal', '-journal'):
            (self.fixture / ('workbench.db' + suffix)).touch()
        before = probe.closed_snapshot(self.fixture)
        probe.copy_fixture(self.fixture, self.target, closed_fixture=True)
        self.assertEqual(probe.closed_snapshot(self.fixture), before)
        self.assertEqual(self.copied_values(), [(1,)])

    def test_unexpected_sidecar_type_refused(self):
        (self.fixture / 'workbench.db-wal').mkdir()
        with self.assertRaisesRegex(ValueError, 'ordinary file'):
            probe.copy_fixture(self.fixture, self.target, closed_fixture=True)

    def test_identity_change_during_immutable_copy_is_rejected(self):
        with patch.object(probe, 'closed_snapshot', side_effect=[{'': (1,)}, {'': (2,)}]):
            with self.assertRaisesRegex(ValueError, 'changed during copy'):
                probe.copy_fixture(self.fixture, self.target, closed_fixture=True)

    def test_default_reads_committed_wal_while_writer_is_open(self):
        with closing(sqlite3.connect(self.db)) as writer:
            writer.execute('PRAGMA wal_autocheckpoint=0')
            writer.execute('INSERT INTO sample VALUES (2)')
            writer.commit()
            self.assertGreater((self.fixture / 'workbench.db-wal').stat().st_size, 0)
            probe.copy_fixture(self.fixture, self.target)
        self.assertEqual(self.copied_values(), [(1,), (2,)])


class StartupControllerTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        self.output = self.root / 'results'
        self.args = ['--exe', str(self.root / 'app.exe'), '--fixture', str(self.root / 'fixture'),
                     '--output', str(self.output), '--runs', '1']
        self.now = 0
        self.duration = 1
        self.exit_code = 0
        self.report = timings()
        self.win = Mock()
        self.win.visible.return_value = True
        self.win.ui_peak.return_value = 8192
        self.register = Mock(pid=33)
        self.register.poll.return_value = 0
        self.ui = Mock(pid=44)
        self.ui.poll.side_effect = lambda: self.exit_code if self.now >= self.duration else None
        self.ui.kill.side_effect = self.terminate
        self.copy = Mock()
        self.launch = Mock(side_effect=self.spawn)

    def spawn(self, command, **kwargs):
        if '--activate-library' in command:
            return self.register
        if self.report is not None:
            path = Path(command[2].split('=', 1)[1])
            path.write_text(json.dumps(self.report), encoding='utf-8')
        return self.ui

    def terminate(self):
        self.ui.poll.side_effect = None
        self.ui.poll.return_value = 1

    def advance(self, _):
        self.now += 1

    def execute(self, *args):
        with (patch.object(probe, 'Windows', return_value=self.win),
              patch.object(probe, 'copy_fixture', self.copy),
              patch.object(probe.subprocess, 'Popen', self.launch),
              patch.object(probe.time, 'perf_counter', side_effect=lambda: self.now),
              patch.object(probe.time, 'sleep', side_effect=self.advance),
              redirect_stdout(io.StringIO())):
            code = probe.main([*self.args, *args])
        summary = json.loads((self.output / 'summary.json').read_text(encoding='utf-8'))
        for index, row in enumerate(summary):
            result = json.loads((self.output / str(index) / 'result.json').read_text(encoding='utf-8'))
            self.assertEqual(row, result)
        self.assertEqual(all(row['passed'] for row in summary), code == 0)
        return code, summary[-1]

    def test_complete_at_45_seconds_is_within_original_budget(self):
        self.duration = 45
        code, row = self.execute('--observe-seconds', '45')
        self.assertEqual(code, 0)
        self.assertEqual(row['process_total_ms'], 45000)
        self.assertFalse(row['startup_limit_exceeded'])
        self.ui.kill.assert_not_called()

    def test_second_launch_failure_keeps_both_results_and_stops(self):
        def spawn(command, **kwargs):
            if self.launch.call_count == 2:
                raise OSError('launch blocked')
            return self.spawn(command, **kwargs)

        self.launch.side_effect = spawn
        code, row = self.execute('--runs', '3')
        self.assertEqual(code, 1)
        self.assertEqual(self.launch.call_count, 2)
        self.assertIn('launch blocked', row['abort_reason'])
        self.assertIsNone(row['pid'])
        self.assertIsNone(row['exit_code'])
        first = json.loads((self.output / '0/result.json').read_text(encoding='utf-8'))
        self.assertTrue(first['passed'])
        self.assertFalse((self.output / '2').exists())

    def test_managed_route_and_ui_evidence_are_separate(self):
        self.report.update(exit_code=9, pid=77, passed=False, ui_peak_working_set_bytes=1)
        self.win.ui_peak.side_effect = [8192, 12288]
        code, row = self.execute('--managed', '--closed-fixture')
        self.assertEqual(code, 0)
        self.assertEqual(row['observe_seconds'], 45)
        self.assertEqual(row['startup_limit_seconds'], 45)
        self.assertTrue(row['closed_fixture'])
        self.assertEqual(self.copy.call_args.kwargs, {'closed_fixture': True})
        self.assertEqual(row['registration']['exit_code'], 0)
        self.assertEqual(row['registration']['pid'], 33)
        self.assertEqual(row['pid'], 44)
        self.assertEqual(row['exit_code'], 0)
        self.assertEqual(row['ui_peak_working_set_bytes'], 12288)
        self.assertTrue(row['ui_peak_sampled_after_exit'])
        self.assertEqual(row['first_visible_ms'], 0)
        self.assertIsNone(row['abort_reason'])
        target = str(self.output / '0')
        register, ui = [call.args[0] for call in self.launch.call_args_list]
        self.assertEqual(register[1:], ['--activate-library', target, target])
        self.assertEqual(ui[1], f'--data-directory={target}')
        self.assertEqual(ui[-1], '--managed-library')
        self.win.visible.assert_called_once_with(self.ui.pid)
        self.ui.kill.assert_not_called()
        self.register.kill.assert_not_called()

    def test_diagnostic_extension_collects_real_exit_without_waiving_limit(self):
        self.duration = 50
        self.win.ui_peak.side_effect = lambda proc: 4096 if self.now < 50 else 0
        code, row = self.execute('--observe-seconds', '900')
        self.assertEqual(code, 1)
        self.assertEqual(row['exit_code'], 0)
        self.assertEqual(row['process_total_ms'], 50000)
        self.assertTrue(row['startup_limit_exceeded'])
        self.assertFalse(row['observation_timed_out'])
        self.assertIn('45s', row['abort_reason'])
        self.assertEqual(row['revealed_frame'], 50)
        self.assertEqual(row['ui_peak_working_set_bytes'], 4096)
        self.assertFalse(row['ui_peak_sampled_after_exit'])
        self.ui.kill.assert_not_called()
        self.assertNotIn('--managed-library', self.launch.call_args.args[0])

    def test_watchdog_stops_only_its_ui_and_retains_evidence(self):
        self.duration = 60
        self.report = None
        code, row = self.execute('--managed')
        self.assertEqual(code, 1)
        self.assertTrue(row['observation_timed_out'])
        self.assertTrue(row['termination_requested'])
        self.assertEqual(row['exit_code'], 1)
        self.assertEqual(row['process_total_ms'], 45000)
        self.assertIn('TimeoutExpired', row['abort_reason'])
        self.ui.kill.assert_called_once_with()
        self.ui.wait.assert_called_once_with(timeout=30)
        self.register.kill.assert_not_called()

    def test_timeout_does_not_claim_exit_when_wait_fails(self):
        self.duration = 120
        self.ui.kill.side_effect = None
        self.ui.wait.side_effect = subprocess.TimeoutExpired('owned', 30)
        code, row = self.execute('--observe-seconds', '60')
        self.assertEqual(code, 1)
        self.assertIsNone(row['exit_code'])
        self.assertIn('unconfirmed', row['cleanup_error'])
        self.assertEqual(row['process_total_ms'], 60000)

    def test_dart_failure_preserves_partial_timings_and_exit(self):
        self.exit_code = 1
        self.report = {'host': 42, 'error': 'library error'}
        code, row = self.execute()
        self.assertEqual(code, 1)
        self.assertIn('library error', row['abort_reason'])
        self.assertEqual(row['host'], 42)
        self.assertEqual(row['exit_code'], 1)
        self.ui.kill.assert_not_called()

    def test_missing_milestone_fails_even_after_zero_exit(self):
        del self.report['storage']
        code, row = self.execute()
        self.assertEqual(code, 1)
        self.assertIn('storage', row['abort_reason'])
        self.assertEqual(row['exit_code'], 0)

    def test_missing_visibility_and_peak_do_not_pass(self):
        self.win.visible.return_value = False
        self.win.ui_peak.side_effect = OSError('memory unavailable')
        code, row = self.execute()
        self.assertEqual(code, 1)
        self.assertIsNone(row['first_visible_ms'])
        self.assertIsNone(row['ui_peak_working_set_bytes'])
        self.assertIn('memory unavailable', row['ui_peak_last_error'])

    def test_setup_failure_records_reason_without_launching(self):
        self.copy.side_effect = OSError('copy failed')
        code, row = self.execute()
        self.assertEqual(code, 1)
        self.assertIn('copy failed', row['abort_reason'])
        self.assertIsNone(row['exit_code'])
        self.assertIsNone(row['pid'])
        self.launch.assert_not_called()

    def test_registration_failure_never_launches_ui(self):
        self.register.poll.return_value = 2
        code, row = self.execute('--managed')
        self.assertEqual(code, 1)
        self.assertEqual(row['registration']['exit_code'], 2)
        self.assertIn('register', row['abort_reason'])
        self.assertIsNone(row['pid'])
        self.launch.assert_called_once()

    def test_invalid_windows_are_rejected_before_creating_output(self):
        for value in ['44', '901', 'NaN', '60.5']:
            with self.subTest(value=value), redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                probe.main([*self.args, '--observe-seconds', value])
        self.assertFalse(self.output.exists())


if __name__ == '__main__':
    unittest.main()
