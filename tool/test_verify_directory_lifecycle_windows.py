"""Offline checks for qualification receipts. No native commands are run."""
import re
import tempfile
import unittest
from pathlib import Path

import verify_directory_lifecycle_windows as driver


class DirectoryLifecycleTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.store = self.root / 'protected-directory-fixture'
        self.store.mkdir()
        self.guest = {'bytes': 23, 'sha256': 'a1' * 32}

    def test_manifest_matches_all_native_ignored_tests_and_labels(self):
        source = (driver.ROOT / 'workbench_host/tests/directory_protected_sdk.rs').read_text(encoding='utf-8')
        names = re.findall(r'(?m)^#\[test\]\s+#\[ignore = .*?\]\s+fn (\w+)\(\)', source)
        self.assertEqual(len(names), 15)
        self.assertCountEqual(names, [method.name for method in driver.METHODS])
        for method in driver.METHODS:
            body = source.split(f'fn {method.name}() {{')[1].split('\n}')[0]
            if method.case:
                self.assertIn(f', "{method.case}");', body)
            else:
                selected = str(method.scope == 'selected-language-guest').lower()
                self.assertIn(f'qualify("{method.language}", {selected});', body)
        entries = [name + ': test' for name in names]
        driver.check_listing('\r\n'.join(entries + ['', '15 tests, 0 benchmarks']))
        for invalid in [entries[:9], entries + ['extra: test'], entries[:-1] + entries[:1]]:
            with self.assertRaises(ValueError):
                driver.check_listing('\n'.join(invalid + ['15 tests, 0 benchmarks']))
        with self.assertRaises(ValueError):
            driver.check_listing('\n'.join(entries + ['9 tests, 0 benchmarks']))

    def receipt(self, method):
        stdout = (f'\nrunning 1 test\ntest {method.name} ... ok\n\n'
                  'test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 14 filtered out; finished in 1.27s\n')
        store = f'PROTECTED_DIRECTORY_STORE path={self.store}\n'
        guest = f'PROTECTED_DIRECTORY_GUEST language={method.language} bytes=23 sha256={"a1" * 32}\n'
        if method.case:
            stderr = (store + guest + f'PROTECTED_DIRECTORY_LIFECYCLE_PASS case={method.case} '
                      'protected_session=true original_owner_reclaimed=true original_handles_closed=true '
                      f'old_task_not_revived=true store={self.store}\n')
        else:
            stderr = (guest + store + f'PROTECTED_DIRECTORY_PASS language={method.language} actual_guest=true '
                      'protected_session=true root_and_child_closed=true approval_reopen=true '
                      'original_owner_reclaimed=true cancelled_capture_closed=true picker_provenance=false\n')
            if '_selected_directory_guest_' in method.name:
                stderr += (f'SELECTED_DIRECTORY_PASS language={method.language} actual_volume_root=true '
                           'retained_ancestors=true original_limits=true picker_time_identity=false\n')
        return stdout, stderr

    def test_every_method_needs_its_complete_proof(self):
        for method in driver.METHODS:
            with self.subTest(method=method.name):
                stdout, stderr = self.receipt(method)
                self.assertEqual(driver.check_method(method, stdout, stderr, self.guest, self.root), self.store)
                for line in stderr.splitlines(keepends=True):
                    for bad in (stderr.replace(line, ''), stderr + line):
                        with self.assertRaises(ValueError):
                            driver.check_method(method, stdout, bad, self.guest, self.root)

    def test_execution_is_exact_even_if_the_exit_code_would_be_zero(self):
        method = driver.METHODS[0]
        stdout, stderr = self.receipt(method)
        for old, new in [(method.name, 'another'), ('... ok', '... ignored'), ('1 passed', '0 passed'),
                         ('0 ignored', '1 ignored'), ('14 filtered', '8 filtered'), ('running 1', 'running 0'),
                         ('0 failed', '1 failed'), ('1.27s', '1.27s\ntest hidden ... ok')]:
            with self.assertRaises(ValueError):
                driver.check_method(method, stdout.replace(old, new), stderr, self.guest, self.root)
        with self.assertRaises(ValueError):
            driver.check_method(method, stdout * 2, stderr, self.guest, self.root)
        with self.assertRaises(ValueError):
            driver.check_method(method, stdout, stderr + 'test result: FAILED\n', self.guest, self.root)

    def test_selected_proof_cannot_replace_owner_proof_or_claim_picker_identity(self):
        method = driver.METHODS[9]
        stdout, stderr = self.receipt(method)
        for old, new in [('language=RUST', 'language=C'), ('a1' * 32, 'b2' * 32), ('bytes=23', 'bytes=24'),
                         ('retained_ancestors=true', 'retained_ancestors=false'),
                         ('original_limits=true', 'original_limits=false'),
                         ('picker_time_identity=false', 'picker_time_identity=true')]:
            with self.assertRaises(ValueError):
                driver.check_method(method, stdout, stderr.replace(old, new), self.guest, self.root)

    def test_lifecycle_binds_original_store_case_and_non_revival(self):
        method = driver.METHODS[-1]
        stdout, stderr = self.receipt(method)
        for old, new in [(method.case, 'another'), ('old_task_not_revived=true', 'old_task_not_revived=false'),
                         ('original_handles_closed=true', 'original_handles_closed=false'),
                         (f'store={self.store}', f'store={self.root}'), (str(self.store), str(self.root))]:
            with self.assertRaises(ValueError):
                driver.check_method(method, stdout, stderr.replace(old, new), self.guest, self.root)

    def test_not_even_same_length_artifact_changes_are_accepted(self):
        paths = [self.root / name for name in ('host', 'RUST', 'C', 'CPP')]
        for path in paths:
            path.write_bytes(b'synthetic')
        original = driver.pin(paths[0])
        guests = {path.name: driver.pin(path) for path in paths[1:]}
        driver.check_artifacts(original, guests)
        for path in paths:
            path.write_bytes(b'synthetiC')
            with self.assertRaises(ValueError):
                driver.check_artifacts(original, guests)
            path.write_bytes(b'synthetic')

    def test_original_build_inputs_must_remain_unchanged(self):
        build = dict(status='PASS_NEW_C_CPP_WASM_BUILD_STATIC_ABI_ONLY', original_inputs_unchanged=True,
                     tools_unchanged=True, sysroot_unchanged=True)
        driver.check_build(build)
        for key in ('status', 'original_inputs_unchanged', 'tools_unchanged', 'sysroot_unchanged'):
            with self.assertRaises(ValueError):
                driver.check_build(dict(build, **{key: False}))


if __name__ == '__main__':
    unittest.main()
