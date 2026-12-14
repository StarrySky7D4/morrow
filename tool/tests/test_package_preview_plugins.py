"""Exercise Windows preview packaging with synthetic build and install trees."""
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import package_preview_plugins as preview


class PreviewPluginTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.destination = self.root / "stage"
        self.destination.mkdir()
        self.archive = self.root / "preview.zip"
        self.installed = self.root / "build/windows/x64/runner/Release/plugins"
        self.installed.mkdir(parents=True)
        self.built = {}
        self.expected = {}
        for target, descriptor, name in (
            ("workbench-host", None, "workbench"),
            ("workbench-host", None, "codex-assist"),
            ("workbench-host", None, "http-forward"),
            ("mid-autumn-plugin", "mid_autumn/theme.json", "morrow-mid-autumn-1.2.3"),
            ("ui-plugins", "layout_zen/layout.json", "morrow-layout-zen-1.2.3"),
            ("ui-plugins", "effect_eco_glass/effect.json", "morrow-effect-eco-glass-1.2.3"),
        ):
            if descriptor:
                path = self.root / "plugins" / descriptor
                path.parent.mkdir(parents=True)
                path.write_text(json.dumps({"version": "1.2.3"}), encoding="utf-8")
            name += ".morrowplugin"
            build = self.root / "build" / target / "bundle" / name
            build.parent.mkdir(parents=True, exist_ok=True)
            self.built[name] = build
            self.expected[name] = data = name.encode("ascii")
            build.write_bytes(data)
            (self.installed / name).write_bytes(data)

    def write_zip(self, members, sums=None):
        if sums is None:
            sums = "".join(f"{hashlib.sha256(data).hexdigest()}  plugins/{name}\n"
                           for name, data in members.items())
        with zipfile.ZipFile(self.archive, "w") as archive:
            archive.writestr("SHA256SUMS.txt", sums)
            archive.writestr("data/control.txt", b"unrelated")
            for name, data in members.items():
                archive.writestr(f"plugins/{name}", data)

    def test_only_current_plugins_reach_preview(self):
        for stale in ("old.mplugin", "morrow-layout-zen-1.2.2.morrowplugin"):
            (self.installed / stale).write_bytes(b"old")
            (self.root / "build/ui-plugins/bundle" / stale).write_bytes(b"old")
        preview.stage(self.destination, preview.packages(self.root))
        actual = {p.name: p.read_bytes() for p in (self.destination / "plugins").iterdir()}
        self.assertEqual(actual, self.expected)
        self.write_zip(actual)
        preview.verify(self.destination, self.archive, preview.packages(self.root))

    def test_each_build_and_install_is_required_and_must_match(self):
        for name, build in self.built.items():
            for path in (build, self.installed / name):
                with self.subTest(path=path):
                    path.unlink()
                    with self.assertRaises(FileNotFoundError):
                        preview.packages(self.root)
                    path.write_bytes(b"corrupt")
                    with self.assertRaisesRegex(ValueError, "must match"):
                        preview.packages(self.root)
                    path.write_bytes(self.expected[name])

    def test_invalid_version_refused(self):
        path = self.root / "plugins/layout_zen/layout.json"
        path.write_text('{"version":"1.2.3/other"}', encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Invalid plugin version"):
            preview.packages(self.root)

    def test_zip_rejects_missing_stale_changed_or_unlisted_plugin(self):
        preview.stage(self.destination, preview.packages(self.root))
        name = "morrow-effect-eco-glass-1.2.3.morrowplugin"
        missing = self.expected.copy()
        del missing[name]
        for members, sums, error in (
            (missing, None, "ZIP plugin list"),
            ({**self.expected, "stale.mplugin": b"old"}, None, "ZIP plugin list"),
            ({**self.expected, name: b"changed"}, None, "bytes differ"),
            (self.expected, "", "checksum"),
        ):
            with self.subTest(error=error), self.assertRaisesRegex(ValueError, error):
                self.write_zip(members, sums)
                preview.verify(self.destination, self.archive, preview.packages(self.root))
