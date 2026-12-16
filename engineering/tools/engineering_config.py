"""Resolve the versioned project contract using the standard library only."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tomllib


def keys(obj, allowed, label):
    if not isinstance(obj, dict) or set(obj) - set(allowed):
        raise ValueError(f'Invalid or unknown fields in {label}')
    return obj


def text(value, label):
    if not isinstance(value, str) or not value.strip() or any(c in value for c in '\x00\r\n'):
        raise ValueError(f'{label} must be a nonempty string')
    return value


def shell_path(value):
    # MATLAB callers use double-quoted arguments to system(). Reject characters
    # that would be expanded by cmd.exe or a POSIX shell in those arguments.
    forbidden = '"%!' if os.name == 'nt' else '"$`\\'
    if any(c in str(value) for c in forbidden + '\r\n\x00'):
        raise ValueError(f'Unsupported shell characters in path: {value}')
    return str(value)


def project_path(root, value, label):
    p = Path(text(value, label))
    if p.is_absolute() or p.drive or '..' in p.parts:
        raise ValueError(f'{label} must be relative to the project root without traversal')
    result = (root / p).resolve()
    if result == root or not result.is_relative_to(root):
        raise ValueError(f'{label} must remain inside the project root')
    if result.exists() and not result.is_dir():
        raise ValueError(f'{label} must be a directory')
    return result


def overlap(a, b):
    return a.is_relative_to(b) or b.is_relative_to(a)


def check_artifacts(root, artifacts):
    # A configured output tree must never contain tracked source files. For an
    # existing Git project also require ignore coverage before creating outputs.
    if not (root / '.git').exists():
        return
    rel = artifacts.relative_to(root).as_posix()
    def git(*args):
        return subprocess.run(['git', '-C', str(root), *args], capture_output=True)
    tracked = git('ls-files', '-z', '--', rel)
    if tracked.returncode or tracked.stdout:
        raise ValueError(f'Artifact directory contains tracked files or Git check failed: {rel}')
    probe = git('check-ignore', '--quiet', '--', rel + '/.engineering-ignore-probe')
    if probe.returncode != 0:
        raise ValueError(f'Artifact directory must be ignored by Git: {rel}/')


def load_config(root, python=None):
    root = Path(root).resolve()
    if not root.is_dir():
        raise ValueError('Project root does not exist')
    config_file = root / 'engineering.toml'
    if config_file.is_symlink():
        raise ValueError('engineering.toml must not be a symlink')
    if config_file.exists():
        with config_file.open('rb') as f:
            raw = tomllib.load(f)
        keys(raw, ('schema_version','project','paths','tools'), 'configuration')
        if type(raw.get('schema_version')) is not int or raw['schema_version'] != 1:
            raise ValueError('Unsupported engineering.toml schema_version; expected 1')
    else:
        raw = {}
    project = keys(raw.get('project', {}), ('name',), 'project')
    paths = keys(raw.get('paths', {}), ('requirements','artifacts'), 'paths')
    tools = keys(raw.get('tools', {}), ('strictdoc',), 'tools')
    requirements = project_path(root, paths.get('requirements','requirements'), 'paths.requirements')
    artifacts = project_path(root, paths.get('artifacts','generated'), 'paths.artifacts')
    # Do not let generated output overlap the currently in-tree framework or VCS.
    reserved = [root / n for n in ('engineering','tools','verification','tests','.git','.venv')]
    if overlap(requirements, artifacts) or any(overlap(artifacts, p.resolve()) for p in reserved):
        raise ValueError('Artifact directory overlaps source or reserved paths')
    check_artifacts(root, artifacts)
    python = Path(python or sys.executable).absolute()  # preserve venv symlink
    strictdoc = Path(text(tools.get('strictdoc',str(python.parent / ('strictdoc.exe' if os.name=='nt' else 'strictdoc'))), 'tools.strictdoc'))
    if not strictdoc.is_absolute():
        strictdoc = root / strictdoc
    strictdoc = strictdoc.absolute()
    return {'schema_version':1, 'name':text(project.get('name',root.name),'project.name'),
            'root':shell_path(root), 'requirements':shell_path(requirements),
            'artifacts':shell_path(artifacts), 'python':shell_path(python),
            'strictdoc':shell_path(strictdoc), 'tools':shell_path(Path(__file__).resolve().parent),
            'configuration_file':shell_path(config_file) if config_file.is_file() else ''}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root',type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(load_config(args.root), ensure_ascii=True))
    except (OSError,ValueError) as exc:
        parser.exit(1,f'Engineering configuration: {exc}\n')


if __name__ == '__main__':
    main()
