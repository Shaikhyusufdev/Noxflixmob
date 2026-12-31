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

/* ---- TMDB auto-fetch (browser se seedha, key sirf localStorage me) ---- */
const KEY_NAME='nox_tmdb_key',IMG='https://image.tmdb.org/t/p/';
try{$('tmdbKey').value=localStorage.getItem(KEY_NAME)||''}catch(_){}
$('tmdbKey').addEventListener('change',()=>{try{localStorage.setItem(KEY_NAME,$('tmdbKey').value.trim())}catch(_){}});
async function tmdb(path,params={}){
  const k=$('tmdbKey').value.trim();if(!k)throw Error('Pehle TMDB API key daalo');
  const u=new URL('https://api.themoviedb.org/3'+path);
  Object.entries(params).forEach(([a,b])=>u.searchParams.set(a,b));
  const h={};if(k.length>40)h.Authorization='Bearer '+k;else u.searchParams.set('api_key',k);
  const r=await fetch(u,{headers:h});const d=await r.json().catch(()=>({}));
  if(!r.ok)throw Error(r.status===404?'TMDB par ye ID nahi mili. Type (Movie/Series) sahi hai?':(d.status_message||'TMDB error '+r.status));
  return d;
}
async function lookup({type,tmdbId,title,year}){
  const tv=type==='tv';let id=String(tmdbId||'').trim();
  if(!id){
    if(!title)throw Error('Title ya TMDB ID daalo');
    const q={query:title};if(year)q[tv?'first_air_date_year':'year']=year;
    let s=await tmdb('/search/'+(tv?'tv':'movie'),q);
    if(!(s.results||[]).length&&year)s=await tmdb('/search/'+(tv?'tv':'movie'),{query:title});
    if(!(s.results||[]).length)throw Error('TMDB par "'+title+'" nahi mila. Spelling check karo ya TMDB ID daalo.');
    id=s.results[0].id;
  }
  const d=await tmdb(`/${tv?'tv':'movie'}/${id}`);
  const out={tmdb_id:String(d.id),title:tv?d.name:d.title,year:((tv?d.first_air_date:d.release_date)||'').slice(0,4),
    poster_url:d.poster_path?IMG+'w500'+d.poster_path:'',backdrop_url:d.backdrop_path?IMG+'w1280'+d.backdrop_path:'',overview:d.overview||''};
  if(tv){
    const ss=(d.seasons||[]).filter(s=>s.season_number>0&&s.episode_count>0);
    out.seasons=ss.length||d.number_of_seasons||1;
    out.episodes=Math.max(1,...ss.map(s=>s.episode_count));
  }
  return out;
}
function fillForm(o){
  if(!$('title').value.trim())$('title').value=o.title;
  $('tmdbId').value=o.tmdb_id;$('year').value=o.year;$('poster').value=o.poster_url;$('backdrop').value=o.backdrop_url;$('overview').value=o.overview;
  if(o.seasons){$('seasons').value=o.seasons;$('episodes').value=o.episodes}
  syncPrev();
}
const formInfo=()=>({type:$('type').value,tmdbId:$('tmdbId').value,title:$('title').value.trim(),year:$('year').value.trim()});
$('fetchBtn').addEventListener('click',async()=>{
  status('titleStatus','TMDB se la raha hoon…');
  try{const o=await lookup(formInfo());fillForm(o);status('titleStatus',`Mil gaya: ${o.title} (${o.year||'?'})`+(o.seasons?` · ${o.seasons} seasons · ${o.episodes} eps/season`:''))}
  catch(err){status('titleStatus',err.message)}
});

/* ---- title form ---- */
const syncType=()=>{$('tvOnly').style.display=$('type').value==='tv'?'':'none'};
const syncPrev=()=>{const u=$('poster').value.trim();$('posterPrev').style.display=u?'':'none';if(u)$('posterPrev').src=u};
$('type').addEventListener('change',syncType);$('poster').addEventListener('input',syncPrev);
function clearForm(){$('titleForm').reset();$('titleId').value='';$('formHead').textContent='Add a movie or series';status('titleStatus','');$('advanced').open=false;syncType();syncPrev()}
$('resetForm').addEventListener('click',clearForm);
$('titleForm').addEventListener('submit',async e=>{e.preventDefault();const id=$('titleId').value;
  try{
    const tv=$('type').value==='tv';
    const need=!$('tmdbId').value.trim()||!$('poster').value.trim()||!$('year').value.trim()||(tv&&(!$('seasons').value||!$('episodes').value));
    if(need&&$('tmdbKey').value.trim()){status('titleStatus','Baaki details TMDB se la raha hoon…');fillForm(await lookup(formInfo()))}
    const payload={id,title:$('title').value,type:$('type').value,tmdb_id:$('tmdbId').value,year:$('year').value,poster_url:$('poster').value,backdrop_url:$('backdrop').value,overview:$('overview').value,seasons:$('seasons').value,episodes:$('episodes').value,visible:$('visible').checked,placement:$('placement').value}; /* placement NEW */
    await api('titles.php',{method:id?'PUT':'POST',body:JSON.stringify(payload)});clearForm();status('titleStatus','Saved successfully.');await loadAll()
  }catch(err){status('titleStatus',err.message)}});
function editTitle(t){if(!t)return;$('formHead').textContent='Edit: '+t.title;$('titleId').value=t.id;$('title').value=t.title;$('type').value=t.type;$('tmdbId').value=t.tmdb_id||'';$('year').value=t.year||'';$('poster').value=t.poster_url||'';$('backdrop').value=t.backdrop_url||'';$('overview').value=t.overview||'';$('seasons').value=t.seasons||'';$('episodes').value=t.episodes||'';$('visible').checked=!!Number(t.visible);$('placement').value=t.placement||'ani';/* placement NEW */$('advanced').open=true;syncType();syncPrev();scrollTo({top:0,behavior:'smooth'})}

/* ---- sab titles ko TMDB se refresh (naye episodes/seasons aane par) ---- */
$('refreshAll').addEventListener('click',async()=>{
  const list=titles.filter(t=>t.tmdb_id);
  if(!list.length){status('importStatus','Kisi title me TMDB ID nahi hai.');return}
  if(!confirm(list.length+' titles TMDB se refresh karu?'))return;
  let n=0,bad=0;
  for(const t of list){
    try{
      const o=await lookup({type:t.type,tmdbId:t.tmdb_id,title:t.title,year:t.year});
      await api('titles.php',{method:'PUT',body:JSON.stringify({id:t.id,title:t.title,type:t.type,tmdb_id:o.tmdb_id,year:o.year||t.year||'',poster_url:o.poster_url||t.poster_url||'',backdrop_url:o.backdrop_url||t.backdrop_url||'',overview:o.overview||t.overview||'',seasons:o.seasons??t.seasons??'',episodes:o.episodes??t.episodes??'',visible:!!Number(t.visible)})});
      n++;
    }catch(_){bad++}
    status('importStatus',`Refresh: ${n} ho gaye, ${bad} fail (${n+bad}/${list.length})`);
  }
  await loadAll();
});

/* ---- title table ---- */
function renderTitles(){
  const q=$('tSearch').value.trim().toLowerCase(),f=$('tFilter').value;
  const list=titles.filter(t=>(!q||t.title.toLowerCase().includes(q))&&(!f||(f==='hidden'?!Number(t.visible):t.type===f)));
  $('titlesTable').innerHTML=list.map(t=>`<tr><td>${t.poster_url?`<img class="thumb" src="${esc(t.poster_url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`:''}${esc(t.title)} <small class="muted">${esc(t.year||'')}</small></td><td>${t.type==='tv'?'Series':'Movie'}</td><td>${esc(t.tmdb_id||'—')}</td><td>${t.type==='tv'?`${esc(t.seasons||'?')} / ${esc(t.episodes||'?')}`:'—'}</td><td><span class="pill ${Number(t.visible)?'ok':'off'}">${Number(t.visible)?'Visible':'Hidden'}</span> <span class="pill">${t.placement==='home'?'Home':t.placement==='both'?'ANI + Home':'ANI'}</span></td><td style="white-space:nowrap"><button class="iconbtn" data-vis="${t.id}">${Number(t.visible)?'Hide':'Show'}</button> <button class="secondary iconbtn" data-edit="${t.id}">Edit</button> <button class="danger iconbtn" data-del="${t.id}">Delete</button></td></tr>`).join('')||'<tr><td colspan="6">No titles found.</td></tr>';
  document.querySelectorAll('[data-edit]').forEach(b=>b.onclick=()=>editTitle(titles.find(t=>String(t.id)===b.dataset.edit)));
  document.querySelectorAll('[data-vis]').forEach(b=>b.onclick=async()=>{const t=titles.find(x=>String(x.id)===b.dataset.vis);try{await api('titles.php',{method:'PATCH',body:JSON.stringify({id:t.id,visible:!Number(t.visible)})});await loadAll()}catch(e){alert(e.message)}});
  document.querySelectorAll('[data-del]').forEach(b=>b.onclick=async()=>{if(!confirm('Delete this title?'))return;try{await api('titles.php',{method:'DELETE',body:JSON.stringify({id:b.dataset.del})});await loadAll()}catch(e){alert(e.message)}});
}
$('tSearch').addEventListener('input',renderTitles);$('tFilter').addEventListener('change',renderTitles);

/* ---- bulk "Show on" change (sirf filtered list par) ---- NEW ---- */
$('bulkPlace').addEventListener('change',async()=>{
  const v=$('bulkPlace').value;if(!v)return;
  const q=$('tSearch').value.trim().toLowerCase(),f=$('tFilter').value;
  const list=titles.filter(t=>(!q||t.title.toLowerCase().includes(q))&&(!f||(f==='hidden'?!Number(t.visible):t.type===f)));
  if(!list.length||!confirm(list.length+' titles ko "'+v+'" par set karu?')){$('bulkPlace').value='';return}
  let n=0;
  try{for(const t of list){await api('titles.php',{method:'PATCH',body:JSON.stringify({id:t.id,placement:v})});n++;status('importStatus',`Updated ${n}/${list.length}…`)}status('importStatus',`Done: ${n} titles → ${v}`)}
  catch(err){status('importStatus','Bulk failed: '+err.message)}
  $('bulkPlace').value='';await loadAll();
});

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