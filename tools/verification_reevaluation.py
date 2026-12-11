"""Guard and archive a counterfactual criterion evaluation, not a simulation run."""
import argparse
import copy
import csv
from pathlib import Path
import re
from verification_audit import read_json, verify_integrity, nodes_from_export
from verification_provenance import snapshot, compare, sha256, write_json


def check_changes(old, new, changed_files, allow_statement=False):
    """Only permit numeric limits/operators and explicitly reviewed requirement text.

    Compare complete exports after masking only the allowed fields, not just
    recognized semantic nodes (which omit document/grammar metadata).
    """
    for name in changed_files:
        if not (name.startswith('requirements/') and name.endswith('.sdoc')):
            raise ValueError(f'Non-document source changed: {name}')
    a, b = nodes_from_export(old), nodes_from_export(new)
    if a.keys() != b.keys():
        raise ValueError('Nodes added or removed; run simulations again')
    changes = []
    parents = set()
    for uid in a:
        if a[uid].get('kind') != 'CRITERION':
            continue
        for key in ('LIMIT', 'OPERATOR'):
            if a[uid].get(key) != b[uid].get(key):
                changes.append({'id': uid, 'field': key, 'old': a[uid].get(key), 'new': b[uid].get(key)})
                parents.update(r['VALUE'] for r in a[uid].get('RELATIONS', [])
                               if r.get('TYPE') == 'Parent' and r.get('ROLE') == 'Verifies')
    allowed = {(c['id'], c['field']) for c in changes}
    for uid in parents:
        if a.get(uid, {}).get('kind') == 'REQUIREMENT' and a[uid].get('STATEMENT') != b[uid].get('STATEMENT'):
            if not allow_statement:
                raise ValueError(f'Requirement text changed: {uid}; explicit scope review required')
            changes.append({'id': uid, 'field': 'STATEMENT', 'old': a[uid].get('STATEMENT'),
                            'new': b[uid].get('STATEMENT')})
            allowed.add((uid, 'STATEMENT'))

    def masked(raw):
        raw = copy.deepcopy(raw)
        def visit(nodes):
            for n in nodes:
                for key in ('LIMIT', 'OPERATOR', 'STATEMENT'):
                    if (n.get('UID'), key) in allowed:
                        if key not in n:
                            raise ValueError('Missing field in changed node')
                        n[key] = '__REEVALUATION_MASK__'
                visit(n.get('NODES', []))
        for doc in raw['DOCUMENTS']:
            visit(doc.get('NODES', []))
        return raw
    if masked(old) != masked(new):
        raise ValueError('Other specification content changed; run simulations again')
    if not changes and changed_files:
        raise ValueError('Source document change not explained by acceptance field changes')
    return changes


def check_source_state(audit, original, current, audit_start):
    if (audit.get('integrity') != 'PASS' or audit.get('status') not in ('CURRENT', 'STALE')
            or audit.get('matlab_environment') != 'MATCH' or audit.get('tool_changes')
            or audit.get('original_source_state') not in ('UNCHANGED_CLEAN', 'UNCHANGED_DIRTY')
            or not isinstance(audit.get('impact'), dict)):
        raise ValueError('Historical evidence or audit is unsuitable for reevaluation')
    if compare(audit_start, current)[0] not in ('UNCHANGED_CLEAN', 'UNCHANGED_DIRTY'):
        raise ValueError('Source changed since audit')
    if any(not current.get(k) or current.get(k) != original.get(k) or current.get(k) != audit_start.get(k)
           for k in ('python', 'strictdoc')):
        raise ValueError('Tool version changed or unavailable')
    a, b = original['files'], current['files']
    changed = sorted(k for k in a.keys() | b.keys() if k not in a or k not in b or a[k] != b[k])
    if changed != sorted(audit['changed_files']):
        raise ValueError('Source delta differs from audit')
    if any(not a.get(k) or not b.get(k) for k in changed):
        raise ValueError('Source file added or removed')
    return changed


def check_test_files(run, manifest):
    with (run / 'test_evidence.csv').open(encoding='utf-8-sig', newline='') as stream:
        rows = list(csv.DictReader(stream))
    ids, files = set(), set()
    for row in rows:
        uid, name = row['test_id'], row['evidence_file']
        if (not uid or uid in ids or name in files or not re.fullmatch(r'tests/test_\d{4,}\.mat', name)
                or name not in manifest['artifacts_sha256']):
            raise ValueError('Invalid or unmanifested test evidence reference')
        ids.add(uid)
        files.add(name)
    if not rows:
        raise ValueError('No historical test evidence')


def prepare(root, run, out, allow_statement):
    manifest = read_json(run / 'manifest.json')
    errors = verify_integrity(run, manifest)
    if errors:
        raise ValueError('; '.join(errors))
    original = read_json(run / 'source_before.json')
    current = snapshot(root)
    audit = read_json(out / 'audit.json')
    if Path(audit['run_folder']).resolve() != run:
        raise ValueError('Audit does not reference selected run')
    changed = check_source_state(audit, original, current, read_json(out / 'audit_source_before.json'))
    changes = check_changes(read_json(run / 'requirements.json'), read_json(out / 'requirements.json'),
                            changed, allow_statement)
    check_test_files(run, manifest)
    write_json(out / 'source_before.json', current)
    write_json(out / 'reevaluation_policy.json', {
        'kind': 'ACCEPTANCE_REEVALUATION_PREVIEW', 'formal_evidence': False,
        'source_run': str(run), 'source_manifest_sha256': sha256(run / 'manifest.json'),
        'requirements_sha256': sha256(out / 'requirements.json'),
        'audit_sha256': sha256(out / 'audit.json'),
        'statement_scope_review_acknowledged': allow_statement,
        'changes': changes, 'changed_files': changed,
    })


def finish(root, run, out):
    policy = read_json(out / 'reevaluation_policy.json')
    before = read_json(out / 'source_before.json')
    current = snapshot(root)
    if (compare(before, current)[0] not in ('UNCHANGED_CLEAN', 'UNCHANGED_DIRTY')
            or any(before.get(k) != current.get(k) for k in ('python', 'strictdoc'))):
        raise ValueError('Configuration changed during reevaluation')
    if (Path(policy['source_run']).resolve() != run
            or sha256(run / 'manifest.json') != policy['source_manifest_sha256']
            or sha256(out / 'requirements.json') != policy['requirements_sha256']
            or sha256(out / 'audit.json') != policy['audit_sha256']):
        raise ValueError('Evidence or audit identity changed during reevaluation')
    errors = verify_integrity(run, read_json(run / 'manifest.json'))
    if errors:
        raise ValueError('; '.join(errors))
    write_json(out / 'source_after.json', current)
    write_json(out / 'preview_manifest.json', {
        'schema_version': 1, 'state': 'COMPLETED', **policy,
        'artifacts_sha256': {p.relative_to(out).as_posix(): sha256(p)
                             for p in sorted(out.rglob('*')) if p.is_file()
                             and p.name != 'preview_manifest.json'},
    })


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('action', choices=['prepare', 'finish'])
    p.add_argument('root', type=Path)
    p.add_argument('run', type=Path)
    p.add_argument('out', type=Path)
    p.add_argument('--allow-statement-review', action='store_true')
    args = p.parse_args()
    root, run, out = (x.resolve() for x in (args.root, args.run, args.out))
    if out.is_relative_to(run) or run.is_relative_to(out):
        p.error('Preview must be separate from the historical evidence')
    try:
        if args.action == 'prepare':
            prepare(root, run, out, args.allow_statement_review)
        else:
            finish(root, run, out)
    except (ValueError, KeyError, OSError, TypeError) as exc:
        p.exit(1, f'Reevaluation blocked: {exc}\n')


if __name__ == '__main__':
    main()
