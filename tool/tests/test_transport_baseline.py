"""Read-only candidate integrity and no-reseal behavior; only copies are corrupted."""
from contextlib import redirect_stderr, redirect_stdout
import io
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import plugin_transport_baseline as baseline

class TransportBaselineTests(unittest.TestCase):
    def test_original_inventory(self):
        self.assertEqual(baseline.verify(), 17)

    def test_changed_missing_and_extra_originals_fail_without_repair(self):
        pin = baseline.BASELINE.with_suffix(".sha256").read_text().strip()
        for mode in ("changed", "missing", "extra"):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as tmp:
                folder = Path(tmp) / "copy"
                shutil.copytree(baseline.BASELINE, folder)
                file = folder / "rust-service.mplugin"
                if mode == "changed":
                    file.write_bytes(file.read_bytes() + b"changed")
                elif mode == "missing":
                    file.unlink()
                else:
                    (folder / "unlisted.wasm").write_bytes(b"unlisted")
                before = {p.name: p.read_bytes() for p in folder.iterdir() if p.is_file()}
                with self.assertRaises(ValueError):
                    baseline.verify(folder, pin)
                self.assertEqual(before, {p.name: p.read_bytes() for p in folder.iterdir() if p.is_file()})

    def test_capture_refuses_existing_directory_before_tools_or_inputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            marker = folder / "keep"
            marker.write_bytes(b"original")
            with self.assertRaisesRegex(ValueError, "new baseline ID"):
                baseline.capture(SimpleNamespace(directory=folder))
            self.assertEqual(marker.read_bytes(), b"original")
            self.assertEqual(list(folder.iterdir()), [marker])

# Independent libtest names from the three Cargo invocations. The last three
# HTTP methods are #[cfg(target_os = "windows")].
RUNTIME = ["six_original_transport_packages_keep_modules_profiles_and_bounded_budgets"]
SERVICE = [
    "generated_original_packages_serve_seven_methods_and_enforce_grants",
    "generated_runs_renew_without_reset_and_reopen_observed_and_unknown_without_resend",
]
HTTP = [
    "sdk_http_guest::credential_injection_and_http_error_are_observed_without_secret_in_request_material",
    "sdk_http_guest::dropped_response_is_unknown_not_retried_and_survives_store_reopen",
    "sdk_http_guest::seven_methods_preserve_binary_bytes_headers_and_durable_receipts",
    "sdk_http_guest::unapproved_endpoint_method_and_credential_never_send_or_create_intent",
    "sdk_http_guest::frozen_packages_preserve_real_tls_dpapi_and_durable_exact_response",
    "sdk_http_guest::frozen_packages_reject_wrong_tls_hostname_before_application_dispatch",
    "sdk_http_guest::frozen_packages_reject_wrong_tls_root_before_application_dispatch",
]


def report(names, filtered=0):
    count = len(names)
    return "\r\n".join([
        f"running {count} test{'s' if count != 1 else ''}",
        *(f"test {name} ... ok" for name in reversed(names)),
        "",
        f"test result: ok. {count} passed; 0 failed; 0 ignored; 0 measured; {filtered} filtered out; finished in 0.04s",
        "",
    ]).encode()


class TransportRunTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.folder = root / "copy"
        shutil.copytree(baseline.BASELINE, self.folder)
        self.pin = self.folder.with_suffix(".sha256")
        shutil.copyfile(baseline.BASELINE.with_suffix(".sha256"), self.pin)
        self.args = SimpleNamespace(directory=self.folder, build_root=root / "build", allow_network=False)
        self.out = io.StringIO()
        self.err = io.StringIO()

    def simulate(self, platform, outputs, exit_code=0, mutate=None):
        def cargo(command, *, cwd, env, stdout, stderr, check):
            self.assertEqual(command[:4], ["cargo", "test", "--locked", "--offline"])
            self.assertEqual(env["MORROW_TRANSPORT_BASELINE"], str(self.folder.resolve()))
            suite = command[command.index("--test") + 1]
            stdout.write(outputs[suite])
            stderr.write(b"compiler diagnostic \xff\r\n")
            if mutate:
                mutate()
            return subprocess.CompletedProcess(command, exit_code)

        with (patch.object(baseline.sys, "platform", platform),
              patch.object(baseline.subprocess, "run", side_effect=cargo) as runner,
              redirect_stdout(self.out), redirect_stderr(self.err)):
            baseline.run(self.args)
        return [call.args[0] for call in runner.call_args_list]

    def test_windows_and_linux_use_the_same_selectors_and_retain_separate_raw_logs(self):
        for platform, methods in [("win32", HTTP), ("linux", HTTP[:4])]:
            outputs = {"sdk_transport_frozen": report(RUNTIME), "sdk_service_guest": report(SERVICE),
                       "managed_http": report(methods, filtered=31)}
            commands = self.simulate(platform, outputs)
            self.assertEqual(commands[0][-2:], ["--test", "sdk_transport_frozen"])
            self.assertEqual(commands[1][-4:], ["sdk_service_guest", "--", "--ignored", "--nocapture"])
            self.assertEqual(commands[2][-5:], ["managed_http", "sdk_http_guest", "--", "--ignored", "--nocapture"])
        logs = list(self.args.build_root.glob("transport-run-*"))
        self.assertEqual(len(logs), 2)
        self.assertCountEqual([(folder / "managed_http.stdout.log").read_bytes() for folder in logs],
                              [report(HTTP, 31), report(HTTP[:4], 31)])
        self.assertEqual(self.out.getvalue().count("PASS:"), 2)

    def test_windows_requires_every_named_test_once_and_successful(self):
        valid = report(HTTP, 31)
        for invalid in [
            report([], 38), report(HTTP[:4], 31), report(HTTP[:-1] + ["sdk_http_guest::renamed"], 31),
            report(HTTP[:-1] + [HTTP[0]], 31), valid.replace(b"... ok", b"... ignored", 1),
            valid.replace(b"... ok", b"... FAILED", 1), valid.replace(b"7 passed", b"6 passed"),
            valid.replace(b"0 ignored", b"1 ignored"), valid.replace(b"running 7", b"running 0"),
            valid.split(b"test result:")[0], valid + valid,
        ]:
            with self.subTest(report=invalid), patch.object(baseline.sys, "platform", "win32"):
                with self.assertRaises(RuntimeError):
                    baseline.check_results("managed_http", invalid)

    def test_successful_exit_with_zero_or_wrong_tests_stops_without_pass(self):
        for results in [
            {"sdk_transport_frozen": report([], 1)},
            {"sdk_transport_frozen": report(RUNTIME), "sdk_service_guest": report(["other", SERVICE[0]])},
            {"sdk_transport_frozen": report(RUNTIME), "sdk_service_guest": report(SERVICE),
             "managed_http": report([], 38)},
        ]:
            with self.subTest(suites=list(results)), patch.object(baseline, "verify", wraps=baseline.verify) as verify:
                with self.assertRaises(RuntimeError):
                    self.simulate("win32", results)
                self.assertEqual(verify.call_count, 2)
                self.assertNotIn("PASS:", self.out.getvalue())

    def test_cargo_failure_retains_both_streams_and_rechecks_originals(self):
        with patch.object(baseline, "verify", wraps=baseline.verify) as verify:
            with self.assertRaises(subprocess.CalledProcessError):
                self.simulate("linux", {"sdk_transport_frozen": report(RUNTIME)}, exit_code=101)
            self.assertEqual(verify.call_count, 2)
        logs, = self.args.build_root.glob("transport-run-*")
        self.assertEqual((logs / "sdk_transport_frozen.stdout.log").read_bytes(), report(RUNTIME))
        self.assertEqual((logs / "sdk_transport_frozen.stderr.log").read_bytes(), b"compiler diagnostic \xff\r\n")
        self.assertNotIn("PASS:", self.out.getvalue())

    def test_failed_cargo_and_changed_original_both_remain_visible(self):
        file = self.folder / "rust-service.mplugin"
        with self.assertRaisesRegex(ValueError, "original changed") as error:
            self.simulate("win32", {"sdk_transport_frozen": b""}, exit_code=101,
                          mutate=lambda: file.write_bytes(b"changed"))
        self.assertIsInstance(error.exception.__context__, subprocess.CalledProcessError)
        self.assertEqual(file.read_bytes(), b"changed")
        self.assertNotIn("PASS:", self.out.getvalue())

    def test_changed_pin_bytes_prevent_pass_even_if_digest_still_matches(self):
        outputs = {"sdk_transport_frozen": report(RUNTIME), "sdk_service_guest": report(SERVICE),
                   "managed_http": report(HTTP, 31)}
        with self.assertRaisesRegex(ValueError, "root pin changed"):
            self.simulate("win32", outputs, mutate=lambda: self.pin.write_bytes(self.pin.read_bytes() + b"\n"))
        self.assertNotIn("PASS:", self.out.getvalue())

    def test_build_log_directory_cannot_modify_originals(self):
        self.args.build_root = self.folder / "build"
        with self.assertRaisesRegex(ValueError, "outside the original baseline"):
            self.simulate("win32", {})
        self.assertFalse(self.args.build_root.exists())
        self.assertEqual(baseline.verify(self.folder), 17)


if __name__ == "__main__":
    unittest.main()
