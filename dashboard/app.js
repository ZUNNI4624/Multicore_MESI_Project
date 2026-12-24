const $ = id => document.getElementById(id);
const modes = {system:'tb_multicore_mesi_system', dirty:'tb_dirty_busrdx_e2e',
  coherence:'tb_mesi_coherence', benchmark:'tb_phase3_performance', all:null};
const states = {
  '00':['I · Invalid','#ff7584'], '01':['S · Shared','#61a8ff'],
  '10':['E · Exclusive','#49d69a'], '11':['M · Modified','#ffad54']
};
let info = {}, data = {results:[],frames:[],events:[]}, cursor = 0, playing = false, lastTick = 0;
let mode = 'system', busy = false, pending = false, autoPlay = false;
const escapeHTML = value => String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const hex = value => !value || /[xXzZ-]/.test(value) ? '—' : '0x' + value.toUpperCase();
const visibleFrames = () => mode==='all'||modes[mode]===data.traceSource ? (data.frames||[]) : [];
const frame = () => visibleFrames()[cursor];
const eventsAt = f => f ? (data.events || []).filter(e => e.cycle === f.cycle) : [];
const coreLabel = s => ['Fetch','Decode','Execute','Memory wait','Writeback','PC update','Halted','Request active','Idle'][s] || 'Unknown';
const busName = t => ({'00':'BusRd','01':'BusRdX','10':'BusUpgr'}[t] || 'Bus');
function message(text='') { $('message').textContent=text; $('message').hidden=!text; }
function node(x,y,w,h,title,subtitle,kind,active) {
  return `<g class="block ${kind} ${active?'active':''}"><rect x="${x}" y="${y}" width="${w}" height="${h}" rx="12"/>
    <text x="${x+w/2}" y="${y+30}">${escapeHTML(title)}</text><text class="sub" x="${x+w/2}" y="${y+51}">${escapeHTML(subtitle)}</text></g>`;
}
function edge(path, active) { return `<path class="edge ${active?'active':''}" d="${path}"/>`; }
function drawDiagram() {
  const f=frame(), ev=eventsAt(f), harness=data.traceSource==='tb_mesi_coherence';
  const bus0=ev.some(e=>e.kind==='bus'&&e.core===0), bus1=ev.some(e=>e.kind==='bus'&&e.core===1);
  const mem0=ev.some(e=>e.kind==='memory'&&e.core===0), mem1=ev.some(e=>e.kind==='memory'&&e.core===1);
  const cache0=ev.some(e=>e.kind==='cache'&&e.core===0), cache1=ev.some(e=>e.kind==='cache'&&e.core===1);
  const wb=ev.some(e=>e.kind==='writeback'), mem=ev.find(e=>e.kind==='memory');
  const c0=f?.coreState[0], c1=f?.coreState[1];
  const sub = (s,pc) => s===undefined ? 'Idle' : harness ? coreLabel(s) : `${hex(pc)} · ${s===6?'Halted':s===3?'Waiting':'Running'}`;
  const bus=ev.find(e=>e.kind==='bus');
  $('diagram').classList.toggle('playing',playing);
  $('diagram').innerHTML=`<svg viewBox="0 0 1040 286" role="img" aria-label="Processor, cache, bus and memory activity">
    ${edge('M190 73H231',cache0||bus0||mem0)}${edge('M190 215H231',cache1||bus1||mem1)}
    ${edge('M404 73H439V125H467',bus0)}${edge('M404 215H439V160H467',bus1)}
    ${edge('M404 49H425V19H714V100',mem0)}${edge('M404 239H425V268H714V188',mem1)}
    ${edge('M634 143H665',wb)}${edge('M836 143H867',mem0||mem1||wb)}
    ${node(18,38,172,70,harness?'Cache client 0':'Core 0',sub(c0,f?.pc[0]),'core',f&&c0!==6&&c0!==8)}
    ${node(18,180,172,70,harness?'Cache client 1':'Core 1',sub(c1,f?.pc[1]),'core',f&&c1!==6&&c1!==8)}
    ${node(231,38,173,70,'Cache 0',f?`Line ${f.focus[0]} · ${states[f.lines[0]?.[f.focus[0]]?.state]?.[0]||'Unknown'}`:'Private cache','cache',cache0||bus0||mem0)}
    ${node(231,180,173,70,'Cache 1',f?`Line ${f.focus[1]} · ${states[f.lines[1]?.[f.focus[1]]?.state]?.[0]||'Unknown'}`:'Private cache','cache',cache1||bus1||mem1)}
    ${node(467,108,167,70,'Shared Bus',bus?busName(bus.type):'Coherence','bus',bus0||bus1||wb)}
    ${node(665,108,171,70,'Memory Controller',wb?'Writeback':mem?(mem.write==='1'?'Write request':'Read request'):'Routing','bus',mem0||mem1||wb)}
    ${node(867,108,157,70,'Main Memory',wb?'Writeback':mem?(mem.write==='1'?'Write':'Read'):'Shared store','memory',mem0||mem1||wb)}
    </svg>`;
}
function drawCaches() {
  const f=frame();
  $('caches').innerHTML=[0,1].map(core=>{
    const idx=f?.focus[core], l=f?.lines[core]?.find(x=>x.index===idx);
    const code=l?.state, s=states[code] || ['—','#526982'];
    return `<article class="cache-card" style="--state:${s[1]}"><h3>Cache ${core}</h3><span class="state-pill">${escapeHTML(s[0])}</span>
      <dl><dt>Line</dt><dd>${l?idx:'—'}</dd><dt>Address</dt><dd>${l?.valid?hex(l.address):'—'}</dd>
      <dt>Data</dt><dd>${l?.valid?hex(l.data):'—'}</dd></dl></article>`;
  }).join('');
}
function eventText(e) {
  if(e.kind==='bus') return `${busName(e.type)} · Core ${e.core} · ${hex(e.address)}`;
  if(e.kind==='cache') return `Cache ${e.core} ${e.write==='1'?'write':'read'} ${e.hit==='1'?'hit':'miss'} · ${hex(e.address)}`;
  if(e.kind==='writeback') return `Bus writeback · ${hex(e.address)} · ${hex(e.data)}`;
  return `Cache ${e.core} ${e.write==='1'?'write':'read'} · ${hex(e.address)}`;
}
function drawLog() {
  const f=frame(), list=(data.events||[]).filter(e=>f && e.cycle<=f.cycle).slice().reverse();
  const times=new Map((data.frames||[]).map(x=>[x.cycle,x.time]));
  $('eventCount').textContent=`${list.length} events`;
  $('events').innerHTML=list.length?list.map(e=>`<div class="event"><time>${times.get(e.cycle)??'—'} ns</time><b>${escapeHTML(eventText(e))}</b></div>`).join(''):'<div class="empty">No transactions at this point.</div>';
}
function renderTrace() {
  const n=visibleFrames().length, f=frame();
  $('traceBadge').textContent=n ? `Recorded · ${data.traceSource==='tb_mesi_coherence'?'Cache test harness':data.traceSource==='tb_phase3_performance'?'Dual-core benchmark':'RTL trace'}` : 'Awaiting trace';
  $('time').textContent=f?`${f.time} ns`:'— ns';
  $('sample').textContent=n?`Sample ${cursor+1} / ${n}`:'No samples';
  $('scrub').max=Math.max(0,n-1); $('scrub').value=cursor; $('scrub').disabled=!n;
  $('play').disabled=!n||playing; $('pause').disabled=!playing;
  $('step').disabled=!n||cursor>=n-1; $('rewind').disabled=!n;
  drawDiagram(); drawCaches(); drawLog();
}
function setIndicator(id,label,kind) { const el=$(id); el.textContent=label; el.className='indicator '+(kind||''); }
function renderStatus() {
  const rows=data.results||[], current=rows[rows.length-1];
  if(data.running) {
    setIndicator('compileStatus',data.stage==='Compiling'?'Compile · Running':'Compile · Ready','busy');
    setIndicator('runStatus',data.stage==='Simulating'?`Simulation · ${data.current||'Running'}`:'Simulation · Pending','busy');
  } else if(current) {
    const bad=rows.some(r=>r.compileCode!==0||r.status==='Compile failed');
    const failed=rows.some(r=>r.status==='Simulation failed');
    const ran=rows.some(r=>r.executionCode!==null);
    setIndicator('compileStatus',bad?'Compile · Failed':'Compile · Passed',bad?'bad':'ok');
    setIndicator('runStatus',failed?'Simulation · Failed':ran?'Simulation · Passed':'Simulation · Not run',failed?'bad':ran?'ok':'');
  } else {
    setIndicator('compileStatus','Compile · Idle'); setIndicator('runStatus','Simulation · Idle');
  }
  for(const id of ['compile','run','all','performance','reset','mode']) $(id).disabled=!!data.running||pending;
  const passed=rows.reduce((n,r)=>n+(r.passed||0),0), failed=rows.reduce((n,r)=>n+(r.failed||0),0);
  $('consoleStatus').textContent=data.running?`${data.stage||'Running'} · ${rows.length} completed`:rows.length?`${rows.length} benches · ${passed} passed · ${failed} failed`:'No output';
  $('results').innerHTML=rows.map(r=>`<div class="result-row">${escapeHTML(r.name)} · ${escapeHTML(r.status)}${r.passed!==null?` · ${r.passed} passed / ${r.failed} failed`:''}</div>`).join('');
  $('output').textContent=rows.map(r=>`=== ${r.name} ===\nCompile exit: ${r.compileCode}\n${r.compileOutput||'(no compiler messages)'}\nSimulation exit: ${r.executionCode??'not run'}\n${r.output||'(no simulation output)'}`).join('\n\n')||data.error||'Run a simulation to view output.';
  const bench=rows.find(r=>r.benchmark)?.benchmark;
  $('benchmark').hidden=!bench;
  if(bench) $('benchmark').textContent=`Single ${bench.single} cycles · Dual ${bench.dual} cycles · ${bench.speedup.toFixed(3)}× speedup`;
  if(data.error) message(data.error);
}
function pause() { playing=false; renderTrace(); }
function play() { const n=visibleFrames().length; if(!n) return; if(cursor>=n-1) cursor=0; playing=true; lastTick=performance.now(); renderTrace(); }
function setMode(value) { mode=value; $('mode').value=value; playing=false; cursor=0;
  renderTrace(); renderStatus();
}
async function post(path, payload) {
  const response=await fetch(path,{method:'POST',headers:{'Content-Type':'application/json','X-Dashboard-Token':info.token},body:JSON.stringify(payload)});
  const body=await response.json(); if(!response.ok) throw Error(body.error||'Request failed'); return body;
}
async function start(action, autoplay=false) {
  if(busy||pending) return;
  pause(); pending=true; message(); renderStatus();
  try { await post('/api/run',{action}); cursor=0; autoPlay=autoplay; busy=true;
    data={running:true,stage:'Compiling',results:[],frames:[],events:[]};
  } catch(err) { message(err.message); }
  finally {pending=false; renderStatus(); renderTrace();}
}
async function refresh() {
  try {
    const response=await fetch('/api/state'); if(!response.ok) throw Error('Server unavailable');
    const next=await response.json(), finished=busy&&!next.running;
    data=next; busy=!!next.running;
    if(finished) {cursor=0; info=await (await fetch('/api/info')).json();
      if(autoPlay&&data.frames?.length) play();
      autoPlay=false;
    }
    renderStatus(); if(!playing) renderTrace();
  } catch(err) {message(err.message);}
}
$('mode').addEventListener('change',()=>setMode($('mode').value));
$('compile').onclick=()=>start(mode==='all'?'compile_all':'compile_'+mode);
$('run').onclick=()=>start(mode,true);
$('all').onclick=()=>{setMode('all');start('all',true);};
$('performance').onclick=()=>{setMode('benchmark');start('benchmark',true);};
$('reset').onclick=async()=>{pause();try {await post('/api/reset',{});cursor=0;data={results:[],frames:[],events:[]};message();renderStatus();renderTrace();}catch(e){message(e.message);}};
$('play').onclick=play; $('pause').onclick=pause;
$('step').onclick=()=>{playing=false;cursor=Math.min(cursor+1,Math.max(0,visibleFrames().length-1));renderTrace();};
$('rewind').onclick=()=>{playing=false;cursor=0;renderTrace();};
$('scrub').oninput=()=>{playing=false;cursor=Number($('scrub').value);renderTrace();};
function tick(now) {
  if(playing && now-lastTick>=80/Number($('speed').value)) {
    lastTick=now;
    if(cursor<visibleFrames().length-1) cursor++;
    else playing=false;
    renderTrace();
  }
  requestAnimationFrame(tick);
}
(async()=>{
  try {info=await (await fetch('/api/info')).json();await refresh();setInterval(refresh,700);requestAnimationFrame(tick);}
  catch(e){message('Unable to connect to the local simulation server.');}
})();
