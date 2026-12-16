"""Read-only results extraction contract and standalone explorer (no MATLAB reader)."""
import argparse
import csv
import html
import json
import math
from pathlib import Path
import tempfile

from verification_audit import read_json, verify_integrity, artifact_path, nodes_from_export
from verification_provenance import sha256


def preflight(run):
    run = Path(run).resolve()
    manifest_file = run / 'manifest.json'
    digest = sha256(manifest_file)
    manifest = read_json(manifest_file)
    errors = verify_integrity(run, manifest)
    if errors:
        raise ValueError('; '.join(errors))
    nodes = nodes_from_export(read_json(run / 'requirements.json'))
    with (run / 'test_evidence.csv').open(encoding='utf-8-sig', newline='') as stream:
        rows = list(csv.DictReader(stream))
    tests = []
    seen, files = set(), set()
    for row in rows:
        uid, name = row['test_id'], row['evidence_file']
        if (uid in seen or name in files or nodes.get(uid, {}).get('kind') != 'TEST_CASE'
                or name not in manifest['artifacts_sha256'] or not name.startswith('tests/')
                or Path(name).suffix != '.mat'):
            raise ValueError(f'Invalid test evidence mapping: {uid}, {name}')
        path = artifact_path(run, name)
        seen.add(uid); files.add(name)
        tests.append({'test_id': uid, 'path': str(path), 'artifact': name,
                      'sha256': manifest['artifacts_sha256'][name]})
    if sha256(manifest_file) != digest:
        raise ValueError('Manifest changed during preflight')
    return {'schema_version': 1, 'run_id': run.name, 'manifest_sha256': digest, 'tests': tests}


def number(x):
    return type(x) in (int, float) and math.isfinite(x)


def validate(data, plan=None):
    """Versioned UI-neutral contract; null means missing/nonfinite, never zero."""
    if data['schema_version'] != 1 or not isinstance(data['tests'], list):
        raise ValueError('Unsupported results schema')
    if plan and (data['run_id'], data['manifest_sha256']) != (plan['run_id'], plan['manifest_sha256']):
        raise ValueError('Results snapshot belongs to a different manifest')
    seen = set()
    for t in data['tests']:
        uid, n = t['test_id'], t['sample_count']
        if uid in seen or type(n) is not int or n < 1:
            raise ValueError('Invalid or duplicate test')
        seen.add(uid)
        if len(t['status']) != n or not set(t['status']) <= {'OK','ERROR','NOT_RUN'}:
            raise ValueError('Invalid sample status')
        for group in ('metrics','parameters'):
            names = set()
            for col in t[group]:
                if col['name'] in names or not isinstance(col['unit'], str) or len(col['values']) != n:
                    raise ValueError('Invalid sample column')
                names.add(col['name'])
                if not all(v is None or number(v) for v in col['values']):
                    raise ValueError('Invalid numeric sample')
        trace_keys = set()
        for trace in t['traces']:
            i = trace['sample_id']; key = (i,trace['name'])
            if type(i) is not int or not 1 <= i <= n or key in trace_keys or t['status'][i-1] != 'OK':
                raise ValueError('Invalid trace identity')
            trace_keys.add(key)
            x, y = trace['time'], trace['values']
            if not x or len(x) != len(y) or not all(number(v) for v in x) or any(b<a for a,b in zip(x,x[1:])) or not all(v is None or number(v) for v in y):
                raise ValueError('Invalid signal data')
            if type(trace['original_count']) is not int or trace['original_count'] < len(x):
                raise ValueError('Invalid signal sample count')
    if plan and seen != {t['test_id'] for t in plan['tests']}:
        raise ValueError('Results test IDs do not match evidence mapping')
    return data


def render(data, demo=False):
    validate(data)
    payload = json.dumps(data, ensure_ascii=True, allow_nan=False).replace('<','\\u003c').replace('>','\\u003e').replace('&','\\u0026')
    notice = ('DEMO — synthetic signal and Monte Carlo data, not a verification campaign.' if demo else
              'Derived preview of archived MAT evidence. Source manifest checked at generation; the JSON is not independently authenticated and is not a new verification result.')
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Engineering Framework | Results explorer</title><style>{CSS}</style></head><body><aside><b>Engineering Framework</b><small>ENGINEERING / RESULTS</small><a href="#overview">Overview</a><a href="#signals">Time series</a><a href="#distribution">Distributions</a><a href="#sensitivity">Sensitivity</a></aside><main><header><small>SIMULATION ANALYSIS</small><h1>Results explorer</h1><p>{html.escape(notice)}</p><code>{html.escape(data['run_id'])}</code></header><section id="overview"><div class="toolbar"><label>Test case<select id="test"></select></label><span id="meta"></span></div><div class="cards" id="cards"></div><p id="warnings"></p></section><section id="signals"><h2>Time series</h2><p>Each line connects archived preview samples; it is not solver interpolation. Full-resolution signals remain in the MAT files.</p><div class="toolbar"><label>Signal<select id="signal"></select></label><label>Sample<select id="sample"></select></label><label>Time from<input type="number" id="tmin" step="any" placeholder="Auto"></label><label>Time to<input type="number" id="tmax" step="any" placeholder="Auto"></label></div><div id="signalplot" class="plot"></div><p id="signalnote"></p></section><section id="distribution"><h2>Monte Carlo distributions</h2><div class="toolbar"><label>Metric<select id="metric"></select></label><label>Histogram bins<input id="bins" type="number" min="3" max="100" value="20"></label></div><div id="stats" class="cards"></div><div id="hist" class="plot"></div><div id="cdf" class="plot"></div><p id="distnote"></p></section><section id="sensitivity"><h2>Parameter sensitivity</h2><p>Exploratory Pearson correlation, not causation or a verification criterion.</p><div class="toolbar"><label>Horizontal axis<select id="param"></select></label><label>Vertical metric<select id="ymetric"></select></label></div><div id="scatter" class="plot"></div><p id="corr"></p></section><footer>Read-only analysis · No external assets · Original evidence remains authoritative.</footer></main><script type="application/json" id="data">{payload}</script><script>{JS}</script></body></html>'''


def atomic_text(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', encoding='utf-8', dir=path.parent, delete=False) as f:
        tmp = Path(f.name); f.write(text)
    try:
        tmp.replace(path)
    finally:
        tmp.unlink(missing_ok=True)


def generate(run, data_file, reports_root=None):
    run = Path(run).resolve()
    plan = preflight(run)
    data = validate(read_json(Path(data_file)), plan)
    document = render(data)
    folder = ((Path(reports_root) if reports_root is not None else run.parent.parent / 'reports') / run.name).resolve()
    if folder.is_relative_to(run.parent) or folder == run:
        raise ValueError('Results output must be outside evidence directories')
    for name in ('results.json', 'results.html'):
        if (folder/name).resolve().is_relative_to(run.parent):
            raise ValueError('Unsafe output path')
    if preflight(run) != plan:
        raise ValueError('Evidence changed during report generation')
    atomic_text(folder/'results.json', json.dumps(data, ensure_ascii=True, allow_nan=False))
    atomic_text(folder/'results.html', document)
    return folder/'results.html'


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('action', choices=['preflight','render'])
    p.add_argument('run', type=Path)
    p.add_argument('data', nargs='?', type=Path)
    p.add_argument('--reports-root', type=Path)
    a = p.parse_args()
    try:
        if a.action == 'preflight':
            print(json.dumps(preflight(a.run), ensure_ascii=True))
        else:
            if a.data is None: raise ValueError('Missing extracted results JSON')
            print(generate(a.run, a.data, a.reports_root))
    except (OSError, ValueError, KeyError, TypeError) as exc:
        p.exit(1, f'Results explorer: {exc}\n')

CSS = '''
:root{color-scheme:light;--bg:#edf2f7;--ink:#172b40;--muted:#5e7085;--line:#dbe4ed;--blue:#245d9b}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.5 system-ui,sans-serif}aside{position:fixed;inset:0 auto 0 0;width:210px;background:#14263d;color:#eef6ff;padding:26px 20px}aside b{font-size:23px}aside small{display:block;color:#aabed3;margin:4px 0 24px}aside a{display:block;color:#d4e3f2;text-decoration:none;padding:10px 0}main{margin-left:210px;padding:32px;max-width:1600px}header small{letter-spacing:1.5px;color:var(--blue);font-weight:750}h1{font-size:34px;margin:6px 0;letter-spacing:-1px}h2{font-size:21px;margin:0 0 8px}p,footer{color:var(--muted);margin:7px 0 12px}code{overflow-wrap:anywhere}section{margin:20px 0;padding:20px;background:white;border:1px solid var(--line);border-radius:10px}.toolbar{display:flex;flex-wrap:wrap;gap:14px;align-items:end;margin:12px 0}label{display:grid;gap:5px;font-size:12px;font-weight:650;color:var(--muted)}select,input{font:inherit;border:1px solid #bdcbd9;background:white;border-radius:6px;padding:8px;max-width:100%;color:var(--ink)}input{width:110px}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(125px,1fr));gap:10px;margin:12px 0}.card{padding:12px;border:1px solid var(--line);border-radius:7px}.card small{color:var(--muted)}.card b{display:block;font-size:22px;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}.plot{min-height:110px;border:1px solid var(--line);border-radius:7px;margin:12px 0;overflow:auto}.plot svg{display:block;width:100%;min-width:320px;height:auto;max-height:430px}.plot .empty{padding:25px}.axis{stroke:#b7c8d8}.grid{stroke:#e6edf4}.tick{fill:#52647a;font-size:12px}.axislabel{fill:#344e69;font-size:13px;font-weight:600}footer{font-size:12px}@media(max-width:780px){aside{position:static;width:auto;display:flex;flex-wrap:wrap;gap:12px;align-items:center;padding:12px 16px}aside small{display:none}aside a{font-size:12px;padding:4px}main{margin:0;padding:14px}section{padding:12px}h1{font-size:28px}.cards{grid-template-columns:repeat(2,minmax(0,1fr))}}
'''
JS = r'''
const data=JSON.parse(document.getElementById('data').textContent), $=id=>document.getElementById(id);
const finite=x=>typeof x==='number'&&Number.isFinite(x), fmt=x=>finite(x)?Number(x.toPrecision(5)).toString():'—';
const colors=['#245d9b','#0e8a79','#d17d2e','#8558a5','#c74861','#4295ba'];
function options(id,items,preferred){const el=$(id);el.replaceChildren();for(const [v,label] of items){const o=document.createElement('option');o.value=v;o.textContent=label;el.append(o)}if(items.some(x=>x[0]===preferred))el.value=preferred;el.disabled=!items.length}
function cards(id,pairs){$(id).replaceChildren();for(const [k,v] of pairs){const d=document.createElement('div');d.className='card';const a=document.createElement('small'),b=document.createElement('b');a.textContent=k;b.textContent=v;d.append(a,b);$(id).append(d)}}
function el(tag,attrs={},text){const e=document.createElementNS('http://www.w3.org/2000/svg',tag);for(const [k,v] of Object.entries(attrs))e.setAttribute(k,v);if(text!==undefined)e.textContent=text;return e}
function empty(id,msg){$(id).replaceChildren();const p=document.createElement('p');p.className='empty';p.textContent=msg;$(id).append(p)}
function range(v){let a=Infinity,b=-Infinity;for(const x of v){if(finite(x)){a=Math.min(a,x);b=Math.max(b,x)}}if(a===Infinity)return [0,1];if(a===b){const pad=Math.abs(a)*.05||.5;return [a-pad,b+pad]}return [a,b]}
function plot(id,xb,yb,xlabel,ylabel,draw){const W=760,H=330,L=80,R=22,T=20,B=55, w=W-L-R,h=H-T-B;const svg=el('svg',{viewBox:`0 0 ${W} ${H}`,role:'img','aria-label':`${ylabel} versus ${xlabel}`});$(id).replaceChildren(svg);const X=x=>L+(x-xb[0])/(xb[1]-xb[0])*w,Y=y=>T+h-(y-yb[0])/(yb[1]-yb[0])*h;for(let i=0;i<=5;i++){const x=xb[0]+(xb[1]-xb[0])*i/5,y=yb[0]+(yb[1]-yb[0])*i/5;svg.append(el('line',{x1:X(x),x2:X(x),y1:T,y2:T+h,class:'grid'}),el('line',{x1:L,x2:L+w,y1:Y(y),y2:Y(y),class:'grid'}),el('text',{x:X(x),y:T+h+18,'text-anchor':'middle',class:'tick'},fmt(x)),el('text',{x:L-8,y:Y(y)+4,'text-anchor':'end',class:'tick'},fmt(y)))}svg.append(el('path',{d:`M${L} ${T}V${T+h}H${L+w}`,fill:'none',class:'axis'}),el('text',{x:L+w/2,y:H-10,'text-anchor':'middle',class:'axislabel'},xlabel),el('text',{transform:`translate(17 ${T+h/2}) rotate(-90)`,'text-anchor':'middle',class:'axislabel'},ylabel));const clip=el('clipPath',{id:id+'clip'});clip.append(el('rect',{x:L,y:T,width:w,height:h}));svg.append(clip);const g=el('g',{'clip-path':`url(#${id}clip)`});svg.append(g);draw(g,X,Y)}
function path(g,X,Y,x,y,color,opacity=1){let d='',start=true;for(let i=0;i<x.length;i++){if(!finite(y[i])){start=true;continue}d+=(start?'M':'L')+X(x[i]).toFixed(2)+' '+Y(y[i]).toFixed(2)+' ';start=false}g.append(el('path',{d,fill:'none',stroke:color,'stroke-width':1.5,opacity,'vector-effect':'non-scaling-stroke'}))}
const test=()=>data.tests.find(t=>t.test_id===$('test').value);
const label=c=>c.name+(c.unit?` [${c.unit}]`:'');
function values(t,c){return c.values.filter((v,i)=>t.status[i]==='OK'&&finite(v))}
function setup(){const t=test();if(!t)return;const ok=t.status.filter(x=>x==='OK').length;cards('cards',[['Samples',t.sample_count],['Successful execution',ok],['Errors',t.status.filter(x=>x==='ERROR').length],['Not run',t.status.filter(x=>x==='NOT_RUN').length]]);$('meta').textContent=t.title||t.test_id;$('warnings').textContent=(t.warnings||[]).join(' · ');const sig=[...new Map(t.traces.map(x=>[x.name,x])).values()];options('signal',sig.map(c=>[c.name,label(c)]));const cols=t.metrics.map(c=>[c.name,label(c)]);options('metric',cols);options('ymetric',cols);options('param',t.parameters.map(c=>[c.name,label(c)]));$('tmin').value='';$('tmax').value='';samples();distribution();sensitivity()}
function samples(){const t=test();const a=t.traces.filter(x=>x.name===$('signal').value);options('sample',[...(a.length?[['all','All exported traces']]:[]),...a.map(x=>[String(x.sample_id),'Sample '+x.sample_id])]);signals()}
function signals(){const t=test();let a=t.traces.filter(x=>x.name===$('signal').value&&($('sample').value==='all'||String(x.sample_id)===$('sample').value));if(!a.length){empty('signalplot','No exported signal for this test.');$('signalnote').textContent='';return}const first=a[0];a=a.filter(x=>x.unit===first.unit&&x.time_unit===first.time_unit);const xb=range(a.flatMap(x=>x.time));for(const [id,i] of [['tmin',0],['tmax',1]])if($(id).value!==''&&finite(Number($(id).value)))xb[i]=Number($(id).value);if(xb[0]>=xb[1]){empty('signalplot','Invalid time range.');return}const visible=a.flatMap(x=>x.values.filter((v,i)=>x.time[i]>=xb[0]&&x.time[i]<=xb[1]));plot('signalplot',xb,range(visible.length?visible:a.flatMap(x=>x.values)),`Time [${first.time_unit||'unspecified'}]`,label(first),(g,X,Y)=>a.forEach((s,i)=>path(g,X,Y,s.time,s.values,colors[i%colors.length],a.length>1?.62:1)));$('signalnote').textContent=`${a.length} exported trace(s) · ${a.reduce((n,x)=>n+x.time.length,0)} preview points of ${a.reduce((n,x)=>n+x.original_count,0)} original points. Units must match to overlay.`}
function distribution(){const t=test(),c=t.metrics.find(c=>c.name===$('metric').value),v=c?values(t,c).sort((a,b)=>a-b):[];if(!v.length){cards('stats',[]);empty('hist','No finite successful sample metrics.');empty('cdf','No distribution available.');$('distnote').textContent='';return}const n=v.length,avg=v.reduce((a,b)=>a+b,0)/n,p=q=>v[Math.ceil(q*n)-1],sd=n>1?Math.sqrt(v.reduce((a,b)=>a+(b-avg)**2,0)/(n-1)):null;cards('stats',[['Finite samples',`${n}/${t.sample_count}`],['Mean',fmt(avg)],['Sample std',fmt(sd)],['P50',fmt(p(.5))],['P95',fmt(p(.95))],['Maximum',fmt(v[n-1])]]);let bins=Math.max(3,Math.min(100,Math.trunc(Number($('bins').value)||20))),xb=range(v),dx=(xb[1]-xb[0])/bins,counts=Array(bins).fill(0);for(const x of v)counts[Math.max(0,Math.min(bins-1,Math.floor((x-xb[0])/dx)))]++;plot('hist',xb,[0,Math.max(1,...counts)],label(c),'Count',(g,X,Y)=>counts.forEach((k,i)=>g.append(el('rect',{x:X(xb[0]+i*dx)+1,y:Y(k),width:Math.max(1,X(xb[0]+dx)-X(xb[0])-2),height:Y(0)-Y(k),fill:'#397db6',rx:1}))));plot('cdf',xb,[0,1],label(c),'Empirical CDF',(g,X,Y)=>{let x=[xb[0]],y=[0];for(let i=0;i<n;i++){x.push(v[i],v[i]);y.push(i/n,(i+1)/n)}path(g,X,Y,x,y,'#0e8a79')});$('distnote').textContent=`Exploratory statistics of ${n} finite successful observations; ${t.sample_count-n} excluded. Nearest-rank percentiles. These are not the formal verification aggregates when observations are missing.`}
function sensitivity(){const t=test(),a=t.parameters.find(x=>x.name===$('param').value),b=t.metrics.find(x=>x.name===$('ymetric').value);const xy=a&&b?a.values.map((x,i)=>[x,b.values[i],i+1]).filter(([x,y,i])=>t.status[i-1]==='OK'&&finite(x)&&finite(y)):[];if(!xy.length){empty('scatter','No paired Monte Carlo parameter and metric values.');$('corr').textContent='';return}const n=xy.length, mx=xy.reduce((s,p)=>s+p[0],0)/n,my=xy.reduce((s,p)=>s+p[1],0)/n;let xx=0,yy=0,xyc=0;for(const [x,y] of xy){xx+=(x-mx)**2;yy+=(y-my)**2;xyc+=(x-mx)*(y-my)}const r=xx>0&&yy>0?xyc/Math.sqrt(xx*yy):null;const stride=Math.max(1,Math.ceil(n/5000));plot('scatter',range(xy.map(p=>p[0])),range(xy.map(p=>p[1])),label(a),label(b),(g,X,Y)=>xy.forEach(([x,y,i],j)=>{if(j%stride)return;const c=el('circle',{cx:X(x),cy:Y(y),r:3,fill:'#245d9b',opacity:.65});c.append(el('title',{},`Sample ${i}: ${fmt(x)}, ${fmt(y)}`));g.append(c)}));$('corr').textContent=`Pearson r = ${fmt(r)} · ${n} valid pairs · ${Math.ceil(n/stride)} points displayed. Not a causal sensitivity measure.`}
options('test',data.tests.map(t=>[t.test_id,t.test_id+' — '+(t.title||'')]));$('test').onchange=setup;$('signal').onchange=samples;for(const id of ['sample','tmin','tmax'])$(id).onchange=signals;for(const id of ['metric','bins'])$(id).onchange=distribution;for(const id of ['param','ymetric'])$(id).onchange=sensitivity;if(data.tests.length)setup();else for(const id of ['signalplot','hist','cdf','scatter'])empty(id,'No archived test results.');
'''

if __name__ == '__main__': main()
