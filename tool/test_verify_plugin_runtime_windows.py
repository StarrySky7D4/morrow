"""Synthetic receipts only. No Cargo, runtime process, or desktop required."""
from contextlib import redirect_stderr, redirect_stdout
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import verify_plugin_runtime_windows as verify


def transcript():
    rows = [f'test {name} ... ok' for name in verify.REQUIRED]
    return '\n'.join(rows + [
        'test optional ... ignored, fixture required',
        f'test result: ok. {len(rows)} passed; 0 failed; 1 ignored; 0 measured; 0 filtered out;',
    ])


def evidence(run):
    for name in ('junction-parent', 'events'):
        (run / 'native' / f'{name}-join.txt').write_text(
            'original_join_returned=true\noriginal_worker_succeeded=true\n', encoding='utf-8')
    (run / 'picker/native-preflight-cancel.txt').write_text(
        'native_bridge_preflight=true\nshown_native_dialog=false\n', encoding='utf-8')
    worker = run / 'worker'
    (worker / 'native-close-refusal-exit.txt').write_text(
        'original_join_returned=true\nunknown=true\nnative_complete=false\n', encoding='utf-8')
    for lang in verify.LANGUAGES:
        (worker / f'{lang}-exit.txt').write_text(
            'original_join_returned=true\nresult=Ok(())\nunknown=false\nowner_returned=true\n'
            'native_complete=true\ndisconnect=Some(Ok(()))\nmaintenance=Some(Ok(()))\n',
            encoding='utf-8')
        for i in (1, 2):
            (worker / f'{lang}-frame{i}.capnp').write_bytes(bytes([i]))
            (worker / f'{lang}-frame{i}.txt').write_text(
                f'sequence={i}\nexecution=Report {{ outcome: Ok(0), host_calls: 2, '
                f'fuel_remaining: {100 - i} }}\n', encoding='utf-8')


class RuntimeDriverTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.cache = Path(temp.name).resolve()
        self.modules = self.cache / 'input'
        self.modules.mkdir()
        self.inputs = {}
        rows = []
        for lang in verify.LANGUAGES:
            name = f'watch-{lang}.wasm'
            data = lang.encode()
            self.inputs[name] = data
            (self.modules / name).write_bytes(data)
            rows.append(dict(path='old\\' + name, sha256=verify.sha(data), bytes=len(data)))
        receipt = self.cache / 'pins.json'
        receipt.write_text(json.dumps(dict(SDK_modules=rows)), encoding='utf-8')
        pins = patch.object(verify, 'RECEIPT', receipt)
        pins.start()
        self.addCleanup(pins.stop)

    def prepare(self):
        with redirect_stdout(io.StringIO()):
            return verify.prepare(self.cache, self.inputs)

    def test_pin_lookup_accepts_only_named_exact_bytes(self):
        self.assertEqual(verify.pinned_modules(self.modules), self.inputs)
        path = self.modules / 'watch-c.wasm'
        for bad in (b'x', b'cc'):
            path.write_bytes(bad)
            with self.assertRaisesRegex(ValueError, 'watch-c.wasm'):
                verify.pinned_modules(self.modules)
        path.unlink()
        with self.assertRaisesRegex(ValueError, 'watch-c.wasm'):
            verify.pinned_modules(self.modules)

    def test_fresh_single_level_environment_does_not_reuse_prior_outputs(self):
        with patch.dict(os.environ, {'MORROW_TEST_CRASH_AT': 'invalid',
                                    'MORROW_WATCH_NATIVE_EVIDENCE': 'old'}):
            first, env = self.prepare()
            second, _ = self.prepare()
            self.assertEqual(os.environ['MORROW_WATCH_NATIVE_EVIDENCE'], 'old')
        self.assertNotEqual(first, second)
        self.assertEqual(first.parent, self.cache)
        self.assertNotIn('MORROW_TEST_CRASH_AT', env)
        for key in ('TEMP', 'TMP', 'TMPDIR'):
            self.assertEqual(Path(env[key]), first)
        for role in ('worker', 'native', 'picker'):
            target = Path(env[f'MORROW_WATCH_{role.upper()}_EVIDENCE'])
            self.assertEqual(target, first / role)
            self.assertEqual(list(target.iterdir()), [])
        self.assertEqual(verify.pinned_modules(Path(env['MORROW_WATCH_SDK_MODULES'])), self.inputs)

    def test_git_cache_is_refused_before_creation(self):
        (self.cache / '.git').mkdir()
        before = set(self.cache.iterdir())
        with self.assertRaises(ValueError):
            self.prepare()
        self.assertEqual(before, set(self.cache.iterdir()))

    def test_empty_filtered_failed_or_duplicated_transcript_is_refused(self):
        text = transcript()
        self.assertEqual(verify.check_log(text),
                         dict(groups=1, passed=len(verify.REQUIRED), ignored=1))
        for bad in ('', text.replace('0 filtered', '1 filtered'),
                    text.replace('... ok', '... FAILED', 1), text + '\n' + text,
                    text.replace(verify.REQUIRED[1], 'different')):
            with self.assertRaises(ValueError):
                verify.check_log(bad)

    def test_missing_frames_contradictory_exit_and_budget_reset_are_refused(self):
        run, _ = self.prepare()
        evidence(run)
        self.assertIn('worker/rust-frame1.capnp', verify.check_evidence(run))
        for relative, change in [
            ('worker/c-frame2.capnp', lambda _: b''),
            ('worker/cpp-frame2.txt', lambda b: b.replace(b'98', b'99')),
            ('worker/rust-exit.txt', lambda b: b + b'unknown=true\n'),
            ('worker/native-close-refusal-exit.txt', lambda b: b.replace(b'true', b'false')),
            ('picker/native-preflight-cancel.txt', lambda b: b.replace(b'false', b'true')),
        ]:
            path = run / relative
            original = path.read_bytes()
            path.write_bytes(change(original))
            with self.subTest(relative=relative), self.assertRaises(ValueError):
                verify.check_evidence(run)
            path.write_bytes(original)
        (run / 'native/events-join.txt').unlink()
        with self.assertRaisesRegex(ValueError, 'join evidence'):
            verify.check_evidence(run)

    def invoke(self, rc, digests, mutate=False):
        def cargo(cmd, *, cwd, env, stdout, stderr):
            self.assertIn('--locked', cmd)
            self.assertIn('--offline', cmd)
            self.assertIn('--test-threads=1', cmd)
            self.assertNotIn('--ignored', cmd)
            self.assertEqual(cwd, verify.ROOT)
            self.run_dir = Path(env['TEMP'])
            evidence(self.run_dir)
            if mutate:
                (self.run_dir / 'wasm/watch-c.wasm').write_bytes(b'x')
            stdout.write(transcript().encode())
            return rc

        argv = ['driver', '--watch-modules', str(self.modules)]
        with (patch.object(sys, 'argv', argv), patch.object(sys, 'platform', 'win32'),
              patch.object(verify, 'CACHE', self.cache),
              patch.object(verify, 'revision', return_value='source'),
              patch.object(verify, 'source_digest', side_effect=digests),
              patch.object(verify.subprocess, 'call', side_effect=cargo) as call,
              redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO())):
            status = verify.main()
            call.assert_called_once()
        return status, json.loads((self.run_dir / 'result.json').read_bytes())

    def test_success_is_scoped_and_never_certifies_a_release(self):
        status, report = self.invoke(0, ['a', 'a'])
        self.assertEqual((status, report['status']), (0, 'PASS'))
        self.assertFalse(report['release_eligible'])
        self.assertTrue((self.run_dir / 'plan.json').is_file())
        self.assertEqual(report['log_sha256'], verify.sha(transcript().encode()))

    def test_nonzero_exit_preserves_log_without_retry(self):
        status, report = self.invoke(101, ['a'])
        self.assertNotEqual(status, 0)
        self.assertEqual(report['exit_code'], 101)
        self.assertEqual(report['status'], 'FAIL')
        self.assertEqual((self.run_dir / 'cargo.log').read_bytes(), transcript().encode())

    def test_source_or_guest_change_prevents_pass(self):
        for mutate in (False, True):
            status, report = self.invoke(0, ['a', 'a' if mutate else 'b'], mutate)
            self.assertNotEqual(status, 0)
            self.assertEqual(report['status'], 'FAIL')
            expected = 'digest mismatch' if mutate else 'Source or watch modules changed'
            self.assertIn(expected, report['error'])


if __name__ == '__main__':
    unittest.main()
