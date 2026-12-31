const API='api';const $=id=>document.getElementById(id);let titles=[],providers=[];
async function api(path,opts={}){const r=await fetch(`${API}/${path}`,{credentials:'same-origin',...opts,headers:{'Content-Type':'application/json',...(opts.headers||{})}});const d=await r.json().catch(()=>({error:'Invalid response'}));if(!r.ok)throw Error(d.error||'Request failed');return d}
const status=(id,m)=>{$(id).textContent=m};
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const showAdmin=ok=>{$('loginView').hidden=ok;$('adminView').hidden=!ok};
async function checkAuth(){try{const d=await api('auth.php');showAdmin(!!d.authenticated);if(d.authenticated)await loadAll()}catch(e){showAdmin(false);status('loginStatus','Backend error: '+e.message)}}
$('loginForm').addEventListener('submit',async e=>{e.preventDefault();status('loginStatus','Signing in…');try{await api('auth.php',{method:'POST',body:JSON.stringify({password:$('password').value})});$('password').value='';showAdmin(true);await loadAll()}catch(err){status('loginStatus',err.message)}});
$('logout').addEventListener('click',async()=>{await api('logout.php',{method:'POST'});showAdmin(false)});
async function loadAll(){const [t,p]=await Promise.all([api('titles.php'),api('providers.php')]);titles=t.titles||[];providers=p.providers||[];renderStats();renderTitles();renderProviders()}

/* ---- stats ---- */
function renderStats(){
  const m=titles.filter(t=>t.type==='movie').length,s=titles.length-m,h=titles.filter(t=>!Number(t.visible)).length,on=providers.filter(p=>Number(p.enabled)).length;
  $('stats').innerHTML=[[titles.length,'Total titles'],[m,'Movies'],[s,'Series'],[h,'Hidden'],[`${on}/${providers.length}`,'Servers ON']].map(([n,l])=>`<div class="stat"><b>${n}</b><span>${l}</span></div>`).join('');
}

/* ---- title form ---- */
const syncType=()=>{const tv=$('type').value==='tv';$('tvOnly').style.display=tv?'':'none';$('okRow').style.display=tv?'none':''};
const syncPrev=()=>{const u=$('poster').value.trim();$('posterPrev').style.display=u?'':'none';if(u)$('posterPrev').src=u};
$('type').addEventListener('change',syncType);$('poster').addEventListener('input',syncPrev);
function clearForm(){$('titleForm').reset();$('titleId').value='';$('formHead').textContent='Add a movie or series';status('titleStatus','');syncType();syncPrev()}
$('resetForm').addEventListener('click',clearForm);
$('titleForm').addEventListener('submit',async e=>{e.preventDefault();const id=$('titleId').value;
  const payload={id,title:$('title').value,type:$('type').value,tmdb_id:$('tmdbId').value,year:$('year').value,poster_url:$('poster').value,backdrop_url:$('backdrop').value,overview:$('overview').value,ok_id:$('okId').value.trim(),seasons:$('seasons').value,episodes:$('episodes').value,visible:$('visible').checked};
  try{await api('titles.php',{method:id?'PUT':'POST',body:JSON.stringify(payload)});clearForm();status('titleStatus','Saved successfully.');await loadAll()}catch(err){status('titleStatus',err.message)}});
function editTitle(t){if(!t)return;$('formHead').textContent='Edit: '+t.title;$('titleId').value=t.id;$('title').value=t.title;$('type').value=t.type;$('tmdbId').value=t.tmdb_id||'';$('year').value=t.year||'';$('poster').value=t.poster_url||'';$('backdrop').value=t.backdrop_url||'';$('overview').value=t.overview||'';$('seasons').value=t.seasons||'';$('episodes').value=t.episodes||'';$('visible').checked=!!Number(t.visible);$('okId').value=t.ok_id?('https://ok.ru/video/'+t.ok_id):'';syncType();syncPrev();scrollTo({top:0,behavior:'smooth'})}

/* ---- title table ---- */
function renderTitles(){
  const q=$('tSearch').value.trim().toLowerCase(),f=$('tFilter').value;
  const list=titles.filter(t=>(!q||t.title.toLowerCase().includes(q))&&(!f||(f==='hidden'?!Number(t.visible):t.type===f)));
  $('titlesTable').innerHTML=list.map(t=>`<tr><td>${t.poster_url?`<img class="thumb" src="${esc(t.poster_url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`:''}${esc(t.title)} <small class="muted">${esc(t.year||'')}</small>${t.ok_id?' <span class="pill ok">ok.ru</span>':''}${Number(t.ok_eps)>0?` <span class="pill ok">ok.ru ×${Number(t.ok_eps)}</span>`:''}</td><td>${t.type==='tv'?'Series':'Movie'}</td><td>${esc(t.tmdb_id||'—')}</td><td>${t.type==='tv'?`${esc(t.seasons||'?')} / ${esc(t.episodes||'?')}`:'—'}</td><td><span class="pill ${Number(t.visible)?'ok':'off'}">${Number(t.visible)?'Visible':'Hidden'}</span></td><td style="white-space:nowrap">${t.type==='tv'?`<button class="iconbtn" data-eps="${t.id}">Episodes</button> `:''}<button class="iconbtn" data-vis="${t.id}">${Number(t.visible)?'Hide':'Show'}</button> <button class="secondary iconbtn" data-edit="${t.id}">Edit</button> <button class="danger iconbtn" data-del="${t.id}">Delete</button></td></tr>`).join('')||'<tr><td colspan="6">No titles found.</td></tr>';
  document.querySelectorAll('[data-edit]').forEach(b=>b.onclick=()=>editTitle(titles.find(t=>String(t.id)===b.dataset.edit)));
  document.querySelectorAll('[data-eps]').forEach(b=>b.onclick=()=>openManage(titles.find(t=>String(t.id)===b.dataset.eps)));
  document.querySelectorAll('[data-vis]').forEach(b=>b.onclick=async()=>{const t=titles.find(x=>String(x.id)===b.dataset.vis);try{await api('titles.php',{method:'PATCH',body:JSON.stringify({id:t.id,visible:!Number(t.visible)})});await loadAll()}catch(e){alert(e.message)}});
  document.querySelectorAll('[data-del]').forEach(b=>b.onclick=async()=>{if(!confirm('Delete this title?'))return;try{await api('titles.php',{method:'DELETE',body:JSON.stringify({id:b.dataset.del})});await loadAll()}catch(e){alert(e.message)}});
}
$('tSearch').addEventListener('input',renderTitles);$('tFilter').addEventListener('change',renderTitles);

/* ---- episodes manager (series) ---- */
let mgTid=0,mgEps=[];
const mgApi=body=>api('episodes.php',{method:'POST',body:JSON.stringify({title_id:mgTid,...body})});
async function openManage(t){if(!t)return;mgTid=t.id;$('manageHead').textContent='Episodes: '+t.title;$('manageBox').hidden=false;status('manageStatus','');await loadEps();$('manageBox').scrollIntoView({behavior:'smooth'})}
async function loadEps(){try{const d=await api('episodes.php?title_id='+mgTid);mgEps=d.episodes||[];renderManage()}catch(err){status('manageStatus',err.message)}}
function epRow(e){return `<div class="row" data-row="${e.id}" style="gap:8px;margin:4px 0;align-items:center"><span style="flex:0 0 auto">E <input data-ep type="number" min="1" value="${e.ep}" style="width:64px"></span><input data-nm value="${esc(e.name||'')}" placeholder="Episode ${e.ep} (naam optional)" style="flex:1 1 160px"><input data-ok value="${e.ok_id?esc('https://ok.ru/video/'+e.ok_id):''}" placeholder="ok.ru link (optional)" style="flex:1 1 220px"><label style="flex:0 0 auto"><input data-vs type="checkbox" ${Number(e.visible)?'checked':''}> show</label><button type="button" class="iconbtn" data-save="${e.id}">Save</button><button type="button" class="danger iconbtn" data-edel="${e.id}">Del</button></div>`}
function renderManage(){
  const seasons=new Map();mgEps.forEach(e=>{if(!seasons.has(e.season))seasons.set(e.season,[]);seasons.get(e.season).push(e)});
  $('manageBody').innerHTML=[...seasons.entries()].map(([s,L])=>`<div class="panel" style="margin:10px 0;padding:14px"><div class="row"><strong>Season ${s}</strong> <span class="muted">${L.length} episodes</span><button type="button" class="danger iconbtn" data-delseason="${s}" style="flex:0 0 auto">Delete season</button></div>
  <details style="margin:6px 0"><summary>ok.ru links for whole season</summary><div style="margin-top:6px"><textarea id="okl_${s}" rows="5" placeholder="Har line: episode number | ok.ru link&#10;1 | https://ok.ru/video/123&#10;2 | https://ok.ru/video/456" style="width:100%"></textarea><button type="button" class="iconbtn" data-okbulk="${s}">Save ok.ru links</button></div></details>${L.map(epRow).join('')}</div>`).join('')||'<p class="muted">Koi episode nahi. Neeche se banao.</p>';
}
$('manageBody').addEventListener('click',async ev=>{const b=ev.target.closest('button');if(!b)return;const d=b.dataset;
  try{
    if(d.save){const r=b.closest('[data-row]');const e=mgEps.find(x=>String(x.id)===d.save);
      await mgApi({action:'save',id:e.id,ep:r.querySelector('[data-ep]').value,name:r.querySelector('[data-nm]').value,ok_id:r.querySelector('[data-ok]').value.trim(),visible:r.querySelector('[data-vs]').checked,server_mode:e.servers?'selected':'all',servers:e.servers||null});
      status('manageStatus','Saved.');await loadEps()}
    else if(d.edel){if(!confirm('Delete this episode?'))return;await mgApi({action:'delete',id:+d.edel});await loadEps();await loadAll()}
    else if(d.delseason){if(!confirm('Delete whole season '+d.delseason+'?'))return;await mgApi({action:'delete_season',season:+d.delseason});await loadEps();await loadAll()}
    else if(d.okbulk){const r=await mgApi({action:'okids',season:+d.okbulk,lines:$('okl_'+d.okbulk).value});status('manageStatus','ok.ru links saved: '+r.updated+(r.bad?', '+r.bad+' lines galat thi':''));await loadEps();await loadAll()}
  }catch(err){status('manageStatus',err.message)}});
$('mgAdd').addEventListener('click',async()=>{try{await mgApi({action:'add',season:+$('mgSeason').value||1,count:+$('mgCount').value||1});status('manageStatus','Episodes added.');await loadEps();await loadAll()}catch(err){status('manageStatus',err.message)}});
$('mgGen').addEventListener('click',async()=>{const t=titles.find(x=>x.id==mgTid);const s=+(t&&t.seasons)||0,n=+(t&&t.episodes)||0;if(!s||!n){status('manageStatus','Title mein seasons aur episodes number bharo pehle.');return}
  try{await mgApi({action:'generate',season_eps:Array(s).fill(n)});status('manageStatus','Created.');await loadEps();await loadAll()}catch(err){status('manageStatus',err.message)}});
$('mgClose').addEventListener('click',()=>{$('manageBox').hidden=true});

/* ---- backup export / import ---- */
$('exportBtn').addEventListener('click',()=>{const blob=new Blob([JSON.stringify({titles,providers},null,2)],{type:'application/json'});const a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download='noxflix-backup-'+new Date().toISOString().slice(0,10)+'.json';a.click();URL.revokeObjectURL(a.href)});
$('importBtn').addEventListener('click',()=>$('importFile').click());
$('importFile').addEventListener('change',async e=>{const f=e.target.files[0];if(!f)return;let n=0;try{const d=JSON.parse(await f.text());const list=Array.isArray(d)?d:(d.titles||[]);for(const t of list){if(!t.title)continue;await api('titles.php',{method:'POST',body:JSON.stringify(t)});n++;status('importStatus',`Imported ${n}/${list.length}…`)}status('importStatus',`Imported ${n} titles.`);await loadAll()}catch(err){status('importStatus','Import failed: '+err.message)}e.target.value=''});

/* ---- providers ---- */
function renderProviders(){
  $('providersList').innerHTML=providers.map((p,i)=>`<div class="panel" style="margin:10px 0;padding:14px"><div class="row"><div style="flex:2;min-width:0"><strong>${i+1}. ${esc(p.name)}</strong> ${i===0?'<span class="pill ok">default</span>':''}<div class="muted" style="font-size:12px;overflow-wrap:anywhere">${esc(p.provider_key)}</div></div>
  <div style="flex:0 0 auto;display:flex;gap:8px;align-items:center;flex-wrap:wrap"><button class="iconbtn" data-up="${i}" ${i===0?'disabled':''} aria-label="Move up">↑</button><button class="iconbtn" data-down="${i}" ${i===providers.length-1?'disabled':''} aria-label="Move down">↓</button>
  <span class="muted">Sandbox</span><button class="toggle ${Number(p.sandbox??1)?'on':''}" data-sb="${p.id}" aria-label="Toggle sandbox ${esc(p.name)}"></button>
  <span class="muted">${Number(p.enabled)?'ON':'OFF'}</span><button class="toggle ${Number(p.enabled)?'on':''}" data-toggle="${p.id}" aria-label="Toggle ${esc(p.name)}"></button>
  <button class="secondary iconbtn" data-pedit="${p.id}">Edit</button><button class="danger iconbtn" data-pdel="${p.id}">Delete</button></div></div>
  <details><summary>URL templates</summary><p style="overflow-wrap:anywhere"><b>Movie:</b> ${esc(p.movie_template)}</p><p style="overflow-wrap:anywhere"><b>TV:</b> ${esc(p.tv_template)}</p></details></div>`).join('')||'<p>No servers found. Run install.php once.</p>';
  const patch=async body=>{try{await api('providers.php',{method:'PATCH',body:JSON.stringify(body)});await loadAll()}catch(e){alert(e.message)}};
  const byId=b=>providers.find(x=>String(x.id)===b);
  document.querySelectorAll('[data-toggle]').forEach(b=>b.onclick=()=>{const p=byId(b.dataset.toggle);patch({id:p.id,enabled:!Number(p.enabled)})});
  document.querySelectorAll('[data-sb]').forEach(b=>b.onclick=()=>{const p=byId(b.dataset.sb);patch({id:p.id,sandbox:!Number(p.sandbox??1)})});
  const move=(i,d)=>{const ids=providers.map(p=>p.id);[ids[i],ids[i+d]]=[ids[i+d],ids[i]];patch({order:ids})};
  document.querySelectorAll('[data-up]').forEach(b=>b.onclick=()=>move(+b.dataset.up,-1));
  document.querySelectorAll('[data-down]').forEach(b=>b.onclick=()=>move(+b.dataset.down,1));
  document.querySelectorAll('[data-pdel]').forEach(b=>b.onclick=async()=>{if(!confirm('Delete this server?'))return;try{await api('providers.php',{method:'DELETE',body:JSON.stringify({id:b.dataset.pdel})});await loadAll()}catch(e){alert(e.message)}});
  document.querySelectorAll('[data-pedit]').forEach(b=>b.onclick=()=>{const p=byId(b.dataset.pedit);$('provDetails').open=true;$('provHead').textContent='Edit server: '+p.name;$('pid').value=p.id;$('pkey').value=p.provider_key;$('pkey').disabled=true;$('pname').value=p.name;$('pmovie').value=p.movie_template;$('ptv').value=p.tv_template;$('penabled').checked=!!Number(p.enabled);$('psandbox').checked=!!Number(p.sandbox??1);$('providerForm').scrollIntoView({behavior:'smooth',block:'center'})});
}
function resetProv(){$('providerForm').reset();$('pid').value='';$('pkey').disabled=false;$('provHead').textContent='Add custom server'}
$('pcancel').addEventListener('click',()=>{resetProv();$('provDetails').open=false});
$('providerForm').addEventListener('submit',async e=>{e.preventDefault();const id=$('pid').value;
  const body={id,provider_key:$('pkey').value,name:$('pname').value,movie_template:$('pmovie').value,tv_template:$('ptv').value,enabled:$('penabled').checked,sandbox:$('psandbox').checked,sort_order:99};
  try{await api('providers.php',{method:id?'PUT':'POST',body:JSON.stringify(body)});resetProv();status('providerStatus','Saved.');await loadAll()}catch(err){status('providerStatus',err.message)}});
syncType();checkAuth();