"""Read-only evidence audit and conservative requirements impact analysis."""
import argparse
import json
from pathlib import Path, PurePosixPath
from verification_provenance import snapshot, sha256, write_json

TYPES = {'REQUIREMENT', 'CRITERION', 'TEST_CASE', 'DESIGN_ELEMENT'}
ROLES = {'Derives', 'Verifies', 'Evaluates', 'AllocatedFrom'}


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def artifact_path(run, name):
    parts = PurePosixPath(name)
    if (not name or '\\' in name or ':' in name or parts.is_absolute()
            or '..' in parts.parts or parts.as_posix() != name):
        raise ValueError(f'Invalid artifact path: {name}')
    path = run.joinpath(*parts.parts)
    if any(p.is_symlink() for p in (path, *path.parents) if p != run.parent):
        raise ValueError(f'Symbolic link in artifact path: {name}')
    if not path.resolve().is_relative_to(run.resolve()):
        raise ValueError(f'Artifact escapes evidence directory: {name}')
    return path


def verify_integrity(run, manifest):
    if manifest.get('schema_version') != 1 or manifest.get('state') != 'COMPLETED':
        raise ValueError('Unsupported or incomplete manifest')
    if manifest.get('run_id') != run.name:
        raise ValueError('Run ID mismatch')
    hashes = manifest['artifacts_sha256']
    required = {'source_before.json', 'source_after.json', 'requirements.json',
                'environment.mat', 'campaign.mat', 'test_evidence.csv'}
    if not required <= hashes.keys():
        raise ValueError('Manifest missing required evidence files')
    if manifest.get('requirements_sha256') != hashes['requirements.json']:
        raise ValueError('Requirements hash mismatch in manifest')
    errors = []
    for name, digest in hashes.items():
        path = artifact_path(run, name)
        if not path.is_file():
            errors.append(f'Missing artifact: {name}')
        elif sha256(path) != digest:
            errors.append(f'Hash mismatch: {name}')
    actual = {p.relative_to(run).as_posix() for p in run.rglob('*')
              if p.is_file() and p.name != 'manifest.json'}
    errors.extend(f'Unlisted artifact: {name}' for name in sorted(actual - hashes.keys()))
    return errors


def nodes_from_export(raw):
    nodes = {}

    def visit(items):
        for node in items:
            kind = node.get('_NODE_TYPE')
            if kind in TYPES:
                uid = node['UID']
                if not uid or uid in nodes:
                    raise ValueError(f'Empty or duplicate UID: {uid}')
                fields = {k: v for k, v in node.items()
                          if not k.startswith('_') and k != 'NODES'}
                # Relation order and TOC position do not affect semantics.
                if 'RELATIONS' in fields:
                    fields['RELATIONS'] = sorted(fields['RELATIONS'],
                                                 key=lambda x: json.dumps(x, sort_keys=True))
                fields['kind'] = kind
                nodes[uid] = fields
            visit(node.get('NODES', []))

    for document in raw['DOCUMENTS']:
        visit(document.get('NODES', []))
    return nodes


def impact(old, new):
    added = set(new) - set(old)
    removed = set(old) - set(new)
    modified = {uid for uid in old.keys() & new.keys() if old[uid] != new[uid]}
    seeds = added | removed | modified
    children = {}
    parents = {}
    for graph in (old, new):
        for uid, node in graph.items():
            for rel in node.get('RELATIONS', []):
                if rel.get('TYPE') == 'Parent' and rel.get('ROLE') in ROLES:
                    target = rel['VALUE']
                    children.setdefault(target, set()).add(uid)
                    parents.setdefault(uid, set()).add(target)

    def closure(seeds, edges):
        seen = set(seeds)
        pending = list(seeds)
        while pending:
            for uid in edges.get(pending.pop(), ()):
                if uid not in seen:
                    seen.add(uid)
                    pending.append(uid)
        return seen

    # A changed design declaration can affect the requirements allocated to it.
    # Use both graphs to include removed allocations. Do not treat this as
    # a complete model dependency analysis or authorize evidence reuse.
    allocation_targets = set()
    for graph in (old, new):
        for uid in seeds:
            node = graph.get(uid, {})
            if node.get('kind') == 'DESIGN_ELEMENT':
                allocation_targets.update(rel['VALUE'] for rel in node.get('RELATIONS', [])
                                          if rel.get('TYPE') == 'Parent'
                                          and rel.get('ROLE') == 'AllocatedFrom')
    affected = closure(seeds | allocation_targets, children)
    related = closure(affected, parents)
    return {'added_nodes': sorted(added), 'removed_nodes': sorted(removed),
            'modified_nodes': sorted(modified), 'affected_nodes': sorted(affected),
            'candidate_tests': sorted(uid for uid in affected if uid in new and new[uid]['kind'] == 'TEST_CASE'),
            'removed_tests': sorted(uid for uid in removed if old[uid]['kind'] == 'TEST_CASE'),
            'related_requirements': sorted(uid for uid in related
                                           if any(uid in graph and graph[uid]['kind'] == 'REQUIREMENT'
                                                  for graph in (old, new))),
            'all_current_tests': sorted(uid for uid, node in new.items() if node['kind'] == 'TEST_CASE')}


def audit(root, run, current_export=None, before_export=None):
    result = {'schema_version': 1, 'run_id': run.name, 'status': 'UNDETERMINED',
              'integrity': 'NOT_CHECKED', 'reasons': [], 'changed_files': [],
              'tool_changes': [], 'impact': None, 'commit_matches': None,
              'original_commit': None, 'current_commit': None,
              'original_source_state': None}
    if not (run / 'manifest.json').is_file():
        result.update(status='INCOMPLETE', reasons=['No final manifest'])
        return result
    try:
        manifest = read_json(run / 'manifest.json')
        errors = verify_integrity(run, manifest)
        if errors:
            raise ValueError('; '.join(errors))
        original = read_json(run / 'source_before.json')
        after = read_json(run / 'source_after.json')
        from verification_provenance import compare
        original_state, _ = compare(original, after)
        if (original_state != manifest['source_state'] or
                original['commit'] != manifest['git_commit'] or
                original['dirty'] != manifest['git_dirty']):
            raise ValueError('Source provenance inconsistent with manifest')
        old = nodes_from_export(read_json(run / 'requirements.json'))
        profile = None
        if 'execution_profile.json' in manifest['artifacts_sha256']:
            profile = read_json(run / 'execution_profile.json')
            mode = profile.get('mode')
            if (profile.get('schema_version') != 1 or mode not in ('normal','accelerator','rapid-accelerator')
                    or profile.get('qualified') is not False or profile.get('fast_restart') != 'off'
                    or profile.get('rapid_up_to_date_check') != ('on' if mode == 'rapid-accelerator' else 'not_applicable')):
                raise ValueError('Invalid or unsupported execution profile metadata')
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        result.update(status='INVALID', integrity='FAIL', reasons=[str(exc)])
        return result
    result['integrity'] = 'PASS'
    if profile is not None:
        result['execution_profile'] = profile
        result['reasons'].append('Explicit simulation profile not qualified; evidence reuse blocked')
        result['original_source_state'] = original_state
        result['original_commit'] = original['commit']
        return result
    current = snapshot(root)
    result.update(original_commit=original['commit'], current_commit=current['commit'],
                  original_source_state=original_state)
    if original['git_available'] and current['git_available']:
        result['commit_matches'] = original['commit'] == current['commit']
        a, b = original['files'], current['files']
        result['changed_files'] = sorted(k for k in a.keys() | b.keys()
                                         if k not in a or k not in b or a[k] != b[k])
    if current_export is not None:
        try:
            if before_export is not None:
                pre = read_json(before_export)
                state, _ = compare(pre, current)
                if state not in ('UNCHANGED_CLEAN', 'UNCHANGED_DIRTY'):
                    raise ValueError('Sources changed or could not be captured during audit export')
            result['impact'] = impact(old, nodes_from_export(read_json(current_export)))
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
            result['reasons'].append(f'Impact unavailable: {exc}')
    else:
        result['reasons'].append('Current requirements export unavailable')
    if (original_state not in ('UNCHANGED_CLEAN', 'UNCHANGED_DIRTY') or
            any(original.get(k) != after.get(k) for k in ('python', 'strictdoc'))):
        result['reasons'].append('Original run lacks stable source provenance')
        return result
    if not current['git_available'] or current['unsupported_paths']:
        result['reasons'].append('Current source provenance unavailable or incomplete')
        return result
    result['tool_changes'] = [key for key in ('python', 'strictdoc')
                              if original.get(key) != current.get(key)]
    if result['changed_files'] or result['tool_changes']:
        result['status'] = 'STALE'
        result['reasons'].append('Source content or tool versions changed')
    elif not original.get('strictdoc') or not current.get('strictdoc'):
        result['reasons'].append('StrictDoc version unavailable')
    elif result['impact'] is None:
        result['reasons'].append('Current requirements identity not confirmed')
    elif any(result['impact'][key] for key in ('added_nodes', 'removed_nodes', 'modified_nodes')):
        result['status'] = 'STALE'
        result['reasons'].append('Requirements semantics changed')
    else:
        result['status'] = 'CURRENT'
        if not result['commit_matches']:
            result['reasons'].append('Different Git commit; tracked/nonignored file contents match')
        if original['dirty'] or current['dirty']:
            result['reasons'].append('Local changes present; not a clean formal baseline')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path)
    parser.add_argument('run', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--current-export', type=Path)
    parser.add_argument('--before-export', type=Path)
    args = parser.parse_args()
    run = args.run.resolve()
    if args.output.resolve().is_relative_to(run):
        parser.error('Audit output must be outside original evidence directory')
    result = audit(args.root.resolve(), run, args.current_export, args.before_export)
    write_json(args.output, result)
    print('Source evidence status:', result['status'])


if __name__ == '__main__':
    main()
