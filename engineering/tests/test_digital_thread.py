import json
from pathlib import Path
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from digital_thread import graph_data, render_graph


class ThreadTests(unittest.TestCase):
    def setUp(self):
        def node(kind, parent=None, role=None, **fields):
            return {'kind':kind, **fields, 'RELATIONS':[] if parent is None else [{'TYPE':'Parent','VALUE':parent,'ROLE':role}]}
        self.nodes = {'S':node('REQUIREMENT'), 'R':node('REQUIREMENT','S','Derives'), 'C':node('CRITERION','R','Verifies'), 'T':node('TEST_CASE','C','Evaluates'), 'D':node('DESIGN_ELEMENT','R','AllocatedFrom')}
        self.tables = {'Coverage':[{'requirement_id':'R','verification_status':'PASS'}], 'RVM':[{'criterion_id':'C','test_id':'T','test_purpose':'Verification','check_status':'PASS'}, {'criterion_id':'C','test_id':'T2','test_purpose':'Diagnostic','check_status':'FAIL'}]}
    def test_graph_direction_and_layout(self):
        g=graph_data(self.nodes,self.tables)
        self.assertIn({'parent':'S','child':'R','role':'Derives'},g['edges'])
        self.assertIn({'parent':'R','child':'D','role':'AllocatedFrom'},g['edges'])
        byid={n['id']:n for n in g['nodes']}
        self.assertEqual([byid[k]['column'] for k in ('S','R','C','T')],[0,1,2,3])
        self.assertEqual(byid['C']['status'],'PASS') # diagnostic not included
        self.assertEqual(byid['D']['status'],'DECLARED')
    def test_missing_and_duplicate_links(self):
        self.nodes['R']['RELATIONS']*=2
        self.nodes['R']['RELATIONS'].append({'TYPE':'Parent','VALUE':'missing','ROLE':'Derives'})
        g=graph_data(self.nodes,self.tables)
        self.assertEqual(len(g['edges']),4); self.assertEqual(len(g['unresolved']),1)
    def test_cycle(self):
        self.nodes['S']['RELATIONS']=[{'TYPE':'Parent','VALUE':'R','ROLE':'Derives'}]
        self.assertTrue(graph_data(self.nodes,self.tables)['derivation_cycle'])
    def test_escape_embedded_json(self):
        value='</script><script>alert(1)</script>&'
        self.nodes['R']['TITLE']=value
        html=render_graph(self.nodes,self.tables)
        self.assertNotIn(value,html)
        raw=html.split('id="thread-data">')[1].split('</script>')[0]
        self.assertEqual(next(n['title'] for n in json.loads(raw)['nodes'] if n['id']=='R'),value)
    def test_empty_graph(self):
        g=graph_data({},self.tables)
        self.assertEqual(g['nodes'],[]); self.assertEqual(g['edges'],[])

if __name__=='__main__': unittest.main()
