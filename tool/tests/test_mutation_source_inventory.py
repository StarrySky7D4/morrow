"""Keep crash qualification receipts bound to the split implementation files."""
import re
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MutationSourceInventoryTests(unittest.TestCase):
    def test_source_lists_cover_the_split_modules(self):
        common = {
            "lib/plugins/workbench_native.dart",
            "plugin_runtime/src/io_jobs.rs",
            "plugin_runtime/src/io_jobs/mutation_commands.rs",
        }
        for script, entries in (
            ("verify_guest_mutation_crash_recovery.ps1", common),
            ("verify_guest_mutation_content_crash.ps1", common | {"lib/plugins/plugin_library.dart"}),
        ):
            with self.subTest(script=script):
                source = (ROOT / "tool" / script).read_text(encoding="utf-8-sig")
                block = source.split("$sourceFiles = @(", 1)[1].split(")", 1)[0]
                paths = re.findall(r"'([^']+)'", block)
                self.assertEqual(len(paths), len(set(paths)))
                self.assertEqual([p for p in paths if not (ROOT / p).is_file()], [])
                expected = set(entries)
                for entry in entries:
                    module = (ROOT / entry).with_suffix("")
                    children = module.glob(f"*{Path(entry).suffix}")
                    expected.update(p.relative_to(ROOT).as_posix() for p in children)
                self.assertEqual(sorted(expected.difference(paths)), [])
