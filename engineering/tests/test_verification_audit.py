"""Run: python -m unittest discover -s tests -p test_verification_audit.py"""
import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import verification_audit as va
import verification_provenance as vp


def node(uid, kind, target=None, role=None, **fields):
    n = {'UID': uid, '_NODE_TYPE': kind, **fields}
    if target:
        n['RELATIONS'] = [{'TYPE': 'Parent', 'ROLE': role, 'VALUE': target}]
    return n


def sample():
    return {'DOCUMENTS': [{'NODES': [
        node('SYS', 'REQUIREMENT'),
        node('REQ', 'REQUIREMENT', 'SYS', 'Derives'),
        node('C1', 'CRITERION', 'REQ', 'Verifies', LIMIT='6'),
        node('T1', 'TEST_CASE', 'C1', 'Evaluates'),
        node('REQ2', 'REQUIREMENT'),
        node('C2', 'CRITERION', 'REQ2', 'Verifies'),
        node('T2', 'TEST_CASE', 'C2', 'Evaluates'),
    ]}]}


class AuditTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.run = self.root / 'run'
        self.run.mkdir()
        self.current = self.root / 'current.json'
        self.raw = sample()
        self.state = {'git_available': True, 'commit': 'abc', 'dirty': False,
                      'git_status': [], 'files': {'model.slx': 'hash'},
                      'unsupported_paths': [], 'python': '3.12', 'strictdoc': '1.0'}
        for name in ('source_before.json', 'source_after.json'):
            vp.write_json(self.run / name, self.state)
        vp.write_json(self.run / 'requirements.json', self.raw)
        vp.write_json(self.current, self.raw)
        for name in ('environment.mat', 'campaign.mat', 'test_evidence.csv'):
            (self.run / name).write_bytes(b'evidence')
        self.finalize()

    def finalize(self):
        hashes = {p.name: vp.sha256(p) for p in self.run.iterdir() if p.name != 'manifest.json'}
        before = va.read_json(self.run / 'source_before.json')
        after = va.read_json(self.run / 'source_after.json')
        vp.write_json(self.run / 'manifest.json', {
            'schema_version': 1, 'state': 'COMPLETED', 'run_id': self.run.name,
            'source_state': vp.compare(before, after)[0], 'git_commit': before['commit'],
            'git_dirty': before['dirty'], 'requirements_sha256': hashes['requirements.json'],
            'artifacts_sha256': hashes})

    def audit(self, **kwargs):
        with patch.object(va, 'snapshot', return_value=self.state):
            return va.audit(self.root, self.run, self.current, **kwargs)

    def test_current(self):
        self.assertEqual(self.audit()['status'], 'CURRENT')

    def test_commit_only(self):
        self.state['commit'] = 'def'
        result = self.audit()
        self.assertEqual(result['status'], 'CURRENT')
        self.assertFalse(result['commit_matches'])

    def test_source_change(self):
        self.state['files']['model.slx'] = 'new'
        result = self.audit()
        self.assertEqual(result['status'], 'STALE')
        self.assertEqual(result['changed_files'], ['model.slx'])

    def test_environment_change(self):
        self.state['strictdoc'] = '2.0'
        self.assertEqual(self.audit()['tool_changes'], ['strictdoc'])
        self.assertEqual(self.audit()['status'], 'STALE')

    def test_missing_manifest(self):
        (self.run / 'manifest.json').unlink()
        self.assertEqual(self.audit()['status'], 'INCOMPLETE')

    def test_tampering(self):
        (self.run / 'campaign.mat').write_bytes(b'changed')
        self.assertEqual(self.audit()['status'], 'INVALID')

    def test_missing_artifact(self):
        (self.run / 'environment.mat').unlink()
        self.assertEqual(self.audit()['integrity'], 'FAIL')

    def test_extra_artifact(self):
        (self.run / 'extra').write_text('unexpected')
        self.assertEqual(self.audit()['status'], 'INVALID')

    def test_unstable_original(self):
        after = copy.deepcopy(self.state)
        after['files']['model.slx'] = 'changed'
        vp.write_json(self.run / 'source_after.json', after)
        self.finalize()
        self.assertEqual(self.audit()['status'], 'UNDETERMINED')

    def test_unknown_current(self):
        self.state['git_available'] = False
        self.assertEqual(self.audit()['status'], 'UNDETERMINED')

    def test_change_during_export(self):
        pre = self.root / 'pre.json'
        before = copy.deepcopy(self.state)
        before['files']['model.slx'] = 'changed'
        vp.write_json(pre, before)
        self.assertIsNone(self.audit(before_export=pre)['impact'])
        self.assertEqual(self.audit(before_export=pre)['status'], 'UNDETERMINED')

    def test_criterion_change(self):
        self.raw['DOCUMENTS'][0]['NODES'][2]['LIMIT'] = '5'
        vp.write_json(self.current, self.raw)
        result = self.audit()
        self.assertEqual(result['status'], 'STALE')
        self.assertEqual(result['impact']['candidate_tests'], ['T1'])
        self.assertEqual(result['impact']['related_requirements'], ['REQ', 'SYS'])

    def test_adapter_change(self):
        self.raw['DOCUMENTS'][0]['NODES'][3]['ADAPTER'] = 'configure_external_model'
        vp.write_json(self.current, self.raw)
        result = self.audit()
        self.assertEqual(result['status'], 'STALE')
        self.assertEqual(result['impact']['candidate_tests'], ['T1'])
        self.assertEqual(result['impact']['modified_nodes'], ['T1'])

    def test_parent_change(self):
        self.raw['DOCUMENTS'][0]['NODES'][0]['STATEMENT'] = 'changed'
        vp.write_json(self.current, self.raw)
        self.assertEqual(self.audit()['impact']['candidate_tests'], ['T1'])

    def test_removed_criterion(self):
        old = va.nodes_from_export(self.raw)
        del self.raw['DOCUMENTS'][0]['NODES'][2]
        new = va.nodes_from_export(self.raw)
        self.assertEqual(va.impact(old, new)['candidate_tests'], ['T1'])

    def test_reorder_ignored(self):
        self.raw['DOCUMENTS'][0]['NODES'].reverse()
        self.raw['DOCUMENTS'][0]['NODES'][0]['_TOC'] = '42'
        vp.write_json(self.current, self.raw)
        self.assertEqual(self.audit()['status'], 'CURRENT')

    def test_duplicate_uid(self):
        self.raw['DOCUMENTS'][0]['NODES'].append(self.raw['DOCUMENTS'][0]['NODES'][0])
        vp.write_json(self.current, self.raw)
        self.assertEqual(self.audit()['status'], 'UNDETERMINED')

    def test_design_declaration_change(self):
        raw = sample()
        raw['DOCUMENTS'][0]['NODES'].append(node('DE1', 'DESIGN_ELEMENT', 'REQ', 'AllocatedFrom', ARTIFACT='old.slx'))
        old = va.nodes_from_export(raw)
        raw['DOCUMENTS'][0]['NODES'][-1]['ARTIFACT'] = 'new.slx'
        new = va.nodes_from_export(raw)
        result = va.impact(old, new)
        self.assertEqual(result['modified_nodes'], ['DE1'])
        self.assertEqual(result['candidate_tests'], ['T1'])

    def test_design_allocation_removed(self):
        raw = sample()
        raw['DOCUMENTS'][0]['NODES'].append(node('DE1', 'DESIGN_ELEMENT', 'REQ', 'AllocatedFrom'))
        old = va.nodes_from_export(raw)
        del raw['DOCUMENTS'][0]['NODES'][-1]['RELATIONS']
        result = va.impact(old, va.nodes_from_export(raw))
        self.assertEqual(result['candidate_tests'], ['T1'])

    def test_design_added(self):
        raw = sample()
        old = va.nodes_from_export(raw)
        raw['DOCUMENTS'][0]['NODES'].append(node('DE1', 'DESIGN_ELEMENT', 'REQ', 'AllocatedFrom'))
        result = va.impact(old, va.nodes_from_export(raw))
        self.assertEqual(result['added_nodes'], ['DE1'])
        self.assertEqual(result['candidate_tests'], ['T1'])

    def test_path_escape(self):
        manifest = va.read_json(self.run / 'manifest.json')
        manifest['artifacts_sha256']['../current.json'] = vp.sha256(self.current)
        vp.write_json(self.run / 'manifest.json', manifest)
        self.assertEqual(self.audit()['status'], 'INVALID')


if __name__ == '__main__':
    unittest.main()
