"""Run the C10 query phase on a fresh Windows copy of a closed synthetic seed.

--closed-report asserts all owners have exited. As in profile_windows_startup,
checking files and journals cannot by itself prove the absence of a writer.
Set MORROW_WORKBENCH_HOST, MORROW_WORKBENCH_PACKAGE and
MORROW_WORKBENCH_SUPERVISOR to the three artifacts under test.
"""
import argparse
from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import sqlite3
import stat
import subprocess

if __package__:
    from .profile_windows_startup import closed_snapshot
else:
    from profile_windows_startup import closed_snapshot


ROOT = Path(__file__).resolve().parents[1]
TEST = 'test/native_scale_copy_test.dart'


def write(path, data):
    with path.open('x', encoding='utf-8') as stream:
        json.dump(data, stream, indent=2)


def ordinary(path, directory=False):
    info = path.lstat()
    match = stat.S_ISDIR if directory else stat.S_ISREG
    if (not match(info.st_mode) or path.absolute() != path.resolve(strict=True)
            or getattr(info, 'st_file_attributes', 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT):
        raise ValueError(f'Redirected or unexpected fixture entry: {path}')
    return info


def digest(path):
    ordinary(path)
    sha = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            sha.update(block)
    return sha.hexdigest()


def manifest(library):
    ordinary(library, directory=True)
    entries = {}
    for name in ('workbench.db', 'workbench.db.audit-key'):
        if not ordinary(library / name).st_size:
            raise ValueError(f'Empty file: {name}')
        entries[name] = digest(library / name)

    def collect(folder):
        ordinary(folder, directory=True)
        entries[folder.relative_to(library).as_posix()] = None
        for child in folder.iterdir():
            if child.is_dir():
                collect(child)
            else:
                entries[child.relative_to(library).as_posix()] = digest(child)

    collect(library / 'plugin-manager')
    return entries


def seed(report, cards):
    ordinary(report)
    data = json.loads(report.read_bytes())
    source = Path(data['library'])
    if (not 1 <= cards <= 100000 or report.name != 'scale.json'
            or not re.fullmatch(fr'morrow-c10-{cards}-[0-9a-f]+', report.parent.name)
            or source.parent != report.parent
            or not re.fullmatch(r'library-[0-9a-f]+', source.name)
            or data['schema_version'] != 1 or data['host_mode'] != 'supervised'
            or data['library_ready'] is not True or 'pending_operation' in data
            or data['requested_cards'] != cards or data['created_cards'] != cards
            or data['tasks'] != 2 * cards or 'save_ms' not in data
            or data['migrated_cards'] != data['requested_migrations']
            or data['database_bytes_final'] != closed_snapshot(source)[''][2]):
        raise ValueError('Expected a completed supervised synthetic seed')
    samples = data['queries']
    # Never resume a pending or uncertain operation. The narrow_open failure
    # is the one known pre-query failure, with no query ever dispatched.
    if not ((data['queries_passed'] is True and len(samples) == 4
             and all(row['status'] == 'ok' for row in samples))
            or (samples == [] and data.get('failed_phase') == 'narrow_open')):
        raise ValueError('Not a closed, unambiguous query boundary')
    return source


def verify_ids(db, cards):
    # This connection touches only the new copy. No SQLite open of the seed.
    uri = db.as_uri() + '?mode=ro&immutable=1'
    with closing(sqlite3.connect(uri, uri=True)) as connection:
        rows = connection.execute('SELECT id FROM cards ORDER BY id')
        for i in range(cards):
            if rows.fetchone() != (f'card-{i:06}',):
                raise ValueError('Unexpected synthetic card sequence')
        if rows.fetchone() is not None:
            raise ValueError('Extra cards')


def prepare(report, output, cards):
    source = seed(report, cards)
    ordinary(output.parent, directory=True)
    if output.is_relative_to(report.parent):
        raise ValueError('Output must be outside the original fixture')
    output.mkdir()  # Exclusive. Never reuse, clean or resume an earlier copy.
    ordinary(output, directory=True)
    ticket = secrets.token_hex(16)
    copy = output / f'query-copy-{ticket}'
    copy.mkdir()
    ordinary(copy, directory=True)
    snapshot = closed_snapshot(source)
    inputs = manifest(source)
    for name, checksum in inputs.items():
        target = copy / name
        if checksum is None:
            target.mkdir()
        else:
            with (source / name).open('rb') as src, target.open('xb') as dst:
                shutil.copyfileobj(src, dst, length=1024 * 1024)
    if manifest(copy) != inputs or closed_snapshot(source) != snapshot:
        raise ValueError('Synthetic input changed during copy')
    verify_ids(copy / 'workbench.db', cards)
    receipt = dict(ticket=ticket, cards=cards, database_bytes=snapshot[''][2],
                   report_sha256=digest(report), inputs=inputs)
    write(output / 'copy.json', receipt)
    return source, snapshot, receipt


def passes(output, receipt):
    report = output / 'scale.json'
    if not report.is_file() or not (output / 'claimed').is_file():
        return False
    result = json.loads(report.read_bytes())
    ticket, cards = receipt['ticket'], receipt['cards']
    expected = [(f'c10-{ticket}-{width}-{trial}', width, trial, hits, 'ok')
                for width, hits in [('narrow', 1), ('wide', cards)]
                for trial in ('first', 'warm')]
    observed = [(s['operation'], s['width'], s['pass'], s['hits'], s['status'])
                for s in result['queries'] if s.get('status') == 'ok']
    return (result['host_mode'] == 'supervised'
            and Path(result['library']) == output / f'query-copy-{ticket}'
            and result['copied_cards'] == cards and result['created_cards'] == 0
            and result['queries_passed'] is True and len(result['queries']) == 4
            and 'failed_phase' not in result and 'close_failure' not in result
            and observed == expected)


def run(report, output, cards, flutter):
    env = {k: v for k, v in os.environ.items() if not k.startswith('MORROW_SCALE_')}
    artifacts = {}
    for name in ('HOST', 'PACKAGE', 'SUPERVISOR'):
        key = 'MORROW_WORKBENCH_' + name
        path = Path(env[key]).resolve(strict=True)
        artifacts[name] = digest(path)
        env[key] = str(path)
    source, snapshot, receipt = prepare(report, output, cards)
    env.update(MORROW_C10_COPY_OUTPUT=str(output), MORROW_C10_COPY_CARDS=str(cards),
               MORROW_C10_COPY_TICKET=receipt['ticket'])
    command = [str(flutter), '--suppress-analytics', 'test', '--no-pub',
               '--reporter', 'expanded', '--concurrency=1', TEST]
    proof = dict(command=command, artifacts=artifacts, source_unchanged=False,
                 artifacts_unchanged=False, passed=False)
    try:
        with (output / 'flutter.log').open('xb') as log:
            code = subprocess.run(command, env=env, cwd=ROOT, stdout=log,
                                  stderr=subprocess.STDOUT, check=False).returncode
        proof['exit_code'] = code
        proof['four_queries_passed'] = code == 0 and passes(output, receipt)
    finally:
        try:
            proof['source_unchanged'] = (
                closed_snapshot(source) == snapshot and digest(report) == receipt['report_sha256']
                and manifest(source) == receipt['inputs'])
            proof['artifacts_unchanged'] = all(
                digest(Path(env['MORROW_WORKBENCH_' + name])) == sha
                for name, sha in artifacts.items())
            proof['passed'] = (proof.get('four_queries_passed', False)
                               and proof['source_unchanged'] and proof['artifacts_unchanged'])
        finally:
            write(output / 'proof.json', proof)
    print(output / 'proof.json', 'passed=', proof['passed'])
    return 0 if proof['passed'] else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--closed-report', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path, help='New folder under an existing parent')
    parser.add_argument('--cards', required=True, type=int)
    parser.add_argument('--flutter', type=Path, default=shutil.which('flutter.bat'))
    args = parser.parse_args()
    if os.name != 'nt' or not args.flutter or not args.flutter.is_file():
        parser.error('Requires Windows and flutter.bat')
    return run(args.closed_report.absolute(), args.output.absolute(),
               args.cards, args.flutter.resolve(strict=True))


if __name__ == '__main__':
    raise SystemExit(main())
