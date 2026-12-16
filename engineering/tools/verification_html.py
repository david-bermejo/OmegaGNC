"""Generate a standalone, read-only HTML view of an archived V&V campaign."""
import argparse
import hashlib
import html
import math
from pathlib import Path
import tempfile

from openpyxl import load_workbook
from verification_audit import read_json, verify_integrity, nodes_from_export
from verification_provenance import sha256
from digital_thread import render_graph, GRAPH_CSS, GRAPH_JS

SHEETS = {
    'Summary': {'indicator', 'numerator', 'denominator', 'percent'},
    'Coverage': {'requirement_id', 'requirement_status', 'verification_status'},
    'RVM': {'requirement_id', 'criterion_id', 'test_id', 'test_purpose', 'metric', 'operator', 'limit', 'unit', 'value', 'check_status'},
    'Results': {'requirement_id', 'criterion_id', 'test_id', 'status'},
    'Requirements': {'requirement_id', 'title', 'statement', 'status'},
    'Criteria': {'criterion_id', 'requirement_id', 'metric', 'operator', 'limit', 'unit'},
    'TestCases': {'test_id', 'title', 'purpose', 'model', 'scenario', 'evaluator'},
    'Traceability': {'source_id', 'target_id', 'role'},
}
STATUS = {'PASS': 'pass', 'FAIL': 'fail', 'ERROR': 'fail', 'PARTIAL': 'warn', 'NOT_RUN': 'muted', 'NOT_PLANNED': 'muted', 'RETIRED': 'muted', 'UNCHANGED_CLEAN': 'pass', 'UNCHANGED_DIRTY': 'warn', 'Draft': 'warn', 'Approved': 'pass', 'Retired': 'muted'}


def esc(value):
    return html.escape(str(value), quote=True)


def fmt(value):
    if value is None or (isinstance(value, float) and not math.isfinite(value)):
        return '—'
    if isinstance(value, float):
        return format(value, '.15g')
    return str(value)


def anchor(uid):
    return 'id-' + hashlib.sha256(str(uid).encode('utf-8')).hexdigest()[:24]


def read_tables(filename):
    book = load_workbook(filename, read_only=True, data_only=True)
    tables = {}
    try:
        for sheet, required in SHEETS.items():
            if sheet not in book.sheetnames:
                raise ValueError(f'Missing workbook sheet: {sheet}')
            rows = iter(book[sheet].values)
            headers = next(rows, ())
            if not required <= set(headers) or len(set(headers)) != len(headers):
                raise ValueError(f'Invalid columns in {sheet}')
            tables[sheet] = [dict(zip(headers, row)) for row in rows if any(v is not None for v in row)]
    finally:
        book.close()
    return tables


def pill(value):
    return f'<span class="pill {STATUS.get(value, "muted")}">{esc(fmt(value)).replace("_", " ")}</span>'


def table(rows, columns, key=None, links=None, filters=False):
    links = links or set()
    heading = ''.join(f'<th scope="col">{esc(col.replace("_", " "))}</th>' for col in columns)
    body = []
    for row in rows:
        uid = row.get(key) if key else None
        attrs = f' id="{anchor(uid)}"' if uid else ''
        status = row.get('check_status', row.get('verification_status', row.get('status', '')))
        attrs += f' data-status="{esc(status or "")}" data-purpose="{esc(row.get("test_purpose") or row.get("purpose") or "")}"'
        cells = []
        for col in columns:
            val = row.get(col)
            if col in ('check_status', 'verification_status', 'requirement_status', 'status'):
                content = pill(val)
            elif val is not None and val != '' and col in links and col != key:
                content = f'<a href="#{anchor(val)}">{esc(fmt(val))}</a>'
            else:
                content = esc(fmt(val))
            cells.append(f'<td>{content}</td>')
        body.append(f'<tr{attrs}>' + ''.join(cells) + '</tr>')
    controls = ''
    if filters:
        controls = '''<div class="filters"><label>Search <input type="search" placeholder="Filter by ID, metric, text…"></label><label>Status <select class="status"><option value="">All</option></select></label><label>Purpose <select class="purpose"><option value="">All</option></select></label><span class="count" aria-live="polite"></span></div>'''
    return '<div class="table-block">' + controls + '<div class="table-scroll"><table><thead><tr>' + heading + '</tr></thead><tbody>' + ''.join(body) + '</tbody></table></div></div>'


CSS = '''
:root{color-scheme:light;--bg:#f1f4f8;--panel:#fff;--ink:#17263a;--muted:#52647a;--line:#dce4ed;--nav:#14263d;--blue:#245d9b;--green:#146c48;--red:#a12c3b;--amber:#8b5a13}*{box-sizing:border-box}html{scroll-behavior:smooth;scroll-padding-top:20px}body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.5 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}a{color:var(--blue);text-decoration:none}a:hover{text-decoration:underline}nav{width:224px;position:fixed;inset:0 auto 0 0;background:var(--nav);color:#eaf1f9;padding:30px 20px;overflow:auto}nav .logo{font-size:23px;font-weight:750;letter-spacing:-.8px}nav small{display:block;color:#aabed3;margin:4px 0 28px}nav a{display:block;color:#d4e3f2;padding:10px 8px;border-radius:6px}nav a:hover{background:#263e59;text-decoration:none}main{margin-left:224px;padding:34px clamp(18px,3vw,48px) 60px;max-width:1800px}header{margin-bottom:24px}.eyebrow{font-size:11px;letter-spacing:1.6px;text-transform:uppercase;font-weight:750;color:var(--blue)}h1{font-size:36px;line-height:1.12;letter-spacing:-1.3px;margin:9px 0}h2{font-size:21px;letter-spacing:-.45px;margin:0 0 13px}h3{font-size:15px;margin:0 0 6px}p{margin:5px 0 12px;color:var(--muted)}code{font:12px ui-monospace,Consolas,monospace;overflow-wrap:anywhere}section{margin-top:24px;background:var(--panel);border:1px solid var(--line);border-radius:11px;padding:22px;scroll-margin-top:16px}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px}.card{padding:16px;border:1px solid var(--line);border-radius:8px;background:#fff}.card strong{display:block;font-size:30px;line-height:1.1;letter-spacing:-.8px;margin:7px 0;font-variant-numeric:tabular-nums}.card small,.muted-text{color:var(--muted)}.meta{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px;margin:14px 0}.meta div{border-top:1px solid var(--line);padding-top:10px;overflow-wrap:anywhere}.meta b{display:block;color:var(--muted);font-size:11px;text-transform:uppercase;letter-spacing:.5px}.notice{border-left:3px solid #ca983e;background:#fff8e9;padding:12px 15px;color:#604718;border-radius:4px;margin:12px 0}.pill{display:inline-block;font-size:11px;font-weight:700;letter-spacing:.2px;padding:3px 8px;border-radius:5px;white-space:nowrap}.pass{background:#e2f3e9;color:var(--green)}.fail{background:#fbe8eb;color:var(--red)}.warn{background:#fbefd9;color:var(--amber)}.muted{background:#edf1f5;color:#516176}.progress{height:8px;background:#e7edf4;border-radius:5px;overflow:hidden}.progress span{height:100%;display:block;background:var(--blue);border-radius:5px}.bar-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:14px 26px}.bar-head{display:flex;justify-content:space-between;gap:12px;align-items:end;margin:0 0 5px}.bar-head b{white-space:nowrap;font-variant-numeric:tabular-nums}.bar-caption{font-size:12px;color:var(--muted);margin:3px 0}.table-scroll{overflow:auto;max-height:620px;border:1px solid var(--line);border-radius:7px}table{border-collapse:separate;border-spacing:0;width:100%;font-size:12px}th,td{text-align:left;padding:10px 12px;border-bottom:1px solid var(--line);vertical-align:top}th{position:sticky;top:0;background:#eaf0f6;color:#41546c;font-size:11px;text-transform:uppercase;letter-spacing:.3px;white-space:nowrap;z-index:1}td{min-width:72px;max-width:440px;overflow-wrap:anywhere}td:first-child{font-weight:650;white-space:nowrap}tr:last-child td{border-bottom:0}tbody tr:nth-child(even){background:#f8fafc}tbody tr:target{outline:2px solid var(--blue);outline-offset:-2px;background:#e1efff}tr[hidden]{display:none}.filters{display:flex;align-items:end;gap:12px;flex-wrap:wrap;margin:12px 0}.filters label{font-size:11px;color:var(--muted);display:grid;gap:4px;font-weight:600}.filters label[hidden]{display:none}.filters input,.filters select{border:1px solid #c8d3df;border-radius:6px;padding:8px 10px;background:white;color:var(--ink);font:inherit;font-size:13px}.filters input{width:min(280px,70vw)}.count{font-size:12px;color:var(--muted);margin-left:auto;padding:7px 0}footer{margin-top:30px;font-size:12px;color:var(--muted)}@media(max-width:850px){nav{position:static;width:auto;padding:16px 20px;display:flex;align-items:center;gap:10px;flex-wrap:wrap}nav small{display:none}nav a{font-size:12px;padding:5px}main{margin:0;padding:24px 12px 40px}h1{font-size:29px}section{padding:16px}.cards{grid-template-columns:repeat(2,minmax(0,1fr))}}@media print{nav,.filters{display:none}main{margin:0;padding:0}section{break-inside:avoid}.table-scroll{max-height:none;overflow:visible}th{position:static}body{background:white}}
'''
JS = '''
for(const block of document.querySelectorAll('.table-block')){
 const input=block.querySelector('input'); if(!input)continue;
 const rows=[...block.querySelectorAll('tbody tr')];const status=block.querySelector('.status');const purpose=block.querySelector('.purpose');
 for(const [select,field] of [[status,'status'],[purpose,'purpose']]){for(const value of [...new Set(rows.map(r=>r.dataset[field]).filter(Boolean))].sort()){const opt=document.createElement('option');opt.value=value;opt.textContent=value.replaceAll('_',' ');select.append(opt)}if(select.options.length===1)select.parentElement.hidden=true;}
 const update=()=>{let n=0;const q=input.value.toLowerCase();for(const r of rows){const show=r.textContent.toLowerCase().includes(q)&&(!status.value||r.dataset.status===status.value)&&(!purpose.value||r.dataset.purpose===purpose.value);r.hidden=!show;n+=Number(show)}block.querySelector('.count').textContent=`${n} / ${rows.length} rows`;};
 for(const control of [input,status,purpose])control.addEventListener('input',update);block.resetFilters=()=>{input.value='';status.value='';purpose.value='';update()};update();
}
function reveal(){const target=document.getElementById(location.hash.slice(1));if(!target)return;const block=target.closest('.table-block');if(block?.resetFilters)block.resetFilters();target.scrollIntoView({block:'center'});}
window.addEventListener('hashchange',reveal);if(location.hash)reveal();
'''


def render(tables, manifest, manifest_hash, nodes, demo=False):
    cov, rvm, tests = tables['Coverage'], tables['RVM'], tables['TestCases']
    active = [r for r in cov if r['requirement_status'] != 'Retired']
    required = [r for r in rvm if r['test_purpose'] == 'Verification' and r.get('requirement_status') != 'Retired']
    diag = [r for r in rvm if r['test_purpose'] == 'Diagnostic' and r.get('requirement_status') != 'Retired']
    def counts(rows):
        return sum(r['check_status'] == 'PASS' for r in rows), sum(r['check_status'] in ('PASS', 'FAIL') for r in rows)
    vp, vv = counts(required); dp, dv = counts(diag)
    direct = sum(r['verification_status'] == 'PASS' for r in active)
    executed = {r['test_id'] for r in tables['Results']}
    cards = [('Direct checks passed', f'{direct}/{len(active)}', 'Active requirements'), ('Verification verdicts', f'{vp}/{vv}', f'{len(required)} planned checks'), ('Diagnostic verdicts', f'{dp}/{dv}', f'{len(diag)} planned checks'), ('Tests with results', f'{len(executed)}/{len(tests)}', 'Includes errors')]
    cards_html = ''.join(f'<div class="card"><small>{esc(k)}</small><strong>{esc(v)}</strong><small>{esc(d)}</small></div>' for k,v,d in cards)
    bars = []
    for r in tables['Summary']:
        p = r['percent']; defined = isinstance(p,(int,float)) and math.isfinite(p)
        width = min(100,max(0,p)) if defined else 0
        label = f'{p:.1f}%' if defined else 'N/A'
        bars.append(f'<div><div class="bar-head"><span>{esc(r["indicator"])}</span><b>{label}</b></div><div class="progress"><span style="width:{width:.6f}%"></span></div><div class="bar-caption">{esc(fmt(r["numerator"]))} / {esc(fmt(r["denominator"]))}</div></div>')
    id_links={'requirement_id','criterion_id','test_id','source_id','target_id'}
    design = [{'design_id':uid,'title':n.get('TITLE'),'type':n.get('TYPE'),'artifact':n.get('ARTIFACT')} for uid,n in nodes.items() if n['kind']=='DESIGN_ELEMENT']
    sections = [
        ('overview','Coverage overview','Historical direct verification only. Diagnostic checks are reported separately.',f'<div class="bar-grid">{"".join(bars)}</div>'),
        ('digital-thread','Digital thread','Explore the archived semantic relationships and potential impact.',render_graph(nodes, tables)),
        ('matrix','Requirements verification matrix','One row per planned criterion/test pair, including uncovered and unexecuted requirements.',table(rvm,['requirement_id','criterion_id','test_id','test_purpose','metric','value','operator','limit','unit','numerical_tolerance','check_status','error_message'],links=id_links,filters=True)),
        ('coverage','Requirement status','No automatic closure of parent requirements. Draft requirements are not formal acceptance.',table(cov,['requirement_id','title','requirement_status','verification_method','criteria','planned_checks','executed_checks','failed_checks','error_checks','verification_status'],links=id_links,filters=True)),
        ('requirements','Requirements specification','Exact specification snapshot represented by the archived workbook.',table(tables['Requirements'],['requirement_id','title','statement','status','category','verification_method','document'],key='requirement_id',filters=True)),
        ('criteria','Acceptance criteria','Thresholds and units from the archived specification.',table(tables['Criteria'],['criterion_id','requirement_id','metric','operator','limit','unit'],key='criterion_id',links=id_links,filters=True)),
        ('tests','Test specification','Planned Monte Carlo sample counts and seeds are not measured execution counts.',table(tests,['test_id','title','purpose','model','scenario','evaluator','adapter','sample_count','seed'],key='test_id',filters=True)),
        ('design','Design allocation','Historical declarations only; block resolution is not rechecked by this report.',table(design,['design_id','title','type','artifact'],key='design_id',filters=True)),
        ('trace','Traceability','Navigate to the source or target entity using its persistent identifier.',table(tables['Traceability'],['source_id','role','target_id'],links=id_links,filters=True)),
    ]
    nav=''.join(f'<a href="#{sid}">{esc(title)}</a>' for sid,title,_,_ in sections)
    body=''.join(f'<section id="{sid}"><h2>{esc(title)}</h2><p>{esc(desc)}</p>{content}</section>' for sid,title,desc,content in sections)
    integrity='Synthetic preview — not audited evidence' if demo else 'SHA-256 manifest checked at generation'
    warning='DEMO — illustrative reconstruction, not an actual evidence package.' if demo else 'Historical snapshot. Integrity was checked at generation; current configuration validity has not been assessed. PASS is not formal requirement approval.'
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Engineering Framework | Verification report</title><style>{CSS}{GRAPH_CSS}</style></head><body><nav><div class="logo">Engineering Framework</div><small>ENGINEERING / V&amp;V</small>{nav}</nav><main><header><div class="eyebrow">Digital engineering · verification report</div><h1>Campaign overview</h1><p>Requirements, acceptance checks and traceability in one historical view.</p><div class="notice">{esc(warning)}</div><div class="meta"><div><b>Run ID</b><code>{esc(manifest.get('run_id'))}</code></div><div><b>Source state at execution</b>{pill(manifest.get('source_state'))}</div><div><b>Git commit</b><code>{esc(fmt(manifest.get('git_commit')))}</code></div><div><b>Evidence integrity</b>{esc(integrity)}</div><div><b>Manifest SHA-256</b><code>{esc(manifest_hash)}</code></div></div><div class="cards">{cards_html}</div></header>{body}<footer>Engineering Framework · Generated read-only report. No external assets or network requests. Original evidence remains authoritative.</footer></main><script>{JS}{GRAPH_JS}</script></body></html>'''


def generate(run, output=None):
    run = Path(run).resolve()
    manifest_path = run / 'manifest.json'
    manifest = read_json(manifest_path)
    digest = sha256(manifest_path)
    errors = verify_integrity(run, manifest)
    if errors:
        raise ValueError('Evidence integrity check failed: ' + '; '.join(errors))
    workbook = 'Verification_Report.xlsx'
    if workbook not in manifest['artifacts_sha256']:
        raise ValueError('Workbook is not listed in evidence manifest')
    tables = read_tables(run / workbook)
    nodes = nodes_from_export(read_json(run / 'requirements.json'))
    document = render(tables, manifest, digest, nodes)
    # Detect modifications during report generation before publishing.
    if sha256(manifest_path) != digest or verify_integrity(run, manifest):
        raise ValueError('Evidence changed during report generation')
    output = Path(output or run.parent.parent / 'reports' / run.name / 'index.html').resolve()
    protected = run.parent if run.parent.name == 'runs' else run
    if output.is_relative_to(protected):
        raise ValueError('Report must be stored outside the evidence directory')
    if output.suffix.lower() != '.html':
        raise ValueError('Output must be an HTML file')
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', encoding='utf-8', dir=output.parent, delete=False, suffix='.tmp') as f:
        temp = Path(f.name)
        f.write(document)
    try:
        temp.replace(output)
    finally:
        temp.unlink(missing_ok=True)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run', type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    try:
        print(generate(args.run, args.output))
    except (OSError, ValueError, KeyError) as exc:
        parser.exit(1, f'HTML report failed: {exc}\n')


if __name__ == '__main__':
    main()
