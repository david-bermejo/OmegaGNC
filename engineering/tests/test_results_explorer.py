import json
from pathlib import Path
import sys
import tempfile
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from results_explorer import preflight, validate, generate, render
from verification_provenance import sha256


def data(plan):
    return {'schema_version':1,'run_id':plan['run_id'],'manifest_sha256':plan['manifest_sha256'],
            'tests':[{'test_id':'TC-1','title':'Example </script>','sample_count':3,
                      'status':['OK','ERROR','OK'],'parameters':[{'name':'J','unit':'','values':[8,10,12]}],
                      'metrics':[{'name':'settling','unit':'s','values':[5,None,7]}],
                      'traces':[{'sample_id':1,'name':'state.angle','unit':'rad','time_unit':'s',
                                 'time':[0,1,2],'values':[0,.5,1],'original_count':10}],'warnings':[]}]}

class ResultsTests(unittest.TestCase):
    def setUp(self):
        td=tempfile.TemporaryDirectory();self.addCleanup(td.cleanup)
        self.run=Path(td.name)/'runs'/'run';self.run.mkdir(parents=True)
        (self.run/'tests').mkdir();(self.run/'tests/test_0001.mat').write_bytes(b'fixture')
        for f in ('source_before.json','source_after.json','environment.mat','campaign.mat'):
            (self.run/f).write_text('fixture')
        (self.run/'requirements.json').write_text(json.dumps({'DOCUMENTS':[{'NODES':[{'_NODE_TYPE':'TEST_CASE','UID':'TC-1'}]}]}))
        (self.run/'test_evidence.csv').write_text('test_id,evidence_file\nTC-1,tests/test_0001.mat\n')
        self.manifest()
        self.plan=preflight(self.run)
    def manifest(self):
        hashes={p.relative_to(self.run).as_posix():sha256(p) for p in self.run.rglob('*') if p.is_file() and p.name!='manifest.json'}
        (self.run/'manifest.json').write_text(json.dumps({'schema_version':1,'state':'COMPLETED','run_id':self.run.name,'artifacts_sha256':hashes,'requirements_sha256':hashes['requirements.json']}))
    def test_extract_render(self):
        d=data(self.plan); p=self.run.parent.parent/'temp.json';p.write_text(json.dumps(d))
        out=generate(self.run,p)
        self.assertFalse(out.is_relative_to(self.run.parent));self.assertTrue(out.is_file())
        self.assertEqual(json.loads(out.with_name('results.json').read_text()),d)
        self.assertNotIn('Example </script>',out.read_text())
        self.assertEqual(preflight(self.run),self.plan)
    def test_configured_reports_root(self):
        d=data(self.plan); p=self.run.parent.parent/'temp.json';p.write_text(json.dumps(d))
        reports=self.run.parent.parent/'custom output'/'reports'
        out=generate(self.run,p,reports)
        self.assertEqual(out,reports/self.run.name/'results.html')
        self.assertTrue(out.is_file())
        with self.assertRaisesRegex(ValueError,'outside evidence'):
            generate(self.run,p,self.run.parent)
    def test_corruption(self):
        (self.run/'tests/test_0001.mat').write_bytes(b'corrupt')
        with self.assertRaisesRegex(ValueError,'Hash mismatch'):preflight(self.run)
    def test_invalid_mapping(self):
        (self.run/'test_evidence.csv').write_text('test_id,evidence_file\nTC-1,../test.mat\n');self.manifest()
        with self.assertRaisesRegex(ValueError,'Invalid test evidence'):preflight(self.run)
    def test_manifest_mismatch(self):
        d=data(self.plan);d['manifest_sha256']='other'
        with self.assertRaisesRegex(ValueError,'different manifest'):validate(d,self.plan)
    def test_null_values_and_alignment(self):
        d=data(self.plan);validate(d,self.plan)
        d['tests'][0]['metrics'][0]['values'].pop()
        with self.assertRaisesRegex(ValueError,'Invalid sample column'):validate(d,self.plan)
    def test_failed_sample_trace_rejected(self):
        d=data(self.plan);d['tests'][0]['traces'][0]['sample_id']=2
        with self.assertRaisesRegex(ValueError,'Invalid trace identity'):validate(d,self.plan)
    def test_demo_label(self):
        self.assertIn('synthetic signal and Monte Carlo data',render(data(self.plan),demo=True))
    def test_nonfinite_time(self):
        d=data(self.plan);d['tests'][0]['traces'][0]['time'][1]=float('nan')
        with self.assertRaisesRegex(ValueError,'Invalid signal data'):validate(d,self.plan)

if __name__=='__main__':unittest.main()
