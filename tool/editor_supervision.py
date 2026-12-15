"""Verify original editor supervisor lifetimes, never a business outcome or ACK."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import re
import subprocess


# The audit example uses a different Cargo feature graph from the production
# workbench. Never let it invalidate the host while pinning a UI run.
PROFILE_TARGET = Path(__file__).resolve().parents[1] / 'build/editor-profile-checker'
PROFILE_CHECK = PROFILE_TARGET / 'release/examples/verify_editor_profile.exe'


_PAIR = (('opened', 'store'), ('released', 'store'))
_WORKSPACE = (
    ('opened', 'store-a'), ('released', 'store-a'),
    ('opened', 'store-a'), ('opened', 'store-a-other'),
    ('released', 'store-a'), ('opened', 'store-a'),
    ('released', 'store-a'), ('released', 'store-a-other'),
)
_CLOSED = ('resource_reclaimed', 'tree_empty', 'child_exit', 'stdout_eof',
           'stderr_eof', 'control_reaped', 'gate_closed')


def _plan(scenario: str) -> tuple:
    if scenario == 'workspace':
        return _WORKSPACE
    if scenario in ('faults', 'ui-context', 'import-cleanup'):
        return _PAIR * 2
    if scenario in ('history', 'resume', 'reselection', 'committed-history', 'capacity', 'first-create'):
        return _PAIR
    raise ValueError('Unsupported supervised editor scenario')


def _selection_digest(directory: Path) -> str:
    # The isolated Rust checker reconstructs the generation-one self-selection
    # using the original audit identity. It never opens a database or registry.
    result = subprocess.run([str(PROFILE_CHECK), str(directory)], capture_output=True,
                            timeout=30, check=False)
    if result.returncode:
        raise ValueError('Invalid initial editor library selection')
    return _digest(result.stdout.decode('ascii').strip())


def _profile(directory: Path, selections: dict[str, str]) -> str:
    if directory.parent.is_symlink() or directory.parent.is_junction():
        raise ValueError('Redirected editor fixture root')
    directory = directory.parent.resolve(strict=True) / directory.name
    if (not directory.is_dir() or directory.is_symlink() or directory.is_junction()
            or directory.resolve(strict=True) != directory):
        raise ValueError('Missing or redirected supervised editor store')
    for name in ('active-library.lock', 'workbench.db', 'workbench.db.audit-key'):
        path = directory / name
        if not path.is_file() or path.is_symlink() or path.resolve(strict=True) != path:
            raise ValueError('Missing managed editor store input: ' + name)
    pointer = directory / 'active-library.pb.lz4'
    if (not pointer.is_file() or pointer.is_symlink() or pointer.resolve(strict=True) != pointer
            or not 44 <= pointer.stat().st_size <= 32768):
        raise ValueError('Missing or invalid library selection in a managed editor profile')
    digest = _selection_digest(directory)
    profile = _path_digest(directory)
    if selections.setdefault(profile, digest) != digest:
        raise ValueError('Editor library selection changed between clients')
    return profile


def _path_digest(directory: Path) -> str:
    # RustWorkbench.open resolves symbolic links before normalizing Win32 paths.
    path = str(directory.resolve(strict=True)).replace('\\', '/').lower()
    if path.startswith('//?/unc/'):
        path = '//' + path[8:]
    elif path.startswith('//?/'):
        path = path[4:]
    return hashlib.sha256(path.encode('utf-8')).hexdigest()


def _unique_object(pairs: list) -> dict:
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError('Duplicate field in editor supervision evidence')
    return obj


def _digest(value: object) -> str:
    if not isinstance(value, str) or not re.fullmatch('[0-9a-f]{64}', value):
        raise ValueError('Invalid supervisor identity digest')
    return value


def _positive(value: object, bits: int) -> int:
    if type(value) is not int or not 0 < value < 1 << bits:
        raise ValueError('Invalid supervisor process binding')
    return value


def _match(actual: dict, expected: dict, where: str) -> None:
    if actual.keys() != expected.keys():
        raise ValueError(f'Unexpected or missing supervision fields at {where}')
    for key, value in expected.items():
        # JSON false, 0 and 0.0 are distinct observations.
        if type(actual[key]) is not type(value) or actual[key] != value:
            raise ValueError(f'Invalid supervision {key} at {where}')


def verify_phase(content: Path, scenario: str, phase: str, pid: int,
                 artifacts: dict, previous: list[dict], *, selections: dict[str, str]) -> list[dict]:
    """Bind this stage to its original client, stores, binaries and earlier owners."""
    plan = _plan(scenario)
    if not isinstance(phase, str) or not re.fullmatch('[a-z0-9-]+', phase):
        raise ValueError('Invalid editor supervision phase')
    pins = {}
    for name in ('host', 'package', 'supervisor'):
        if not isinstance(artifacts.get(name), dict):
            raise ValueError('Missing editor artifact ' + name)
        pins[name + '_sha256'] = _digest(artifacts[name].get('sha256'))
    generations = {}
    incarnations = set()
    processes = set()

    def check(events, stage, client, profiles):
        _positive(client, 32)
        if not isinstance(events, list) or len(events) != len(plan):
            raise ValueError(f'Unexpected supervision event count at {stage}')
        active = {}
        for index, ((kind, store), entry) in enumerate(zip(plan, events), 1):
            where = f'{stage} event {index}'
            if not isinstance(entry, dict) or not isinstance(entry.get('record'), dict):
                raise ValueError(f'Missing supervision record at {where}')
            record = entry['record']
            released = kind == 'released'
            wrapper = dict(event=kind, phase=stage, pid=client, record=record)
            if released:
                wrapper.update(process_exit=0, channel_exit=0)
            _match(entry, wrapper, where)
            # Earlier stages were already bound to their directories. Replay
            # their validated in-memory events without opening another ledger.
            profile = profiles.setdefault(store, _digest(record.get('profile')))
            if released:
                identity = active.pop(profile)
            else:
                incarnation = _digest(record.get('incarnation'))
                if profile in active or incarnation in incarnations:
                    raise ValueError(f'Reused supervision owner at {where}')
                incarnations.add(incarnation)
                generations[profile] = generations.get(profile, 0) + 1
                identity = dict(profile=profile, generation=generations[profile],
                                incarnation=incarnation, recovery_history_head='', **pins)
                live = {client}
                for owner in active.values():
                    live.update((owner['supervisor_pid'], owner['child_pid']))
                for role in ('supervisor', 'child'):
                    number = _positive(record.get(role + '_pid'), 32)
                    created = _positive(record.get(role + '_creation_filetime'), 63)
                    if number in live or (number, created) in processes:
                        raise ValueError(f'Reused supervision process at {where}')
                    live.add(number)
                    processes.add((number, created))
                    identity[role + '_pid'] = number
                    identity[role + '_creation_filetime'] = created
                active[profile] = identity
            # Fresh stores have no recovery chain. Quarantine or unconfirmed
            # closure is not an alternative to the original normal release.
            expected = dict(identity, version=2, business_outcome='Unknown',
                            protocol_ack='not_applicable', business_gate_revoked=False,
                            abnormal_resource_closure_protocol=1,
                            phase='Released' if released else 'Running',
                            owner_phase='Released' if released else 'Active',
                            normal_shutdown=True if released else None,
                            child_exit_code=0 if released else None,
                            durable_proof=released)
            expected.update(dict.fromkeys(_CLOSED, released))
            _match(record, expected, where)

    for prior in previous:
        events = prior.get('supervision')
        if not isinstance(events, list) or not events or not isinstance(events[0], dict):
            raise ValueError('Missing previous supervision evidence')
        check(events, prior.get('phase', events[0].get('phase')),
              prior.get('window', {}).get('pid', events[0].get('pid')), {})

    profiles = {name: _profile(content / name, selections) for name in {store for _, store in plan}}
    path = content / f'supervision-{phase}.jsonl'
    if not path.is_file() or path.is_symlink():
        raise ValueError('Missing original editor supervision evidence')
    events = []
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            if len(events) == len(plan):
                raise ValueError(f'Extra supervision event at {phase}')
            events.append(json.loads(line, object_pairs_hook=_unique_object))
    check(events, phase, pid, profiles)
    return events
