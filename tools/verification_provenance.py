"""Capture verification source provenance without third-party dependencies."""
import argparse
import hashlib
import importlib.metadata
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
from datetime import datetime, timezone


def sha256(path):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def git(root, *args):
    return subprocess.run(['git', '-C', str(root), *args], check=True,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE).stdout


def strings(raw):
    return [os.fsdecode(x) for x in raw.split(b'\0') if x]


def snapshot(root):
    try:
        strictdoc = importlib.metadata.version('strictdoc')
    except importlib.metadata.PackageNotFoundError:
        strictdoc = None
    result = {'schema_version': 1, 'utc': datetime.now(timezone.utc).isoformat(),
              'python': platform.python_version(), 'strictdoc': strictdoc,
              'git_available': False, 'commit': None, 'dirty': None,
              'git_status': [], 'files': {}, 'unsupported_paths': []}
    try:
        top = Path(os.fsdecode(git(root, 'rev-parse', '--show-toplevel')).strip()).resolve()
        if top != root.resolve():
            raise ValueError('Project root must be the Git repository root.')
        status = strings(git(root, 'status', '--porcelain=v1', '-z', '--untracked-files=all', '--ignore-submodules=none'))
        names = sorted(set(strings(git(root, 'ls-files', '-z', '--cached', '--others', '--exclude-standard'))))
        try:
            commit = git(root, 'rev-parse', '--verify', 'HEAD').decode().strip()
        except subprocess.CalledProcessError:
            commit = None  # repository with no initial commit
        result.update(git_available=True, commit=commit, dirty=bool(status), git_status=status)
        for name in names:
            path = root / name
            if path.is_symlink() or (path.exists() and not path.is_file()):
                result['unsupported_paths'].append(name)
            elif path.is_file():
                result['files'][name] = sha256(path)
            else:
                result['files'][name] = None  # tracked but deleted
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        result['git_available'] = False
        result['error'] = str(exc)
    return result


def write_json(path, data):
    temporary = path.with_suffix(path.suffix + '.tmp')
    temporary.write_text(json.dumps(data, indent=2, ensure_ascii=True) + '\n', encoding='utf-8')
    temporary.replace(path)


def compare(before, after):
    if not before['git_available'] or not after['git_available']:
        return 'UNAVAILABLE', []
    a, b = before['files'], after['files']
    changed = sorted(k for k in a.keys() | b.keys() if k not in a or k not in b or a[k] != b[k])
    if changed or before['commit'] != after['commit'] or before['git_status'] != after['git_status']:
        return 'CHANGED', changed
    if before['unsupported_paths'] or after['unsupported_paths']:
        return 'INCOMPLETE', changed
    if before['dirty'] or after['dirty'] or not before['commit']:
        return 'UNCHANGED_DIRTY', changed
    return 'UNCHANGED_CLEAN', changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['start', 'finish'])
    parser.add_argument('root', type=Path)
    parser.add_argument('run', type=Path)
    args = parser.parse_args()
    root, run = args.root.resolve(), args.run.resolve()
    if args.action == 'start':
        write_json(run / 'source_before.json', snapshot(root))
        return
    before = json.loads((run / 'source_before.json').read_text(encoding='utf-8'))
    after = snapshot(root)
    write_json(run / 'source_after.json', after)
    state, changed = compare(before, after)
    artifacts = {p.relative_to(run).as_posix(): sha256(p)
                 for p in sorted(run.rglob('*')) if p.is_file()
                 and p.name != 'manifest.json'}
    write_json(run / 'manifest.json', {
        'schema_version': 1, 'run_id': run.name, 'state': 'COMPLETED',
        'source_state': state, 'changed_files': changed,
        'git_commit': before['commit'], 'git_dirty': before['dirty'],
        'requirements_sha256': artifacts['requirements.json'],
        'artifacts_sha256': artifacts,
    })
    print('Evidence source state:', state)


if __name__ == '__main__':
    main()
