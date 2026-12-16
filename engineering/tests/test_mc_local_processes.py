import importlib.util
import pathlib
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = pathlib.Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('mc_local_processes', ROOT/'tools'/'mc_local_processes.py')
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


class LocalProcessesTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = pathlib.Path(self.tmp.name)
        self.dirs = [self.root / str(i) for i in range(2)]
        for d in self.dirs:
            d.mkdir()
            (d/'job.mat').touch()
        self.request = {'matlab': sys.executable, 'code': str(self.root),
                        'worker_dirs': [str(d) for d in self.dirs]}

    def test_runs_real_subprocesses_in_distinct_directories(self):
        def fake_command(exe, directory):
            return [exe, '-c', 'import os,pathlib; assert pathlib.Path.cwd()==pathlib.Path(os.environ["ENGINEERING_MC_JOB"]); pathlib.Path("result.mat").touch(); print("worker ok")']
        with patch.object(mod, 'command', fake_command):
            result = mod.run(self.request)
        self.assertTrue(result['ok'])
        for d in self.dirs:
            self.assertTrue((d/'result.mat').exists())
            self.assertIn('worker ok', (d/'worker.log').read_text())

    def test_failure_retained(self):
        with patch.object(mod, 'command', lambda exe,d: [exe,'-c','raise SystemExit(7)']):
            result = mod.run(self.request)
        self.assertFalse(result['ok'])
        self.assertEqual([x['returncode'] for x in result['workers']], [7,7])

    def test_missing_result_rejected(self):
        with patch.object(mod, 'command', lambda exe,d: [exe,'-c','pass']):
            result = mod.run(self.request)
        self.assertFalse(result['ok'])
        self.assertIn('without producing', result['workers'][0]['error'])

    def test_duplicate_worker_rejected(self):
        self.request['worker_dirs'] = [str(self.dirs[0])]*2
        with self.assertRaises(ValueError):
            mod.run(self.request)

    def test_existing_result_rejected(self):
        (self.dirs[0]/'result.mat').touch()
        with self.assertRaises(ValueError):
            mod.run(self.request)

    def test_invalid_concurrency_rejected(self):
        for value in (0, 3, 1.5, True):
            with self.subTest(value=value):
                self.request['max_workers'] = value
                with self.assertRaises(ValueError):
                    mod.run(self.request)

    def test_concurrency_cap(self):
        import threading
        import time
        active = 0
        peak = 0
        lock = threading.Lock()
        def fake_launch(exe, code, directory):
            nonlocal active, peak
            with lock:
                active += 1
                peak = max(peak, active)
            time.sleep(.025)
            with lock:
                active -= 1
            return {'returncode': 0, 'directory': str(directory)}
        self.request['max_workers'] = 1
        with patch.object(mod, 'launch', fake_launch):
            result = mod.run(self.request)
        self.assertTrue(result['ok'])
        self.assertEqual(peak, 1)
        self.assertEqual(len(result['workers']), 2)

    def test_windows_wait_flag(self):
        with patch.object(mod.os,'name','nt'):
            args = mod.command('matlab.exe','worker')
        self.assertIn('-wait',args)
        self.assertIn('-batch',args)
        self.assertIn('-singleCompThread',args)

if __name__ == '__main__':
    unittest.main()
