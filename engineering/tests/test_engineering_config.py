import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from engineering_config import load_config


class EngineeringConfigTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory(); self.addCleanup(temp.cleanup)
        self.root=Path(temp.name).resolve(); self.file=self.root/'engineering.toml'
    def write(self, text):
        self.file.write_text(text,encoding='utf-8')
    def git(self,*args):
        return subprocess.run(['git','-C',str(self.root),*args],check=True,capture_output=True)
    def test_legacy_defaults(self):
        cfg=load_config(self.root)
        self.assertEqual(cfg['requirements'],str(self.root/'requirements'))
        self.assertEqual(cfg['artifacts'],str(self.root/'generated'))
        self.assertEqual(cfg['configuration_file'],'')
        self.assertEqual(cfg['tools'],str(Path(__file__).resolve().parents[1]/'tools'))
    def test_custom_layout(self):
        self.write('schema_version=1\n[project]\nname="Thermal test"\n[paths]\nrequirements="specification/documents"\nartifacts="out data"\n[tools]\nstrictdoc="env/bin/strictdoc"\n')
        cfg=load_config(self.root)
        self.assertEqual(cfg['name'],'Thermal test')
        self.assertEqual(cfg['requirements'],str(self.root/'specification/documents'))
        self.assertEqual(cfg['artifacts'],str(self.root/'out data'))
        self.assertEqual(cfg['strictdoc'],str(self.root/'env/bin/strictdoc'))
    def test_version_required(self):
        for value in ('2','true','"1"'):
            with self.subTest(value=value):
                self.write('schema_version='+value)
                with self.assertRaisesRegex(ValueError,'schema_version'):load_config(self.root)
        self.write('[project]\nname="Example"')
        with self.assertRaisesRegex(ValueError,'schema_version'):load_config(self.root)
    def test_typo_rejected(self):
        self.write('schema_version=1\n[paths]\nartifact="out"')
        with self.assertRaisesRegex(ValueError,'unknown'):load_config(self.root)
    def test_invalid_paths(self):
        for value in ('../outside','.','requirements/output','verification/cache','engineering/cache','tools/cache','tests/output','.git/output'):
            with self.subTest(value=value):
                self.write('schema_version=1\n[paths]\nartifacts='+json.dumps(value))
                with self.assertRaises(ValueError):load_config(self.root)
    def test_symlink_escape(self):
        with tempfile.TemporaryDirectory() as external:
            try:(self.root/'out').symlink_to(external,target_is_directory=True)
            except OSError:self.skipTest('Symlink unavailable')
            self.write('schema_version=1\n[paths]\nartifacts="out"')
            with self.assertRaisesRegex(ValueError,'inside'):load_config(self.root)
    def test_git_ignored_artifacts(self):
        self.git('init','-q')
        self.write('schema_version=1\n[paths]\nartifacts="output"')
        with self.assertRaisesRegex(ValueError,'ignored by Git'):load_config(self.root)
        (self.root/'.gitignore').write_text('output/\n')
        self.assertEqual(load_config(self.root)['artifacts'],str(self.root/'output'))
    def test_git_tracked_artifact_rejected(self):
        self.git('init','-q'); (self.root/'generated').mkdir();(self.root/'generated/model.m').write_text('source')
        self.git('add','generated/model.m');(self.root/'.gitignore').write_text('generated/\n')
        with self.assertRaisesRegex(ValueError,'tracked'):load_config(self.root)
    def test_cli_json(self):
        script=Path(__file__).resolve().parents[1]/'tools/engineering_config.py'
        self.write('schema_version=1\n[project]\nname="Misión"')
        result=subprocess.run([sys.executable,str(script),str(self.root)],check=True,capture_output=True,text=True)
        self.assertEqual(json.loads(result.stdout)['name'],'Misión')
    def test_python_venv_path_preserved(self):
        p=self.root/'venv/bin/python';p.parent.mkdir(parents=True)
        try:p.symlink_to(sys.executable)
        except OSError:self.skipTest('Symlink unavailable')
        cfg=load_config(self.root,python=p)
        self.assertEqual(cfg['python'],str(p))
        self.assertEqual(Path(cfg['strictdoc']).parent,p.parent)

if __name__=='__main__':unittest.main()
