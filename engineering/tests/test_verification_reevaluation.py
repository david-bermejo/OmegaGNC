"""Tests for strict acceptance-only reevaluation and preview integrity."""
import copy
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import verification_reevaluation as vr
from verification_provenance import write_json, sha256

DOC = 'requirements/control/ControlRequirements.sdoc'


def sample():
    return {'DOCUMENTS': [{'TITLE': 'Control', 'GRAMMAR': {'version': 1}, 'NODES': [
        {'_NODE_TYPE': 'REQUIREMENT', 'UID': 'R1', 'STATEMENT': 'Within 6 seconds'},
        {'_NODE_TYPE': 'CRITERION', 'UID': 'C1', 'METRIC': 'settling_time',
         'UNIT': 's', 'OPERATOR': '<=', 'LIMIT': '6',
         'RELATIONS': [{'TYPE': 'Parent', 'ROLE': 'Verifies', 'VALUE': 'R1'}]},
        {'_NODE_TYPE': 'TEST_CASE', 'UID': 'T1', 'SCENARIO': 'nominal',
         'RELATIONS': [{'TYPE': 'Parent', 'ROLE': 'Evaluates', 'VALUE': 'C1'}]},
    ]}]}


class ChangeTests(unittest.TestCase):
    def setUp(self):
        self.old = sample()
        self.new = copy.deepcopy(self.old)
        self.nodes = self.new['DOCUMENTS'][0]['NODES']
        self.nodes[1]['LIMIT'] = '5'

    def check(self, files=(DOC,), review=False):
        return vr.check_changes(self.old, self.new, files, review)

    def test_limit(self):
        self.assertEqual(self.check(), [{'id': 'C1', 'field': 'LIMIT', 'old': '6', 'new': '5'}])

    def test_operator(self):
        self.nodes[1]['OPERATOR'] = '<'
        self.assertEqual(len(self.check()), 2)

    def test_statement_requires_review(self):
        self.nodes[0]['STATEMENT'] = 'Within 5 seconds'
        with self.assertRaisesRegex(ValueError, 'scope review'):
            self.check()
        self.assertEqual(len(self.check(review=True)), 2)

    def test_other_statement_blocked(self):
        self.nodes[2]['STATEMENT'] = 'New procedure'
        with self.assertRaises(ValueError):
            self.check(review=True)

    def test_scenario_blocked(self):
        self.nodes[2]['SCENARIO'] = 'other'
        with self.assertRaises(ValueError):
            self.check()

    def test_adapter_blocked(self):
        self.nodes[2]['ADAPTER'] = 'configure_external_model'
        with self.assertRaises(ValueError):
            self.check()

    def test_units_blocked(self):
        self.nodes[1]['UNIT'] = 'ms'
        with self.assertRaises(ValueError):
            self.check()

    def test_model_file_blocked(self):
        with self.assertRaises(ValueError):
            self.check((DOC, 'simulator/model.slx'))

    def test_grammar_blocked(self):
        self.new['DOCUMENTS'][0]['GRAMMAR']['version'] = 2
        with self.assertRaises(ValueError):
            self.check()

    def test_relation_blocked(self):
        self.nodes[2]['RELATIONS'] = []
        with self.assertRaises(ValueError):
            self.check()

    def test_no_change(self):
        self.assertEqual(vr.check_changes(self.old, self.old, []), [])

    def test_unexplained_document_change(self):
        with self.assertRaises(ValueError):
            vr.check_changes(self.old, self.old, [DOC])

    def test_added_node(self):
        self.nodes.append({'_NODE_TYPE': 'REQUIREMENT', 'UID': 'R2'})
        with self.assertRaises(ValueError):
            self.check()


class PreviewTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.run = self.root / 'run'
        self.run.mkdir()
        self.out = self.root / 'preview'
        self.out.mkdir()
        self.original = {'git_available': True, 'commit': 'abc', 'dirty': False,
                         'git_status': [], 'files': {DOC: 'old', 'model.slx': 'same'},
                         'unsupported_paths': [], 'python': '3.12', 'strictdoc': '1.0'}
        self.current = copy.deepcopy(self.original)
        self.current['files'][DOC] = 'new'
        self.current.update(dirty=True, git_status=[' M ' + DOC])
        self.audit = {'integrity': 'PASS', 'status': 'STALE', 'matlab_environment': 'MATCH',
                      'tool_changes': [], 'original_source_state': 'UNCHANGED_CLEAN',
                      'impact': {}, 'changed_files': [DOC], 'run_folder': str(self.run)}
        for name in ('source_before.json', 'source_after.json'):
            write_json(self.run / name, self.original)
        write_json(self.run / 'requirements.json', sample())
        for name in ('environment.mat', 'campaign.mat'):
            (self.run / name).write_bytes(b'data')
        (self.run / 'tests').mkdir()
        (self.run / 'tests/test_0001.mat').write_bytes(b'metrics')
        (self.run / 'test_evidence.csv').write_text('test_id,evidence_file\nT1,tests/test_0001.mat\n')
        self.manifest()
        raw = sample()
        raw['DOCUMENTS'][0]['NODES'][1]['LIMIT'] = '5'
        write_json(self.out / 'requirements.json', raw)
        write_json(self.out / 'audit_source_before.json', self.current)
        write_json(self.out / 'audit.json', self.audit)

    def manifest(self):
        hashes = {p.relative_to(self.run).as_posix(): sha256(p) for p in self.run.rglob('*')
                  if p.is_file() and p.name != 'manifest.json'}
        write_json(self.run / 'manifest.json', {'schema_version': 1, 'state': 'COMPLETED',
                   'run_id': self.run.name, 'source_state': 'UNCHANGED_CLEAN',
                   'requirements_sha256': hashes['requirements.json'], 'artifacts_sha256': hashes})

    def prepare(self):
        with patch.object(vr, 'snapshot', return_value=self.current):
            vr.prepare(self.root, self.run, self.out, False)

    def finish(self):
        with patch.object(vr, 'snapshot', return_value=self.current):
            vr.finish(self.root, self.run, self.out)

    def test_preview_manifest_and_unchanged_source(self):
        original = sha256(self.run / 'manifest.json')
        self.prepare()
        self.finish()
        result = vr.read_json(self.out / 'preview_manifest.json')
        self.assertFalse(result['formal_evidence'])
        self.assertEqual(original, sha256(self.run / 'manifest.json'))
        self.assertEqual(result['source_manifest_sha256'], original)

    def test_invalid_archive(self):
        (self.run / 'tests/test_0001.mat').write_bytes(b'tampered')
        with self.assertRaises(ValueError):
            self.prepare()

    def test_unmanifested_mapping(self):
        (self.run / 'test_evidence.csv').write_text('test_id,evidence_file\nT1,tests/test_0002.mat\n')
        self.manifest()
        with self.assertRaises(ValueError):
            self.prepare()

    def test_environment_mismatch(self):
        self.audit['matlab_environment'] = 'CHANGED'
        write_json(self.out / 'audit.json', self.audit)
        with self.assertRaises(ValueError):
            self.prepare()

    def test_source_race(self):
        self.prepare()
        self.current['files']['model.slx'] = 'changed'
        with self.assertRaises(ValueError):
            self.finish()
        self.assertFalse((self.out / 'preview_manifest.json').exists())

    def test_evidence_tampered_after_prepare(self):
        self.prepare()
        (self.run / 'tests/test_0001.mat').write_bytes(b'changed')
        with self.assertRaises(ValueError):
            self.finish()


if __name__ == '__main__':
    unittest.main()
