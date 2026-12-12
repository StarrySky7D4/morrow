"""Read-only input checks for the opt-in 3bcf02dc Wasmi channel qualification."""
import hashlib
import io
import os
from pathlib import Path
import stat
import subprocess

import plugin_sdk_lock as sdk_lock


# d90a247b's four source locks remain unchanged in this SDK tree. Only the
# expendable working copies may receive the independently reviewed new lock.
TREE = "3bcf02dcbb01316fd108ad4cf96f1cffadce421e"
ORIGINAL = "4617e230c29e41fc4fbf3ff91c26a27dc330dfb7c6a7b45c4bf993f9d4a76737"
REFRESHED = "e28c93daea97cd8b9d3b708c1f6b86a844b48a643804c5f433ce5f998ea810a2"
MODES = ("bounded-reusable-001", "bounded-oneshot-001",
         "standard-reusable-002", "standard-oneshot-002")
LOCKS = tuple(f"sdk/fixtures/rust-channel-{mode}/sdk.lock.toml" for mode in MODES)
CHANGED = frozenset({
    "rust/src/channel.rs",  # b1b46ea0: Wasm payload word and tail comparison
    "cpp/include/morrow_plugin_codec.hpp",  # b1929ed1: Windows max macro
    # 05bff737 and 338a9806: native descriptor alignment and prefix checks
    "rust/src/channel_ffi.rs", "rust/src/descriptor_prefix.rs", "rust/src/ffi.rs",
    "rust/src/io_ffi.rs", "rust/src/service_ffi.rs",
    # Replace and Rename (504fd0fe / 1751a29c), including the C++ header fix
    # and the earlier 0045c7f9 Rust module reordering.
    "c/include/morrow_plugin_mutation.h", "cpp/include/morrow_plugin_mutation.hpp",
    "rust/build.rs", "rust/contracts/mutation.capnp", "rust/src/lib.rs",
    "rust/src/mutation.rs", "rust/src/mutation_ffi.rs",
})
ADDED = frozenset({"rust/contracts/mutation_rename.capnp"})
# Keep the codec and the original 11-call / ACK3 and historical assertions fixed.
HOST_PINS = {
    "core/src/channel.rs": "6f0900d6cfebcdbbaa947a82191483d1fe508ea0e035300223734eadcc378284",
    "plugin_runtime/tests/channel_word_equality_sdk.rs":
        "95711158179e9466a5d0f5837ce2dc719f52357825d519b95d46a67c40725cbd",
    "plugin_runtime/tests/channel_bounded_sdk.rs":
        "a1c3db86c942745fa4f40c106084218dffe5823e7a7f1d7d6c16d6b3bd696bc1",
}
METHODS = frozenset({
    "reusable_small_frames_bytes_and_events_preserve_owned_responses_and_join",
    "reusable_full_64kib_boundary_bytes_and_events_ack_original_frame_and_join",
    "reusable_repeated_full_64kib_frames_bytes_and_events_keep_default_limits",
    "reusable_four_full_frames_preserve_original_limits_fault_revoke_and_actual_join",
    "matched_fresh_oneshot_control_records_real_outcomes_without_claiming_old_case_failed",
    "standard_five_original_32kib_byte_frames_use_all_sixteen_calls_and_join",
    "standard_five_original_32kib_event_frames_persist_exact_acks_and_join",
    "matched_fresh_standard_oneshot_control_records_original_five_frame_outcomes",
})


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git(repo, *args, data=None):
    return subprocess.check_output(
        ["git", "--no-replace-objects", *args], cwd=repo, input=data,
        env={**os.environ, "GIT_NO_LAZY_FETCH": "1"},
    )


def reviewed_blobs(repo, tree):
    require(tree == TREE, "Unreviewed SDK tree")
    require(git(repo, "rev-parse", "--verify", "HEAD:sdk").strip() == TREE.encode(),
            "HEAD does not contain the reviewed SDK tree")
    entries, index = [], []
    for record in git(repo, "ls-tree", "-rz", TREE).split(b"\0"):
        if not record:
            continue
        meta, name = record.split(b"\t", 1)
        mode, kind, oid = meta.split()
        require(kind == b"blob" and mode in (b"100644", b"100755"), "Non-file SDK entry")
        index.append(mode + b" " + oid + b" 0\tsdk/" + name)
        entries.append(("sdk/" + name.decode("utf-8"), oid))
    staged = git(repo, "ls-files", "--stage", "-z", "--", "sdk").split(b"\0")
    require(len(entries) == 348 and sorted(staged) == sorted([*index, b""]),
            "SDK index differs from the reviewed tree")
    requests = b"".join(oid + b"\n" for _, oid in entries)
    stream = io.BytesIO(git(repo, "cat-file", "--batch", data=requests))
    files = {}
    for name, oid in entries:
        header = stream.readline().split()
        require(len(header) == 3 and header[:2] == [oid, b"blob"], "Missing SDK blob: " + name)
        size = int(header[2])
        data = stream.read(size)
        require(len(data) == size and stream.read(1) == b"\n", "Truncated SDK blob: " + name)
        files[name] = data
    require(len(files) == 348 and not stream.read(1), "Unexpected SDK blob inventory")
    return files


def plain(path, *, directory=False):
    info = path.lstat()
    reparse = getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
    expected = stat.S_ISDIR if directory else stat.S_ISREG
    require(not reparse and expected(info.st_mode), "Unsafe SDK input: " + str(path))
    return info


def check_files(root, files, *, copy=False, before_build=True):
    """Match all input bytes, including non-lock inputs such as artifact pins."""
    plain(root, directory=True)
    plain(root / "sdk", directory=True)
    # The copy starts empty except for sdk/. Only these four projects have
    # generated trees. An added Cargo config elsewhere can change later packs
    # even if every pinned source file is still byte-for-byte identical.
    outputs = set()
    if copy:
        require({p.name for p in root.iterdir()} == {"sdk"}, "Extra SDK copy inputs")
        if not before_build:
            outputs = {f"{Path(lock).parent.as_posix()}/{folder}"
                       for lock in LOCKS for folder in ("build", "dist")}
    actual = set()
    pending = [root / "sdk"]
    while pending:
        for path in pending.pop().iterdir():
            relative = path.relative_to(root).as_posix()
            if path.is_dir():
                plain(path, directory=True)
                if relative not in outputs:
                    pending.append(path)
            else:
                plain(path)
                actual.add(relative)
    require(actual == files.keys(), "Extra or missing SDK files")
    for name, expected in files.items():
        path = root / name
        require(path.resolve(strict=True) == path, "Redirected SDK path: " + name)
        info = plain(path)
        require(not copy or info.st_nlink == 1, "Shared SDK copy: " + name)
        require(info.st_size == len(expected) and path.read_bytes() == expected,
                "SDK byte mismatch: " + name)


def check_host(repo, files):
    contracts = {}
    for name, data in files.items():
        if name.startswith("sdk/rust/contracts/") and name.endswith((".capnp", ".proto")):
            relative = "core/schemas/" + Path(name).name
            path = repo / relative
            plain(path)
            require(path.resolve(strict=True) == path and path.read_bytes() == data,
                    "Core contract mismatch: " + relative)
            contracts[relative] = sha(data)
    require(len(contracts) == 11, "Unexpected SDK contracts")
    for name, digest in HOST_PINS.items():
        path = repo / name
        plain(path)
        require(path.resolve(strict=True) == path and sha(path.read_bytes()) == digest,
                "Unreviewed channel codec or harness: " + name)
    return contracts


def check_delta(prior, current):
    changed = {k for k in prior.keys() & current.keys() if prior[k] != current[k]}
    require(len(prior) == 62 and current.keys() - prior.keys() == ADDED
            and not prior.keys() - current.keys() and changed == CHANGED,
            "Unexpected SDK lock delta")


def check_methods(methods):
    require(len(methods) == len(METHODS) and set(methods) == METHODS,
            "Unexpected channel method inventory")


class ReviewedSdk:
    """The runner owns creation and mutation of the disposable copy only."""

    def __init__(self, repo, tree, modes):
        require(tuple(modes) == MODES, "Unexpected channel fixtures")
        self.repo = repo
        self.files = reviewed_blobs(repo, tree)
        self.commit = git(repo, "rev-parse", "--verify", "HEAD").decode("ascii").strip()
        check_files(repo, self.files)
        contracts = check_host(repo, self.files)
        current = sdk_lock.inventory(repo / "sdk")
        refreshed = sdk_lock.encode(current)
        require(sha(refreshed) == REFRESHED, "Unreviewed generated SDK lock")
        self.locks = []
        self.refreshed_files = self.files.copy()
        for name in LOCKS:
            prior = self.files[name]
            require(sha(prior) == ORIGINAL, "Unreviewed original lock: " + name)
            check_delta(sdk_lock.parse(prior), current)
            self.refreshed_files[name] = refreshed
            self.locks.append(dict(path=name, original_lock_sha256=ORIGINAL,
                                   copied_lock_sha256=REFRESHED,
                                   reviewed_source_changes=sorted(CHANGED),
                                   reviewed_source_additions=sorted(ADDED)))
        self.binding = dict(commit=self.commit, sdk_tree=TREE, sdk_files=len(self.files),
                            host_sha256=HOST_PINS, core_contract_sha256=contracts,
                            original_lock_files=62, copied_lock_files=len(current),
                            methods=sorted(METHODS))

    def check_copy(self, root, *, refreshed, before_build=True):
        require(root.resolve(strict=True) == root and not root.is_relative_to(self.repo)
                and not self.repo.is_relative_to(root), "SDK copy must be independent")
        check_files(root, self.refreshed_files if refreshed else self.files,
                    copy=True, before_build=before_build)

    def recheck(self, root):
        require(git(self.repo, "rev-parse", "--verify", "HEAD").strip() == self.commit.encode(),
                "Channel qualification HEAD changed")
        check_files(self.repo, self.files)
        check_host(self.repo, self.files)
        self.check_copy(root, refreshed=True, before_build=False)
