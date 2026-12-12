"""C10 wrapper tests use only temporary synthetic files and a fake runner."""
from contextlib import closing
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import unittest
from unittest.mock import patch

if __package__:
    from . import profile_scale_queries as probe
else:
    import profile_scale_queries as probe


class ScaleCopyTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.target = self.base / 'run'
        self.root = self.base / 'morrow-c10-3-deadbeef'
        self.lib = self.root / 'library-0123abcd'
        self.lib.mkdir(parents=True)
        self.db = self.lib / 'workbench.db'
        with closing(sqlite3.connect(self.db)) as db:
            db.execute('CREATE TABLE cards(id TEXT PRIMARY KEY)')
            db.executemany('INSERT INTO cards VALUES(?)', [(f'card-{i:06}',) for i in range(3)])
            db.commit()
        (self.lib / 'workbench.db.audit-key').write_bytes(b'fake')
        plugins = self.lib / 'plugin-manager'
        plugins.mkdir()
        (plugins / 'fixture').write_bytes(b'test')
        self.report = self.root / 'scale.json'
        self.data = dict(library=str(self.lib), host_mode='supervised', schema_version=1,
                         requested_cards=3, created_cards=3, requested_migrations=1,
                         migrated_cards=1, tasks=6, save_ms=3, library_ready=True, queries=[],
                         queries_passed=False, failed_phase='narrow_open',
                         database_bytes_final=self.db.stat().st_size)
        probe.write(self.report, self.data)
        artifact = self.base / 'fake'
        artifact.write_bytes(b'fake')
        env = {'MORROW_WORKBENCH_' + key: str(artifact)
               for key in ('HOST', 'PACKAGE', 'SUPERVISOR')}
        env['MORROW_SCALE_PARENT'] = str(self.lib)
        context = patch.dict(os.environ, env)
        context.start()
        self.addCleanup(context.stop)

    def fake_flutter(self, command, env, **kwargs):
        self.assertEqual(command[-1], 'test/native_scale_copy_test.dart')
        self.assertNotIn('MORROW_SCALE_PARENT', env)
        output = Path(env['MORROW_C10_COPY_OUTPUT'])
        ticket = env['MORROW_C10_COPY_TICKET']
        copy = output / ('query-copy-' + ticket)
        self.assertFalse((copy / 'workbench.db').samefile(self.db))
        self.assertEqual(probe.manifest(copy), probe.manifest(self.lib))
        (copy / 'workbench.db').write_bytes(b'changed copy')
        (output / 'claimed').touch(exist_ok=False)
        samples = [dict(operation=f'c10-{ticket}-{width}-{trial}', width=width,
                        status='ok', hits=hits, **{'pass': trial})
                   for width, hits in [('narrow', 1), ('wide', 3)]
                   for trial in ('first', 'warm')]
        probe.write(output / 'scale.json', dict(
            library=str(copy), host_mode='supervised', queries=samples,
            copied_cards=3, created_cards=0, queries_passed=True))
        return subprocess.CompletedProcess(command, 0)

    def execute(self, runner):
        with patch.object(probe.subprocess, 'run', side_effect=runner) as launch:
            code = probe.run(self.report, self.target, 3, 'stub')
            launch.assert_called_once()
        proof = json.loads((self.target / 'proof.json').read_bytes())
        self.assertEqual(code == 0, proof['passed'])
        return proof

    def test_copies_without_opening_original_and_never_reuses_output(self):
        connect = sqlite3.connect
        with patch.object(probe.sqlite3, 'connect', wraps=connect) as db:
            self.assertTrue(self.execute(self.fake_flutter)['passed'])
            self.assertEqual(db.call_count, 1)
            self.assertIn(self.target.as_uri(), db.call_args.args[0])
            self.assertIn('mode=ro&immutable=1', db.call_args.args[0])
        with self.assertRaises(FileExistsError):
            probe.prepare(self.report, self.target, 3)

    def test_preserves_unknown_query_and_refuses_to_run(self):
        self.data['queries'] = [dict(status='unknown')]
        self.report.write_text(json.dumps(self.data))
        with self.assertRaises(ValueError):
            probe.prepare(self.report, self.target, 3)
        self.assertFalse(self.target.exists())

    def test_unexpected_scale_directory_and_live_journals_are_rejected(self):
        with self.assertRaises(ValueError):
            probe.prepare(self.report, self.target, 4)
        with self.assertRaises(ValueError):
            probe.prepare(self.report, self.lib / 'bad', 3)
        self.assertFalse((self.lib / 'bad').exists())
        for suffix in ('-wal', '-journal'):
            journal = self.lib / ('workbench.db' + suffix)
            journal.write_bytes(b'pending')
            with self.assertRaises(ValueError):
                probe.prepare(self.report, self.target, 3)
            self.assertFalse(self.target.exists())
            journal.unlink()

    def test_same_size_wrong_ids_are_rejected(self):
        with closing(sqlite3.connect(self.db)) as db:
            db.execute("UPDATE cards SET id='card-000005' WHERE id='card-000001'")
            db.commit()
        with self.assertRaisesRegex(ValueError, 'sequence'):
            probe.prepare(self.report, self.target, 3)
        self.assertFalse((self.target / 'copy.json').exists())

    def test_skipped_flutter_probe_is_not_success(self):
        proof = self.execute(lambda *a, **kw: subprocess.CompletedProcess([], 0))
        self.assertTrue(proof['source_unchanged'])
        self.assertFalse(proof['passed'])

    def test_completed_source_requires_fresh_operations_and_complete_results(self):
        self.data.pop('failed_phase')
        self.data.update(queries_passed=True, queries=[dict(status='ok')] * 4)
        self.report.write_text(json.dumps(self.data))

        def stale(*args, **kwargs):
            outcome = self.fake_flutter(*args, **kwargs)
            report = self.target / 'scale.json'
            data = json.loads(report.read_bytes())
            data['queries'][0]['operation'] = 'c10-narrow-first'
            report.write_text(json.dumps(data))
            return outcome

        self.assertFalse(self.execute(stale)['passed'])

    def test_changed_original_fails_even_with_four_queries(self):
        def corrupt(*args, **kwargs):
            outcome = self.fake_flutter(*args, **kwargs)
            (self.lib / 'plugin-manager' / 'fixture').write_bytes(b'changed')
            return outcome

        proof = self.execute(corrupt)
        self.assertTrue(proof['four_queries_passed'])
        self.assertFalse(proof['source_unchanged'])
        self.assertFalse(proof['passed'])


if __name__ == '__main__':
    unittest.main()
