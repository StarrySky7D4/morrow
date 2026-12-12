"""Guard tests for the Windows crash fixture. No native processes required."""
import hashlib
from types import SimpleNamespace
import unittest
from unittest.mock import Mock

import verify_editor_crash_windows as fixture


class CrashFixtureTest(unittest.TestCase):
    def setUp(self):
        self.parents = {119: 118, 118: 117, 117: 116, 116: 115}
        self.launcher = SimpleNamespace(pid=115, poll=lambda: None)
        self.nonce = '5a' * 16
        self.receipt = dict(
            scenario='autosave', phase='seed', nonce=self.nonce, pid=117, executable=str(fixture.UI),
            visible=True, verified=True, draft_id='draft', card_id='card',
            save_operation='save', generation='1', request_sha256='0a' * 32,
            supervisor_pid=118, supervisor_creation_filetime=1180,
            host_pid=119, host_creation_filetime=1190,
            body_sha256=hashlib.sha256(
                f'  C3 草稿 😀\nWindows autosave {self.nonce}\n最后一行  '.encode()
            ).hexdigest(),
        )
        self.win = Mock()
        self.win.parents.return_value = self.parents
        self.win.open.side_effect = lambda stack, pid, expected=None: (pid + 1000, pid * 10)
        self.win.k.WaitForSingleObject.return_value = 258
        self.win.wait.side_effect = [fixture.ABRUPT, 0, 0]

    def test_ready_receipt_is_bound_to_phase_nonce_and_exact_content(self):
        fixture.validate(self.receipt, 'seed', self.nonce)
        for key, value in [('nonce', '2b' * 16), ('phase', 'recover'), ('verified', False),
                           ('body_sha256', '00' * 32), ('visible', False),
                           ('executable', str(fixture.HOST)), ('request_sha256', 'bad')]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                fixture.validate({**self.receipt, key: value}, 'seed', self.nonce)

    def test_disconnected_or_cyclic_ancestry_never_reaches_termination(self):
        for pid, parent in [(116, 0), (116, 117), (118, 115), (119, 117)]:
            self.win.parents.return_value = {**self.parents, pid: parent}
            with self.subTest(pid=pid, parent=parent), self.assertRaises(ValueError):
                fixture.crash_seed(self.win, self.launcher, self.receipt, Mock())
        self.win.k.TerminateProcess.assert_not_called()

    def test_committed_requires_one_revision_one_attempt_and_real_acknowledgement(self):
        proof = dict(self.receipt, scenario='committed', operation='op', digest_sha256='1a' * 32,
                     card_id=f'c3-editor-{self.nonce}', task_id='task', draft_generation='1',
                     draft_operation='draft-save',
                     source_revision='2', committed_revision='3', reply_withheld=True,
                     business_submissions=1, save_error_visible=True, body_sha256=hashlib.sha256(
                         f'C3 V2 😀  \nWindows  {self.nonce}\n最后一行'.encode()).hexdigest())
        fixture.validate(proof, 'seed', self.nonce, 'committed')
        with self.assertRaises(ValueError):
            fixture.validate(proof, 'seed', self.nonce, 'autosave')
        for key, value in [('operation', ''), ('digest_sha256', '00'), ('source_revision', '3'),
                           ('draft_generation', '0'), ('draft_operation', ''), ('task_id', ''),
                           ('card_id', 'another'), ('draft_id', ''),
                           ('reply_withheld', False), ('committed_revision', '4'),
                           ('business_submissions', 2), ('save_error_visible', False)]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                fixture.validate({**proof, key: value}, 'seed', self.nonce, 'committed')
        recovered = dict(proof, phase='recover', acknowledged=True, remaining_recoveries=0,
                         committed_draft_read_only=True, resume_rejected=True)
        for key in ('committed_draft_read_only', 'resume_rejected'):
            with self.subTest(key=key), self.assertRaises(ValueError):
                fixture.validate({**recovered, key: False}, 'recover', self.nonce, 'committed')
        fixture.validate(recovered, 'recover', self.nonce, 'committed')
        for key, value in [('acknowledged', False), ('remaining_recoveries', 1)]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                fixture.validate({**recovered, key: value}, 'recover', self.nonce, 'committed')

    def test_stale_session_and_early_exit_cannot_authorize_interruption(self):
        for key in ('host_creation_filetime', 'supervisor_creation_filetime'):
            with self.assertRaises(ValueError):
                fixture.crash_seed(self.win, self.launcher, {**self.receipt, key: 7}, Mock())
        self.win.k.WaitForSingleObject.return_value = 0
        with self.assertRaises(ValueError):
            fixture.crash_seed(self.win, self.launcher, self.receipt, Mock())
        self.win.k.TerminateProcess.assert_not_called()

    def test_only_the_original_ui_handle_is_terminated_and_all_three_are_observed(self):
        fixture.crash_seed(self.win, self.launcher, self.receipt, Mock())
        self.win.k.TerminateProcess.assert_called_once_with(1117, fixture.ABRUPT)
        self.assertEqual([call.args[0] for call in self.win.wait.call_args_list],
                         [1117, 1118, 1119])


if __name__ == '__main__':
    unittest.main()
