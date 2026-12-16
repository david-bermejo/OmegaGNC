import json
from pathlib import Path
import sys
import tempfile
import unittest
from openpyxl import Workbook

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
from verification_html import generate, read_tables, render, anchor
from verification_provenance import sha256


def fixture(run):
    run.mkdir(parents=True)
    reqs = [('AOCS-PERF-001','Settling time','Performance','Simulation'), ('AOCS-PERF-002','Overshoot','Performance','Simulation'), ('AOCS-PERF-003','Tracking accuracy','Performance','Simulation'), ('AOCS-PERF-004','Peak torque','Performance','Simulation'), ('GNC-001','Attitude tracking','Functional','Simulation'), ('SYS-001','Attitude control capability','Functional','Test')]
    criteria = [('settling_time','s',6,5.83,98.97), ('overshoot','%',5,0,16.667), ('steady_state_error','rad',.001,5.107e-15,1.1102e-16), ('peak_torque','N*m',15,10,15.000000000000016)]
    book = Workbook(); book.remove(book.active)
    def sheet(name, headers, rows):
        ws=book.create_sheet(name); ws.append(headers)
        for row in rows: ws.append(row)
    sheet('Summary',['indicator','numerator','denominator','percent'],[(name,a,b,100*a/b) for name,a,b in [('Active requirements with criteria',4,6),('Active requirements with verification tests',4,6),('Criteria with verification tests',4,4),('Verification checks with valid verdict',4,4),('Verification check pass rate (valid verdicts)',4,4),('Active requirements passing direct checks',4,6),('All check pass rate (valid verdicts)',6,8),('Diagnostic check pass rate (valid verdicts)',2,4)]])
    sheet('Coverage',['requirement_id','title','requirement_status','verification_method','criteria','planned_checks','executed_checks','failed_checks','error_checks','verification_status'],[(uid,title,'Draft',method,int(i<4),int(i<4),int(i<4),0,0,'PASS' if i<4 else 'NOT_PLANNED') for i,(uid,title,cat,method) in enumerate(reqs)])
    sheet('Requirements',['requirement_id','title','statement','status','category','verification_method','document'],[(uid,title, 'Illustrative: '+title+' <script>not executable</script>' if i==0 else 'Illustrative: '+title,'Draft',cat,method,'Control Requirements' if i<4 else 'System / GNC Requirements') for i,(uid,title,cat,method) in enumerate(reqs)])
    sheet('Criteria',['criterion_id','requirement_id','metric','operator','limit','unit'],[(f'VC-CTL-{i+1:03}',reqs[i][0],metric,'<=',limit,unit) for i,(metric,unit,limit,a,b) in enumerate(criteria)])
    sheet('TestCases',['test_id','title','purpose','model','scenario','evaluator','sample_count','seed'],[('TC-CTL-001','Nominal attitude step response','Verification','GNC_Simulator','scenario_nominal','assess_attitude_control',1,None),('TC-CTL-002','Attitude control at 1 Hz','Diagnostic','GNC_Simulator','scenario_control_1Hz','assess_attitude_control',1,None)])
    rvm=[]; results=[]; trace=[]
    for i,(metric,unit,limit,a,b) in enumerate(criteria):
        uid=reqs[i][0]; cid=f'VC-CTL-{i+1:03}'; trace.extend([(uid,'GNC-001','Derives'),(cid,uid,'Verifies')])
        for j,(value,purpose) in enumerate([(a,'Verification'),(b,'Diagnostic')]):
            tid=f'TC-CTL-{j+1:03}'; status='FAIL' if j==1 and i<2 else 'PASS'
            rvm.append((uid,'Draft',cid,tid,purpose,metric,'<=',limit,unit,value,2.842e-14 if i==3 else None,status,None)); results.append((uid,cid,tid,status)); trace.append((tid,cid,'Evaluates'))
    for uid,*_ in reqs[4:]: rvm.append((uid,'Draft',None,None,None,None,None,None,None,None,None,'NOT_PLANNED',None))
    trace.append(('GNC-001','SYS-001','Derives'))
    sheet('RVM',['requirement_id','requirement_status','criterion_id','test_id','test_purpose','metric','operator','limit','unit','value','numerical_tolerance','check_status','error_message'],rvm)
    sheet('Results',['requirement_id','criterion_id','test_id','status'],results)
    sheet('Traceability',['source_id','target_id','role'],trace)
    book.save(run/'Verification_Report.xlsx'); book.close()
    for name in ['source_before.json','source_after.json','environment.mat','campaign.mat','test_evidence.csv']:
        (run/name).write_text('Synthetic fixture',encoding='utf-8')
    (run/'requirements.json').write_text(json.dumps({'DOCUMENTS':[]}),encoding='utf-8')
    hashes={p.name:sha256(p) for p in run.iterdir()}
    manifest={'schema_version':1,'run_id':run.name,'state':'COMPLETED','source_state':'UNCHANGED_CLEAN','git_commit':None,'requirements_sha256':hashes['requirements.json'],'artifacts_sha256':hashes}
    (run/'manifest.json').write_text(json.dumps(manifest),encoding='utf-8')
    return manifest


class HtmlTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(); self.addCleanup(self.temp.cleanup)
        self.run=Path(self.temp.name)/'runs'/'fixture'; self.manifest=fixture(self.run)

    def test_report_and_escaping(self):
        output=generate(self.run); text=output.read_text(encoding='utf-8')
        self.assertIn('SHA-256 manifest checked at generation',text)
        self.assertIn('4/6',text); self.assertIn('2/4',text)
        self.assertIn('&lt;script&gt;not executable&lt;/script&gt;',text)
        self.assertNotIn('<script>not executable</script>',text)
        self.assertIn('href="#'+anchor('AOCS-PERF-001')+'"',text)
        self.assertIn('id="'+anchor('AOCS-PERF-001')+'"',text)
        self.assertFalse(output.is_relative_to(self.run.parent))
        self.assertFalse((self.run/'index.html').exists())

    def test_corrupted_workbook(self):
        with (self.run/'Verification_Report.xlsx').open('ab') as f: f.write(b'corrupt')
        with self.assertRaisesRegex(ValueError,'Hash mismatch'): generate(self.run)

    def test_no_write_to_evidence(self):
        with self.assertRaisesRegex(ValueError,'outside'): generate(self.run,self.run/'index.html')
        self.assertFalse((self.run/'index.html').exists())

    def test_unlisted_artifact(self):
        (self.run/'extra.txt').write_text('unlisted')
        with self.assertRaisesRegex(ValueError,'Unlisted artifact'): generate(self.run)

    def test_optional_adapter_column(self):
        tables = read_tables(self.run/'Verification_Report.xlsx')
        # Legacy workbooks have no adapter column and remain readable.
        self.assertNotIn('adapter', tables['TestCases'][0])
        tables['TestCases'][0]['adapter'] = 'configure_external_model'
        text = render(tables, self.manifest, 'DEMO', {}, demo=True)
        self.assertIn('<th scope="col">adapter</th>', text)
        self.assertIn('<td>configure_external_model</td>', text)

    def test_demo_label(self):
        text=render(read_tables(self.run/'Verification_Report.xlsx'),self.manifest,'DEMO',{},demo=True)
        self.assertIn('not an actual evidence package',text)
        self.assertNotIn('SHA-256 manifest checked at generation',text)

if __name__=='__main__': unittest.main()
