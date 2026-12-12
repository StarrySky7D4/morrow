"""Read-only checks on the reviewed checkout. Mutations use new temporary copies only."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool"))
sys.path.insert(0, str(ROOT / "tool/windows"))
import sdk_channel_review as review


class ReviewFailures(unittest.TestCase):
    def test_optimized_python_rejected_before_processing_any_arguments(self):
        runner = ROOT / "tool/windows/verify_sdk_channel_words.py"
        for args in ([], ["--reviewed-sdk-tree", review.TREE]):
            with self.subTest(args=args):
                result = subprocess.run([sys.executable, "-B", "-O", str(runner), *args],
                                        capture_output=True, text=True, timeout=15)
                self.assertEqual(result.returncode, 2)
                self.assertIn("requires Python assertions", result.stderr)

    def test_post_build_exceptions_are_limited_to_fixture_output_trees(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            (root / "sdk").mkdir()
            (root / "sdk/file").write_bytes(b"input")
            files = {"sdk/file": b"input"}
            for lock in review.LOCKS:
                for folder in ("build", "dist"):
                    output = (root / lock).parent / folder
                    output.mkdir(parents=True)
                    (output / "generated").write_bytes(b"output")
            with self.assertRaisesRegex(ValueError, "Extra or missing"):
                review.check_files(root, files, copy=True)
            review.check_files(root, files, copy=True, before_build=False)
            for name in ("sdk/.cargo/config.toml", "sdk/fixtures/other/dist/x",
                         "sdk/fixtures/rust-channel-bounded-reusable-001/buildx/other",
                         ".cargo/config.toml"):
                with self.subTest(name=name):
                    extra = root / name
                    extra.parent.mkdir(parents=True, exist_ok=True)
                    extra.write_bytes(b"drift")
                    with self.assertRaisesRegex(ValueError, "Extra"):
                        review.check_files(root, files, copy=True, before_build=False)
                    extra.unlink()

    def test_wrong_tree_short_id_and_head_drift(self):
        for value in ("", review.TREE[:8], "a" * 40):
            with self.subTest(value=value), mock.patch.object(review, "git") as git:
                with self.assertRaisesRegex(ValueError, "Unreviewed SDK tree"):
                    review.reviewed_blobs(ROOT, value)
                git.assert_not_called()
        with mock.patch.object(review, "git", return_value=b"b" * 40):
            with self.assertRaisesRegex(ValueError, "HEAD"):
                review.reviewed_blobs(ROOT, review.TREE)

    def test_non_file_or_missing_index_entries_fail_before_reading_blobs(self):
        for mode in (b"120000", b"100644"):
            raw = mode + b" blob " + b"f" * 40 + b"\tfile\0"
            with mock.patch.object(review, "git", side_effect=[review.TREE.encode(), raw, b""]):
                with self.assertRaisesRegex(ValueError, "Non-file|index"):
                    review.reviewed_blobs(ROOT, review.TREE)

    def test_method_and_fixture_identity_not_just_count(self):
        methods = sorted(review.METHODS)
        self.assertEqual(len(methods), 8)
        review.check_methods(methods)
        for wrong in (methods[1:], methods + methods[:1],
                      ["substitute", *methods[1:]], [methods[1], *methods[1:]]):
            with self.assertRaisesRegex(ValueError, "method inventory"):
                review.check_methods(wrong)
        with self.assertRaisesRegex(ValueError, "fixtures"):
            review.ReviewedSdk(ROOT, review.TREE, (*review.MODES[:-1], "directory-oneshot-003"))

    def test_identical_counts_cannot_hide_different_changes(self):
        prior = dict.fromkeys(review.CHANGED, "original")
        prior.update({f"unchanged-{i}": "original" for i in range(48)})
        current = {**prior, **dict.fromkeys(review.CHANGED | review.ADDED, "current")}
        review.check_delta(prior, current)
        moved = dict(current)
        moved["rust/src/channel.rs"] = "original"
        moved["unchanged-0"] = "current"
        different = dict(current)
        different["rust/contracts/other.capnp"] = different.pop("rust/contracts/mutation_rename.capnp")
        for invalid in (moved, different, {**current, "extra": "new"}, prior):
            with self.assertRaisesRegex(ValueError, "delta"):
                review.check_delta(prior, invalid)

    def test_hardlinked_destination_is_not_a_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve() / "copy"
            (root / "sdk").mkdir(parents=True)
            source = root.parent / "outside"
            source.write_bytes(b"original")
            os.link(source, root / "sdk/file")
            with self.assertRaisesRegex(ValueError, "Shared SDK copy"):
                review.check_files(root, {"sdk/file": b"original"}, copy=True)

    def test_changed_core_contract_even_at_equal_length(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            (root / "core/schemas").mkdir(parents=True)
            (root / "core/schemas/channel.capnp").write_bytes(b"wire-2")
            with self.assertRaisesRegex(ValueError, "Core contract mismatch"):
                review.check_host(root, {"sdk/rust/contracts/channel.capnp": b"wire-1"})


class ReviewedCheckout(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.inputs = review.ReviewedSdk(ROOT, review.TREE, review.MODES)

    def test_checked_tree_and_original_pins(self):
        self.assertEqual(len(self.inputs.files), 348)
        self.assertEqual(len(self.inputs.binding["core_contract_sha256"]), 11)
        self.assertEqual(len(self.inputs.locks), 4)
        for lock in self.inputs.locks:
            self.assertEqual(lock["original_lock_sha256"], review.ORIGINAL)
            self.assertEqual(lock["copied_lock_sha256"], review.REFRESHED)
            self.assertEqual(len(lock["reviewed_source_changes"]), 14)
            self.assertEqual(lock["reviewed_source_additions"], ["rust/contracts/mutation_rename.capnp"])
        with self.assertRaisesRegex(ValueError, "independent"):
            self.inputs.check_copy(ROOT, refreshed=False)

    def test_only_four_locks_may_change_in_disposable_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            for name, data in self.inputs.files.items():
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
            self.inputs.check_copy(root, refreshed=False)
            extra = root / "sdk/untracked"
            extra.write_bytes(b"")
            with self.assertRaisesRegex(ValueError, "Extra or missing"):
                self.inputs.check_copy(root, refreshed=False)
            extra.unlink()
            for name in review.LOCKS:
                project = (root / name).parent
                review.sdk_lock.write(project, root / "sdk", update=True)
                info = review.sdk_lock.verify(project, root / "sdk", required=True)
                self.assertEqual((info["files"], info["sha256"]), (63, review.REFRESHED))
            self.inputs.check_copy(root, refreshed=True)
            self.inputs.recheck(root)
            with self.assertRaisesRegex(ValueError, "byte mismatch"):
                self.inputs.check_copy(root, refreshed=False)
            # Neither changing a copy lock nor replacing an unrelated artifact
            # pin with equal-length bytes can pass the post-build check.
            for name in (review.LOCKS[0], str(Path(review.LOCKS[1]).with_name("ARTIFACT_SHA256SUMS"))):
                path = root / name
                data = path.read_bytes()
                path.write_bytes(bytes([data[0] ^ 1]) + data[1:])
                with self.assertRaisesRegex(ValueError, "byte mismatch"):
                    self.inputs.check_copy(root, refreshed=True, before_build=False)
                path.write_bytes(data)
            review.check_files(ROOT, self.inputs.files)


if __name__ == "__main__":
    unittest.main()
