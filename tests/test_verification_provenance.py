"""Run with: python -m unittest discover -s tests -p test_verification_provenance.py"""
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).resolve().parents[1] / 'tools' / 'verification_provenance.py'
spec = importlib.util.spec_from_file_location('verification_provenance', TOOL)
vp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vp)


class ProvenanceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.git('init', '-q')
        self.git('config', 'user.name', 'Test')
        self.git('config', 'user.email', 'test@example.invalid')
        (self.root / '.gitignore').write_text('generated/\n')
        (self.root / 'model.m').write_text('x = 1;\n')
        self.git('add', '.')
        self.git('commit', '-qm', 'initial')

    def git(self, *args):
        return vp.git(self.root, *args)

    def test_clean_and_ignored(self):
        before = vp.snapshot(self.root)
        (self.root / 'generated').mkdir()
        (self.root / 'generated' / 'output').write_text('ignored')
        self.assertEqual(vp.compare(before, vp.snapshot(self.root)), ('UNCHANGED_CLEAN', []))

    def test_dirty_and_changed_content(self):
        file = self.root / 'model.m'
        file.write_text('x = 2;\n')
        before = vp.snapshot(self.root)
        self.assertEqual(vp.compare(before, vp.snapshot(self.root))[0], 'UNCHANGED_DIRTY')
        file.write_text('x = 3;\n')
        self.assertEqual(vp.compare(before, vp.snapshot(self.root)), ('CHANGED', ['model.m']))

    def test_untracked_file(self):
        before = vp.snapshot(self.root)
        (self.root / 'new file.m').write_text('new')
        self.assertEqual(vp.compare(before, vp.snapshot(self.root)), ('CHANGED', ['new file.m']))

    def test_deleted_tracked_file(self):
        before = vp.snapshot(self.root)
        (self.root / 'model.m').unlink()
        self.assertEqual(vp.compare(before, vp.snapshot(self.root)), ('CHANGED', ['model.m']))

    def test_nonrepository(self):
        with tempfile.TemporaryDirectory() as folder:
            state = vp.snapshot(Path(folder))
            self.assertFalse(state['git_available'])
            self.assertEqual(vp.compare(state, state)[0], 'UNAVAILABLE')

    def test_no_commit(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            vp.git(root, 'init', '-q')
            state = vp.snapshot(root)
            self.assertTrue(state['git_available'])
            self.assertIsNone(state['commit'])
            self.assertEqual(vp.compare(state, state)[0], 'UNCHANGED_DIRTY')

    def test_manifest(self):
        run = self.root / 'generated' / 'verification' / 'runs' / 'example'
        run.mkdir(parents=True)
        subprocess.run([sys.executable, str(TOOL), 'start', str(self.root), str(run)], check=True)
        (run / 'requirements.json').write_text('{"DOCUMENTS": []}')
        subprocess.run([sys.executable, str(TOOL), 'finish', str(self.root), str(run)], check=True)
        manifest = json.loads((run / 'manifest.json').read_text())
        self.assertEqual(manifest['state'], 'COMPLETED')
        self.assertEqual(manifest['source_state'], 'UNCHANGED_CLEAN')
        self.assertEqual(manifest['requirements_sha256'], vp.sha256(run / 'requirements.json'))
        self.assertNotIn('manifest.json', manifest['artifacts_sha256'])


if __name__ == '__main__':
    unittest.main()
