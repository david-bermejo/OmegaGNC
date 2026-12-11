"""Read-only interactive view of the archived StrictDoc semantic graph."""
import json
from collections import defaultdict, deque
from hashlib import sha256

KINDS = ('REQUIREMENT', 'CRITERION', 'TEST_CASE', 'DESIGN_ELEMENT')
ROLES = ('Derives', 'Verifies', 'Evaluates', 'AllocatedFrom')


def graph_data(nodes, tables):
    """Use actual archived node identities and relations; never infer links."""
    coverage = {r['requirement_id']: r.get('verification_status') for r in tables['Coverage']}
    by_test = defaultdict(list)
    by_criterion = defaultdict(list)
    for r in tables['RVM']:
        if r.get('test_id'):
            by_test[r['test_id']].append(r)
        if r.get('criterion_id') and r.get('test_purpose') == 'Verification':
            by_criterion[r['criterion_id']].append(r)

    def verdict(rows):
        statuses = {r.get('check_status') for r in rows}
        if not rows:
            return 'NOT_PLANNED'
        if 'PASS' in statuses and statuses <= {'PASS', 'NOT_RUN', 'NOT_PLANNED', 'PARTIAL'} and len(statuses)>1:
            return 'PARTIAL'
        for status in ('ERROR', 'FAIL', 'PARTIAL', 'NOT_RUN', 'NOT_PLANNED'):
            if status in statuses:
                return status
        return 'PASS' if statuses == {'PASS'} else 'UNKNOWN'

    def counts(rows):
        return {s: sum(r.get('check_status') == s for r in rows)
                for s in ('PASS', 'FAIL', 'ERROR', 'NOT_RUN', 'NOT_PLANNED')}

    edges = set()
    unresolved = []
    for uid, node in nodes.items():
        for rel in node.get('RELATIONS', []):
            if rel.get('TYPE') != 'Parent' or rel.get('ROLE') not in ROLES:
                continue
            target = rel.get('VALUE')
            if target not in nodes:
                unresolved.append({'source': uid, 'target': target, 'role': rel['ROLE']})
                continue
            # Display parent -> child (inverse of the StrictDoc declaration).
            edges.add((target, uid, rel['ROLE']))
    # Layer requirements by actual derivation, with a bounded cycle-safe pass.
    reqs = {uid for uid, n in nodes.items() if n['kind'] == 'REQUIREMENT'}
    children = defaultdict(list)
    indegree = dict.fromkeys(reqs, 0)
    for a, b, role in sorted(edges):
        if role == 'Derives' and a in reqs and b in reqs:
            children[a].append(b)
            indegree[b] += 1
    depth = dict.fromkeys(reqs, 0)
    queue = deque(sorted(u for u in reqs if not indegree[u]))
    while queue:
        a = queue.popleft()
        for b in children[a]:
            depth[b] = max(depth[b], depth[a] + 1)
            indegree[b] -= 1
            if not indegree[b]:
                queue.append(b)
    max_depth = max((min(v, 4) for v in depth.values()), default=0)
    result = []
    for uid, n in sorted(nodes.items()):
        kind = n['kind']
        if kind not in KINDS:
            continue
        fields = {k: v for k, v in n.items() if k not in ('kind', 'RELATIONS')}
        rows = by_test[uid] if kind == 'TEST_CASE' else by_criterion[uid] if kind == 'CRITERION' else []
        status = (coverage.get(uid, 'UNKNOWN') if kind == 'REQUIREMENT' else
                  verdict(rows) if kind in ('TEST_CASE', 'CRITERION') else 'DECLARED')
        title = n.get('TITLE') or n.get('METRIC') or uid
        result.append({'id': uid, 'kind': kind, 'title': title, 'fields': fields,
                       'status': status, 'counts': counts(rows),
                       'column': min(depth[uid], 4) if kind == 'REQUIREMENT' else max_depth + (2 if kind == 'TEST_CASE' else 1),
                       'anchor': 'id-' + sha256(uid.encode('utf-8')).hexdigest()[:24]})
    return {'nodes': result, 'edges': [{'parent': a, 'child': b, 'role': r} for a,b,r in sorted(edges)],
            'unresolved': unresolved, 'derivation_cycle': any(indegree.values())}


def render_graph(nodes, tables):
    data = graph_data(nodes, tables)
    # Escape script end tags and HTML parser special characters, not just quotes.
    payload = json.dumps(data, ensure_ascii=True, allow_nan=False).replace('<', '\\u003c').replace('>', '\\u003e').replace('&', '\\u0026')
    return GRAPH_HTML + '<script type="application/json" id="thread-data">' + payload + '</script>'


GRAPH_HTML = '''<div class="thread-toolbar">
<label>Find element <input id="thread-search" type="search" placeholder="UID or title"></label>
<label>View <select id="thread-mode"><option value="all">Full graph</option><option value="neighbors">Related neighborhood</option><option value="impact">Potential semantic impact</option></select></label>
<label>Depth <select id="thread-depth"><option>1</option><option selected>2</option><option>3</option><option>4</option></select></label>
<button id="thread-reset" type="button">Reset</button></div>
<div class="thread-toolbar thread-types" id="thread-types"></div>
<div class="thread-summary"><span id="thread-count" aria-live="polite"></span><span>Arrows: parent → child · click a node for details</span></div>
<div id="thread-warning" class="notice" hidden></div>
<div class="thread-layout"><div class="thread-canvas"><div class="thread-zoom"><button id="thread-minus" type="button" aria-label="Zoom out">−</button><button id="thread-plus" type="button" aria-label="Zoom in">+</button><button id="thread-fit" type="button">Fit</button></div><div id="thread-scroll" tabindex="0" aria-label="Scrollable digital thread graph"><svg id="thread-svg" role="group" aria-label="Requirements traceability graph" xmlns="http://www.w3.org/2000/svg"></svg></div></div><aside class="thread-detail" id="thread-detail" aria-live="polite"><h3>Element inspector</h3><p>Select a node to explore its specification and relations.</p></aside></div>
<div class="thread-legend"><span class="r">Requirement</span><span class="c">Criterion</span><span class="t">Test case</span><span class="d">Design element</span><span>Dashed edge: design allocation</span></div><p class="muted-text">Historical semantic graph only. Potential impact is advisory, not a current audit or authorization to reuse evidence. Technical file dependencies are not represented here.</p>'''

GRAPH_CSS = '''
.thread-toolbar{display:flex;gap:12px;flex-wrap:wrap;align-items:end;margin:12px 0}.thread-toolbar label{display:grid;gap:4px;color:var(--muted);font-size:11px;font-weight:650}.thread-toolbar input,.thread-toolbar select,.thread-toolbar button,.thread-zoom button,.thread-detail button{font:inherit;font-size:12px;color:var(--ink);background:white;border:1px solid #c8d3df;border-radius:6px;padding:8px 10px}.thread-toolbar input{width:min(230px,70vw)}.thread-toolbar button,.thread-zoom button,.thread-detail button{cursor:pointer}.thread-types label{display:flex;align-items:center;font-size:12px;gap:5px}.thread-types input{width:auto;accent-color:var(--blue)}.thread-summary{display:flex;justify-content:space-between;flex-wrap:wrap;gap:8px;font-size:11px;color:var(--muted);margin:8px 0}.thread-layout{display:grid;grid-template-columns:minmax(0,1fr) 260px;gap:12px}.thread-canvas,.thread-detail{border:1px solid var(--line);border-radius:8px;min-width:0;background:#f8fafc}.thread-canvas{position:relative}.thread-zoom{display:flex;gap:4px;padding:8px;justify-content:flex-end;border-bottom:1px solid var(--line)}.thread-zoom button{padding:4px 10px}#thread-scroll{overflow:auto;height:540px;overscroll-behavior:contain;background-image:radial-gradient(#dbe4ed 0.7px,transparent 0.7px);background-size:16px 16px}#thread-svg{display:block;max-width:none;user-select:none}.thread-detail{padding:14px;max-height:582px;overflow:auto;overflow-wrap:anywhere}.thread-detail h3{margin:0 0 8px}.thread-detail dl{margin:12px 0}.thread-detail dt{font-size:10px;font-weight:700;letter-spacing:.5px;color:var(--muted);text-transform:uppercase;margin-top:8px}.thread-detail dd{margin:0;font-size:12px;white-space:pre-wrap}.thread-detail .relation-list{display:grid;gap:5px;margin:6px 0}.thread-detail .relation-list button{text-align:left;padding:5px 7px;font-size:11px}.thread-detail .jump{display:block;margin:10px 0;font-weight:650}.thread-legend{display:flex;flex-wrap:wrap;gap:12px;margin:12px 0;font-size:11px;color:var(--muted)}.thread-legend span:before{content:'';display:inline-block;width:9px;height:9px;border-radius:2px;margin-right:5px;background:#a0aec0}.thread-legend .r:before{background:#245d9b}.thread-legend .c:before{background:#0d8075}.thread-legend .t:before{background:#7655a4}.thread-legend .d:before{background:#a46b27}.thread-node{cursor:pointer;outline:none}.thread-node:focus rect.thread-card,.thread-node:hover rect.thread-card{stroke-width:2.4}.thread-node text{pointer-events:none}.thread-card{filter:drop-shadow(0 1px 1px #17263a12)}#thread-warning[hidden]{display:none}@media(max-width:1550px){.thread-layout{grid-template-columns:minmax(0,1fr)}.thread-detail{max-height:430px}#thread-scroll{height:490px}}@media(max-width:600px){#thread-scroll{height:400px}.thread-toolbar{gap:7px}.thread-detail{max-height:none}}@media print{.thread-toolbar,.thread-zoom{display:none}#thread-scroll{height:auto}.thread-detail{max-height:none}}
'''

GRAPH_JS = r'''
(()=>{
const data=JSON.parse(document.getElementById('thread-data').textContent), $=id=>document.getElementById(id);
const svg=$('thread-svg'), scroll=$('thread-scroll'), mode=$('thread-mode'), depth=$('thread-depth'), query=$('thread-search'), detail=$('thread-detail');
const kinds={REQUIREMENT:['Requirement','#245d9b','#edf4fd'],CRITERION:['Criterion','#0d8075','#e7f6f2'],TEST_CASE:['Test case','#7655a4','#f2edf9'],DESIGN_ELEMENT:['Design element','#a46b27','#fff4e5']};
const nodes=new Map(data.nodes.map(n=>[n.id,n])), edges=data.edges.filter(e=>nodes.has(e.parent)&&nodes.has(e.child));
const children=new Map(), parents=new Map();
function put(map,key,e){if(!map.has(key))map.set(key,[]);map.get(key).push(e)}
for(const e of edges){put(children,e.parent,e);put(parents,e.child,e)}
let selected=null, zoom=1, dimensions=[960,450];const enabled=new Set(Object.keys(kinds));
const NS='http://www.w3.org/2000/svg';
function el(name,attrs={},text){const a=document.createElementNS(NS,name);for(const [k,v] of Object.entries(attrs))a.setAttribute(k,v);if(text!==undefined)a.textContent=text;return a}
function dom(name,text,cls){const a=document.createElement(name);if(text!==undefined)a.textContent=text;if(cls)a.className=cls;return a}
function closure(start,both,levels){let seen=new Set(start),front=[...start];for(let i=0;front.length&&i<levels;i++){const next=[];for(const uid of front){const adjacent=(children.get(uid)||[]).map(e=>e.child);if(both)adjacent.push(...(parents.get(uid)||[]).map(e=>e.parent));for(const v of adjacent)if(!seen.has(v)){seen.add(v);next.push(v)}}front=next}return seen}
function scope(){if(!selected||mode.value==='all')return new Set(nodes.keys());if(mode.value==='neighbors')return closure([selected],true,Number(depth.value));const start=[selected];if(nodes.get(selected).kind==='DESIGN_ELEMENT')start.push(...(parents.get(selected)||[]).filter(e=>e.role==='AllocatedFrom').map(e=>e.parent));return closure(start,false,Infinity)}
function choose(id,focus=false){selected=id;if(focus){mode.value='neighbors';query.value='';enabled.add(nodes.get(id).kind);syncTypes()}render();if(focus)$('thread-scroll').scrollTo({left:0,top:0});}
function syncTypes(){for(const i of $('thread-types').querySelectorAll('input'))i.checked=enabled.has(i.value)}
for(const [k,[label]] of Object.entries(kinds)){const l=dom('label'), input=dom('input');input.type='checkbox';input.value=k;input.checked=true;input.addEventListener('change',()=>{if(input.checked)enabled.add(k);else enabled.delete(k);render()});l.append(input,document.createTextNode(label));$('thread-types').append(l)}
function inspect(){detail.replaceChildren(dom('h3','Element inspector'));if(!selected){detail.append(dom('p','Select a node to explore its specification and relations.'));return}const n=nodes.get(selected);detail.append(dom('div',kinds[n.kind][0],'eyebrow'),dom('h3',n.id),dom('p',n.title));const a=dom('a','Open specification row','jump');a.href='#'+n.anchor;detail.append(a);const buttons=dom('div',undefined,'relation-list');for(const [label,m] of [['Show related elements','neighbors'],['Show potential impact','impact']]){const b=dom('button',label);b.type='button';b.onclick=()=>{mode.value=m;query.value='';render();scroll.scrollTo(0,0)};buttons.append(b)}detail.append(buttons);const dl=dom('dl');function field(k,v){if(v===null||v===undefined||v==='')return;dl.append(dom('dt',k),dom('dd',typeof v==='object'?JSON.stringify(v):String(v)))}field('Historical status',n.status);if(n.kind==='CRITERION'||n.kind==='TEST_CASE')field('Check counts',Object.entries(n.counts).map(([k,v])=>`${k}: ${v}`).join(' · '));for(const [k,v] of Object.entries(n.fields))if(k!=='UID'&&k!=='TITLE')field(k,v);detail.append(dl);for(const [label,rels,to] of [['Parent links',parents.get(n.id)||[],'parent'],['Child links',children.get(n.id)||[],'child']]){detail.append(dom('h3',label+' ('+rels.length+')'));const list=dom('div',undefined,'relation-list');for(const e of rels){const b=dom('button',`${e.role} · ${e[to]}`);b.type='button';b.onclick=()=>choose(e[to],true);list.append(b)}detail.append(list)}}
function size(){svg.setAttribute('width',dimensions[0]*zoom);svg.setAttribute('height',dimensions[1]*zoom);scroll.style.height=scroll.clientWidth<600?'400px':`${Math.min(740,Math.max(350,Math.ceil(dimensions[1]*zoom)+12))}px`}
function fit(){zoom=Math.min(1,Math.max(0.25,scroll.clientWidth/dimensions[0]));size()}
function render(){depth.disabled=mode.value!=='neighbors';const allowed=scope();const q=query.value.trim().toLowerCase();let visible=data.nodes.filter(n=>allowed.has(n.id)&&enabled.has(n.kind)&&(!q||(n.id+' '+n.title).toLowerCase().includes(q)));const allCount=visible.length;const warning=[];if(data.unresolved.length)warning.push(`${data.unresolved.length} unresolved archived links (not drawn).`);if(data.derivation_cycle)warning.push('Derivation cycle detected; layered placement may be approximate.');if(visible.length>250){visible=visible.slice(0,250);warning.push('Showing first 250 matching nodes; narrow the search or focus a neighborhood.')}if(!visible.length)warning.push('No matching archived nodes.');if(mode.value!=='all'&&!selected)warning.push('Select a node to focus this view.');$('thread-warning').textContent=warning.join(' ');$('thread-warning').hidden=!warning.length;const shown=new Set(visible.map(n=>n.id)),links=edges.filter(e=>shown.has(e.parent)&&shown.has(e.child));$('thread-count').textContent=`${visible.length}/${nodes.size} nodes · ${links.length}/${edges.length} links${allCount>250?' · limited':''}`;
svg.replaceChildren();const groups=new Map();for(const n of visible){if(!groups.has(n.column))groups.set(n.column,[]);groups.get(n.column).push(n)}const cols=[...groups.keys()].sort((a,b)=>a-b);const pos=new Map();const W=200,H=57,DX=246,DY=76;const maxRows=Math.max(1,...[...groups.values()].map(g=>g.length));dimensions=[Math.max(400,cols.length*DX+16),Math.max(370,maxRows*DY+70)];svg.setAttribute('viewBox',`0 0 ${dimensions[0]} ${dimensions[1]}`);const defs=el('defs');for(const [id,color] of [['arrow','#8296ad'],['selected-arrow','#245d9b']]){const m=el('marker',{id:'thread-'+id,viewBox:'0 0 10 10',refX:9,refY:5,markerWidth:6,markerHeight:6,orient:'auto-start-reverse'});m.append(el('path',{d:'M0 0L10 5L0 10z',fill:color}));defs.append(m)}svg.append(defs);
for(const [i,c] of cols.entries()){const group=groups.get(c).sort((a,b)=>(a.kind==='DESIGN_ELEMENT')-(b.kind==='DESIGN_ELEMENT')||a.id.localeCompare(b.id));const x=22+i*DX;const title=group.every(n=>n.kind==='REQUIREMENT')?`REQUIREMENTS · L${c+1}`:group.every(n=>n.kind==='TEST_CASE')?'TEST CASES':'CRITERIA / DESIGN';svg.append(el('text',{x,y:24,fill:'#52647a','font-size':11,'font-weight':700,'letter-spacing':'.6'},title));let y=42+(maxRows-group.length)*DY/2;for(const n of group){pos.set(n.id,[x,y]);y+=DY}}
for(const e of links){const [x1,y1]=pos.get(e.parent),[x2,y2]=pos.get(e.child),same=x1===x2,forward=x2>x1;const a=x1+(forward||same?W:0),b=x2+(forward?0:W),ya=y1+H/2,yb=y2+H/2;const mid=same?x1+W+28:(a+b)/2;const active=e.parent===selected||e.child===selected;const path=el('path',{d:`M${a} ${ya} C${mid} ${ya},${mid} ${yb},${b} ${yb}`,fill:'none',stroke:active?'#245d9b':'#8296ad','stroke-width':active?2:1.15,'stroke-opacity':selected&&!active?.32:.85,'marker-end':`url(#thread-${active?'selected-arrow':'arrow'})`});if(e.role==='AllocatedFrom')path.setAttribute('stroke-dasharray','5 4');path.append(el('title',{},`${e.child} ${e.role} ${e.parent}`));svg.append(path)}
const trim=(v,n)=>String(v).length>n?String(v).slice(0,n-1)+'…':String(v);for(const n of visible){const [x,y]=pos.get(n.id),[label,color,bg]=kinds[n.kind],on=n.id===selected;const g=el('g',{class:'thread-node',transform:`translate(${x} ${y})`,tabindex:0,role:'button','aria-label':`${n.id} ${n.title} ${n.status}`,'data-uid':n.id,'aria-pressed':String(on)});g.append(el('rect',{class:'thread-card',width:W,height:H,rx:7,fill:bg,stroke:on?color:'#d4dfe9','stroke-width':on?2.5:1}));g.append(el('rect',{width:4,height:H-10,x:3,y:5,rx:2,fill:color}));g.append(el('text',{x:13,y:16,fill:color,'font-size':10.5,'font-weight':750},trim(n.id,27)));g.append(el('text',{x:13,y:33,fill:'#17263a','font-size':11.5,'font-weight':600},trim(n.title,29)));const statusColor=n.status==='PASS'?'#146c48':n.status==='FAIL'||n.status==='ERROR'?'#a12c3b':'#52647a';g.append(el('text',{x:13,y:48,fill:statusColor,'font-size':9.5},n.status.replaceAll('_',' ')));g.append(el('title',{},`${label} · ${n.id}\n${n.title}\n${n.status}`));g.addEventListener('click',()=>choose(n.id));g.addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();choose(n.id);[...svg.querySelectorAll('.thread-node')].find(a=>a.dataset.uid===n.id)?.focus()}});svg.append(g)}
size();inspect()}
for(const c of [mode,depth,query])c.addEventListener('input',()=>{render();scroll.scrollTo(0,0)});$('thread-reset').onclick=()=>{selected=null;mode.value='all';query.value='';for(const k of Object.keys(kinds))enabled.add(k);syncTypes();render();fit();scroll.scrollTo(0,0)};$('thread-plus').onclick=()=>{zoom=Math.min(2,zoom*1.25);size()};$('thread-minus').onclick=()=>{zoom=Math.max(.35,zoom/1.25);size()};$('thread-fit').onclick=fit;
render();fit();if(scroll.clientWidth<600){zoom=Math.max(.8,zoom);size()}
})();
'''
