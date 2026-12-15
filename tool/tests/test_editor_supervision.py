"""Synthetic supervision events only. No workbench process or database."""
import copy
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import editor_supervision as supervision
from verify_editor_windows import verify_first_create


ARTIFACTS = {name: {'sha256': hashlib.sha256(name.encode()).hexdigest()}
             for name in ('host', 'package', 'supervisor')}


class EditorSupervisionTests(unittest.TestCase):
    def test_profile_verifier_uses_a_separate_cargo_target(self):
        build = Path(__file__).resolve().parents[2] / 'build'
        self.assertEqual(supervision.PROFILE_TARGET.parent, build)
        self.assertNotEqual(supervision.PROFILE_TARGET, build / 'workbench-host')
        self.assertEqual(supervision.PROFILE_CHECK,
                         supervision.PROFILE_TARGET / 'release/examples/verify_editor_profile.exe')

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.content = Path(tmp.name) / 'Content-测试'
        self.selections = {}
        # The Windows example separately tests actual encoded registry files.
        self.checker = self.enterContext(patch.object(supervision, '_selection_digest',
                                                     return_value='a' * 64))

    def pair(self, number=1, generation=1, store='store', phase='seed', pid=10):
        path = self.content / store
        path.mkdir(parents=True, exist_ok=True)
        for name in ('active-library.lock', 'workbench.db', 'workbench.db.audit-key'):
            (path / name).touch()
        (path / 'active-library.pb.lz4').write_bytes(b'x' * 48)
        profile = hashlib.sha256(path.resolve().as_posix().lower().encode()).hexdigest()
        running = dict(
            version=2, profile=profile, generation=generation, incarnation=f'{number:064x}',
            host_sha256=ARTIFACTS['host']['sha256'], package_sha256=ARTIFACTS['package']['sha256'],
            supervisor_sha256=ARTIFACTS['supervisor']['sha256'],
            supervisor_pid=100 + number, child_pid=200 + number,
            supervisor_creation_filetime=133000000000000000 + number * 10,
            child_creation_filetime=133000000000000001 + number * 10,
            phase='Running', owner_phase='Active', recovery_history_head='',
            normal_shutdown=None, durable_proof=False, child_exit_code=None,
            resource_reclaimed=False, tree_empty=False, child_exit=False, stdout_eof=False,
            stderr_eof=False, control_reaped=False, gate_closed=False, business_gate_revoked=False,
            business_outcome='Unknown', protocol_ack='not_applicable',
            abnormal_resource_closure_protocol=1)
        released = dict(running, phase='Released', owner_phase='Released', normal_shutdown=True,
                        durable_proof=True, child_exit_code=0, resource_reclaimed=True,
                        tree_empty=True, child_exit=True, stdout_eof=True, stderr_eof=True,
                        control_reaped=True, gate_closed=True)
        return [dict(event='opened', phase=phase, pid=pid, record=running),
                dict(event='released', phase=phase, pid=pid, record=released,
                     process_exit=0, channel_exit=0)]

    def run_phase(self, events, scenario='history', phase='seed', pid=10, previous=None):
        path = self.content / f'supervision-{phase}.jsonl'
        if isinstance(events, list):
            events = ''.join(json.dumps(e) + '\n' for e in events)
        path.write_text(events, encoding='utf-8')
        return supervision.verify_phase(self.content, scenario, phase, pid, ARTIFACTS,
                                        previous if previous is not None else [],
                                        selections=self.selections)

    def test_bind_single_and_double_lifetimes_to_each_supported_scenario(self):
        for scenario, phase in [('history', 'seed'), ('resume', 'new-seed'),
                                ('reselection', 'reselect'), ('committed-history', 'reselect'),
                                ('capacity', 'capacity'), ('first-create', 'first-lost'),
                                ('faults', 'business'),
                                ('ui-context', 'context'), ('import-cleanup', 'imports')]:
            with self.subTest(scenario=scenario):
                first = self.pair(phase=phase)
                both = first + self.pair(2, 2, phase=phase)
                double = scenario in ('faults', 'ui-context', 'import-cleanup')
                valid = both if double else first
                self.assertEqual(self.run_phase(valid, scenario, phase), valid)
                with self.assertRaises(ValueError):
                    self.run_phase(first if double else both, scenario, phase)
        for scenario in ('diskfull', 'retirement', 'other'):
            with self.assertRaises(ValueError):
                self.run_phase(self.pair(), scenario)

    def test_workspace_original_interleaving_and_live_process_exclusion(self):
        first = self.pair(1, 1, 'store-a', 'workspace')
        second = self.pair(2, 2, 'store-a', 'workspace')
        other = self.pair(3, 1, 'store-a-other', 'workspace')
        third = self.pair(4, 3, 'store-a', 'workspace')
        valid = first + [second[0], other[0], second[1]] + third + [other[1]]
        self.assertEqual(self.run_phase(valid, 'workspace', 'workspace'), valid)
        for bad in [first + second + other + third, valid[:-1], valid + other,
                    valid[:6] + valid[6:][::-1]]:
            with self.assertRaises(ValueError):
                self.run_phase(bad, 'workspace', 'workspace')
        for event in third:
            event['record']['supervisor_pid'] = other[0]['record']['child_pid']
        with self.assertRaises(ValueError):
            self.run_phase(valid, 'workspace', 'workspace')

    def test_generations_and_process_incarnations_span_clients_and_stores(self):
        seed = self.run_phase(self.pair())
        previous = [dict(phase='seed', window={'pid': 10}, supervision=seed)]
        second = self.pair(2, 2, phase='recover', pid=11)

        def recover(events):
            return self.run_phase(events, phase='recover', pid=11, previous=previous)

        self.assertEqual(recover(second), second)
        for replacement in [dict(generation=1), dict(generation=3),
                            dict(incarnation=seed[0]['record']['incarnation']),
                            dict(child_pid=101, child_creation_filetime=133000000000000010)]:
            bad = copy.deepcopy(second)
            for event in bad:
                event['record'].update(replacement)
            with self.subTest(replacement=replacement), self.assertRaises(ValueError):
                recover(bad)
        # A PID alone may be recycled after a normal release.
        for event in second:
            event['record']['child_pid'] = 201
        self.assertEqual(recover(second), second)
        previous.append({'supervision': second})
        self.content = self.content.parent / 'content-live'
        live = self.pair(3, 1, phase='live-retire', pid=12)
        self.assertEqual(self.run_phase(live, phase='live-retire', pid=12, previous=previous), live)
        for event in live:
            event['record']['incarnation'] = seed[0]['record']['incarnation']
        with self.assertRaises(ValueError):
            self.run_phase(live, phase='live-retire', pid=12, previous=previous)

    def test_each_original_field_required_and_release_identity_cannot_change(self):
        valid = self.pair()
        for index, event in enumerate(valid):
            for key in event['record']:
                bad = copy.deepcopy(valid)
                del bad[index]['record'][key]
                with self.subTest(index=index, key=key), self.assertRaises(ValueError):
                    self.run_phase(bad)
        for key, value in [('child_pid', 99), ('supervisor_pid', 99),
                           ('child_creation_filetime', 81), ('supervisor_creation_filetime', 82),
                           ('incarnation', 'a' * 64), ('generation', 2),
                           ('phase', 'ClosingUnconfirmed'), ('owner_phase', 'Retained'),
                           ('business_outcome', 'Success'), ('protocol_ack', 'confirmed'),
                           ('durable_proof', 1), ('child_exit_code', False),
                           ('control_reaped', False), ('normal_shutdown', False),
                           ('abnormal_resource_closure_prepared', {})]:
            bad = copy.deepcopy(valid)
            bad[1]['record'][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.run_phase(bad)

    def test_paired_forgery_cannot_replace_client_artifacts_directory_or_types(self):
        for key, value in [('profile', 'a' * 64), ('incarnation', 'A' * 64),
                           ('host_sha256', 'b' * 64), ('package_sha256', 'c' * 64),
                           ('supervisor_sha256', 'd' * 64), ('supervisor_pid', 10),
                           ('child_pid', 101), ('generation', True), ('version', 2.0),
                           ('supervisor_creation_filetime', 0), ('child_creation_filetime', 1.0),
                           ('recovery_history_head', 'f' * 64), ('business_gate_revoked', True)]:
            events = self.pair()
            for event in events:
                event['record'][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.run_phase(events)
        for key, value in [('process_exit', False), ('channel_exit', 0.0),
                           ('pid', 11), ('phase', 'retire'), ('extra', 0)]:
            events = self.pair()
            events[1][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.run_phase(events)

    def test_malformed_records_and_incomplete_prior_stage_fail_closed(self):
        pair = self.pair()
        text = ''.join(json.dumps(e) + '\n' for e in pair)
        duplicate = text.replace('"gate_closed": false', '"gate_closed": true, "gate_closed": false')
        for bad in [[], pair[::-1], pair + pair, [None, pair[1]], duplicate, text + '\n', '{']:
            with self.assertRaises(ValueError):
                self.run_phase(bad)
        for prior in [{}, {'supervision': pair[:1]}, {'supervision': pair, 'window': {'pid': 11}}]:
            with self.assertRaises(ValueError):
                self.run_phase(self.pair(2, 2), previous=[prior])

    def test_reject_missing_managed_lease_and_invalid_selection(self):
        events = self.pair()
        directory = self.content / 'store'
        (directory / 'active-library.lock').unlink()
        with self.assertRaisesRegex(ValueError, 'managed editor'):
            self.run_phase(events)
        (directory / 'active-library.lock').touch()
        pointer = directory / 'active-library.pb.lz4'
        pointer.unlink()
        with self.assertRaisesRegex(ValueError, 'library selection'):
            self.run_phase(events)
        for size in (0, 43, 32769):
            pointer.write_bytes(b'x' * size)
            with self.assertRaisesRegex(ValueError, 'library selection'):
                self.run_phase(events)
        self.checker.assert_not_called()

    def test_selection_rechecked_and_bound_across_clients(self):
        events = self.run_phase(self.pair())
        self.checker.return_value = 'b' * 64
        with self.assertRaisesRegex(ValueError, 'selection changed'):
            self.run_phase(self.pair(2, 2, phase='recover', pid=11), phase='recover',
                           pid=11, previous=[{'supervision': events}])

    def test_invalid_original_selection_cannot_be_ignored(self):
        self.checker.side_effect = ValueError('Invalid initial editor library selection')
        with self.assertRaisesRegex(ValueError, 'library selection'):
            self.run_phase(self.pair())

    def test_win32_extended_drive_and_unc_profiles(self):
        for source, normalized in [(r'\\?\C:\Mixed\Store', 'c:/mixed/store'),
                                   (r'\\?\UNC\Host\Share\Store', '//host/share/store')]:
            directory = Mock()
            directory.resolve.return_value = source
            expected = hashlib.sha256(normalized.encode('utf-8')).hexdigest()
            self.assertEqual(supervision._path_digest(directory), expected)


class FirstCreateReceipts(unittest.TestCase):
    def test_both_fresh_discoveries_keep_the_withheld_first_operation(self):
        identity = dict(card_id='one', draft_id='two', operation='three', source_revision='0',
                        business_revision='1', commit_digest=list(range(32)), request_base64='AQ==')
        rows = []
        for index, phase in enumerate(('first-lost', 'first-discover', 'first-verify')):
            record = dict(phase=phase, complete=True, pid=index + 1,
                          identity=identity.copy())
            if not index:
                record.update(business_submissions=1, prepare_close_refused=True, product_close_refused=True,
                              dirty_successor_claimed_durable=False, selected_path_deleted=True,
                              fault='withheld_first_create_reply_then_transport_eof', original_transport_exit=0)
            else:
                record.update(previous_pid=1, discovery='workbench_menu_before_diagnostics',
                              resume_offered=False, v2_recovery_count=0, active_sessions=0,
                              save_controls=0, observed_revision="1",
                              attachment_sha256=hashlib.sha256(bytes([31, 4, 255, 7])).hexdigest())
            rows.append(dict(phase=phase, window=dict(pid=index + 1), result=record))
        verify_first_create(rows, supervised=False)
        with self.assertRaises(ValueError):
            verify_first_create(rows, supervised=True)
        ordered = copy.deepcopy(rows)
        ordered[0]['result']['fault'] = 'withheld_first_create_reply_then_ordered_supervisor_close'
        verify_first_create(ordered, supervised=True)
        with self.assertRaises(ValueError):
            verify_first_create(ordered, supervised=False)
        for index, change in [
            (0, {'product_close_refused': False}), (1, {'business_submissions': 1}),
            (1, {'save_controls': 1}), (2, {'observed_revision': '2'}),
            (1, {'v2_recovery_count': 1}), (1, {'attachment_sha256': '0'*64}),
            (2, {'resume_offered': True}), (2, {'previous_pid': 2}),
            (2, {'identity': dict(identity, operation='substitute')}),
        ]:
            mutated = copy.deepcopy(rows)
            mutated[index]['result'].update(change)
            with self.subTest(change=change), self.assertRaises(ValueError):
                verify_first_create(mutated, supervised=False)


if __name__ == '__main__':
    unittest.main()
