"""Stage and verify the Windows preview's first-party plugins."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile


# Match the install rules in windows/CMakeLists.txt. Never glob a build cache.
VERSIONED = (
    ("mid_autumn/theme.json", "mid-autumn-plugin", "morrow-mid-autumn"),
    ("layout_zen/layout.json", "ui-plugins", "morrow-layout-zen"),
    ("effect_eco_glass/effect.json", "ui-plugins", "morrow-effect-eco-glass"),
)


def packages(root):
    build = root / "build"
    installed = build / "windows/x64/runner/Release/plugins"
    paths = [build / "workbench-host/bundle" / f"{name}.morrowplugin"
             for name in ("workbench", "codex-assist", "http-forward")]
    for descriptor, target, prefix in VERSIONED:
        version = json.loads((root / "plugins" / descriptor).read_text("utf-8"))["version"]
        if not isinstance(version, str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
            raise ValueError(f"Invalid plugin version in {descriptor}")
        paths.append(build / target / "bundle" / f"{prefix}-{version}.morrowplugin")

    result = {}
    for path in paths:
        data = path.read_bytes()
        if not data or (installed / path.name).read_bytes() != data:
            raise ValueError(f"Build and installation must match for {path.name}")
        result[path.name] = data
    return result


def stage(destination, expected):
    plugins = destination / "plugins"
    plugins.mkdir()
    for name, data in expected.items():
        with (plugins / name).open("xb") as output:
            output.write(data)


def verify(destination, archive, expected):
    plugins = destination / "plugins"
    if {p.name for p in plugins.iterdir()} != set(expected):
        raise ValueError("Unexpected staged plugin list")
    with zipfile.ZipFile(archive) as preview:
        # Compress-Archive may use Windows separators. Keep duplicates visible.
        entries = [(entry.filename.replace("\\", "/"), entry) for entry in preview.infolist()]
        members = [(name, entry) for name, entry in entries
                   if name.casefold().startswith("plugins/") and not entry.is_dir()]
        if sorted(name for name, _ in members) != sorted("plugins/" + name for name in expected):
            raise ValueError("Unexpected preview ZIP plugin list")
        sums = preview.read("SHA256SUMS.txt").decode("utf-8").splitlines()
        for member, entry in members:
            name = member.removeprefix("plugins/")
            data = expected[name]
            if (plugins / name).read_bytes() != data or preview.read(entry) != data:
                raise ValueError(f"Preview bytes differ for {name}")
            digest = hashlib.sha256(data).hexdigest()
            if [line for line in sums if line.partition("  ")[2] == member] != [f"{digest}  {member}"]:
                raise ValueError(f"Invalid preview checksum for {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--check", type=Path, metavar="ZIP")
    args = parser.parse_args()
    expected = packages(Path(__file__).resolve().parents[1])
    if args.check is None:
        stage(args.destination, expected)
    else:
        verify(args.destination, args.check, expected)
        print("Verified preview plugins:", ", ".join(expected))


if __name__ == "__main__":
    main()
