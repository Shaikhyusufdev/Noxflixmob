const API='api';const $=id=>document.getElementById(id);let titles=[],providers=[],dlServers=[],cats=[],hero=[],heroH=[],top10=[];
const VER='v28';
function showBar(m){let d=document.getElementById('errBar');if(!d){d=document.createElement('div');d.id='errBar';d.style.cssText='position:fixed;left:8px;right:8px;bottom:8px;z-index:9999;background:#4a1a26;color:#ff9db3;padding:10px;border-radius:8px;font:12px monospace;white-space:pre-wrap';document.body.appendChild(d)}d.textContent=m}
window.addEventListener('error',e=>showBar('JS error: '+e.message+' (line '+e.lineno+')'));
window.addEventListener('unhandledrejection',e=>showBar('Error: '+((e.reason&&e.reason.message)||e.reason)));
{const n=document.querySelector('.nav');if(n){const s=document.createElement('small');s.className='muted';s.textContent='admin.js '+VER;n.appendChild(s)}}
let seasonEps=[],epNames={},castData=[],metaData={},lastAuto='',lastImdb='';
const isCustom=c=>!c.kind||c.kind==='custom';
async function api(path,opts={}){const r=await fetch(`${API}/${path}`,{credentials:'same-origin',...opts,headers:{'Content-Type':'application/json',...(opts.headers||{})}});const d=await r.json().catch(()=>null);if(d===null)throw Error('Server ne JSON nahi diya (HTTP '+r.status+') for '+path+'. Page refresh karo ya admin.html?i=1 se kholo');if(!r.ok)throw Error(d.error||'Request failed');return d}
const status=(id,m)=>{const el=$(id);if(el)el.textContent=m};
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const showAdmin=ok=>{$('loginView').hidden=ok;$('adminView').hidden=!ok};
async function checkAuth(){let d;try{d=await api('auth.php')}catch(e){showAdmin(false);status('loginStatus','Backend error: '+e.message);return}showAdmin(!!d.authenticated);if(d.authenticated){try{await loadAll()}catch(e){showBar('Data load failed: '+e.message)}}}
$('loginForm').addEventListener('submit',async e=>{e.preventDefault();status('loginStatus','Signing in…');try{await api('auth.php',{method:'POST',body:JSON.stringify({password:$('password').value})});$('password').value='';showAdmin(true);try{await loadAll()}catch(e2){showBar('Data load failed: '+e2.message)}}catch(err){status('loginStatus',err.message)}});
$('logout').addEventListener('click',async()=>{try{await api('logout.php',{method:'POST'})}catch(_){}showAdmin(false)});
async function loadAll(){
  const [t,p,ds,c,h,hh,tt]=await Promise.all([api('titles.php'),api('providers.php'),api('dl_servers.php').catch(()=>({servers:[]})),api('cats.php').catch(()=>({cats:[]})),api('hero.php').catch(()=>({hero:[]})),api('hero.php?list=home').catch(()=>({hero:[]})),api('hero.php?list=top10').catch(()=>({hero:[]}))]);
  titles=t.titles||[];providers=p.providers||[];dlServers=ds.servers||[];cats=c.cats||[];hero=(h.hero||[]).map(x=>Number(x.title_id));heroH=(hh.hero||[]).map(x=>Number(x.title_id));top10=(tt.hero||[]).map(x=>Number(x.title_id));
  [renderStats,renderTitles,renderProviders,renderDlServers,renderSrvList,renderCatBoxes,renderCats,renderHome,renderHero,renderHeroHome,renderTop10,loadPromo].forEach(f=>{try{f()}catch(e){console.error(f.name,e);showBar(f.name+' failed: '+e.message)}});
}

/* ---- inject CSS (hidden fix + library cards) ---- */
{const st=document.createElement('style');st.textContent='[hidden]{display:none!important}.lib{display:flex;flex-wrap:wrap;gap:12px;margin:8px 0 18px}.lc{width:150px;background:#181826;border:1px solid #262638;border-radius:10px;padding:8px}.lc img{width:100%;aspect-ratio:2/3;object-fit:cover;border-radius:6px;background:#0f0f19}.lc b{display:block;margin:6px 0 2px;font-size:13px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.lc small{display:block;margin-bottom:6px}.lc .iconbtn{margin:2px 2px 0 0}';document.head.appendChild(st)}

/* ---- NAV ---- */
const VIEWS=['home','series','add','cats','hero','list','servers','dlservers','notify','upd','promo'];
function showView(v){
  VIEWS.forEach(k=>{const el=$('v'+k[0].toUpperCase()+k.slice(1))||(k==='dlservers'?$('vDlServers'):null);if(el)el.hidden=k!==v});
  document.querySelectorAll('[data-view]').forEach(b=>b.classList.toggle('secondary',b.dataset.view!==v));
}
document.querySelectorAll('[data-view]').forEach(b=>b.onclick=()=>{showView(b.dataset.view);scrollTo({top:0})});

/* ---- stats ---- */
function renderStats(){
  const m=titles.filter(t=>t.type==='movie').length,s=titles.length-m,h=titles.filter(t=>!Number(t.visible)).length,on=providers.filter(p=>Number(p.enabled)).length,castOk=titles.filter(t=>Array.isArray(t.cast_json)&&t.cast_json.length>0).length;
  $('stats').innerHTML=[[titles.length,'Total titles'],[m,'Movies'],[s,'Series'],[h,'Hidden'],[`${on}/${providers.length}`,'Servers ON'],[`${castOk}/${titles.length}`,'Cast Synced']].map(([n,l])=>`<div class="stat"><b>${n}</b><span>${l}</span></div>`).join('');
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
  if(!r.ok){
    const err=Error(r.status===404?'TMDB par ye ID nahi mili':(d.status_message||'TMDB error '+r.status));
    err.status=r.status;throw err;
  }
  return d;
}
async function lookup({type,tmdbId,imdbId,title,year}){
  let tv=type==='tv';let id=String(tmdbId||'').trim();
  const imdb=String(imdbId||'').trim().toLowerCase();
  // 1) TMDB ID nahi hai, IMDb ID hai: TMDB /find se TMDB ID nikalo
  if(!id&&imdb){
    if(!/^tt\d{7,10}$/.test(imdb))throw Error('IMDb ID galat hai (jaise tt0111161)');
    const f=await tmdb(`/find/${imdb}`,{external_source:'imdb_id'});
    const same=tv?(f.tv_results||[]):(f.movie_results||[]);
    const other=tv?(f.movie_results||[]):(f.tv_results||[]);
    if(same.length){id=same[0].id}
    else if(other.length){tv=!tv;id=other[0].id}
    else throw Error('IMDb par "'+imdb+'" TMDB me nahi mila');
  }
  // 2) Dono nahi hai: title se search
  if(!id){
    if(!title)throw Error('Title, TMDB ID ya IMDb ID daalo');
    const q={query:title};if(year)q[tv?'first_air_date_year':'year']=year;
    let s=await tmdb('/search/'+(tv?'tv':'movie'),q);
    if(!(s.results||[]).length&&year)s=await tmdb('/search/'+(tv?'tv':'movie'),{query:title});
    if(!(s.results||[]).length)throw Error('TMDB par "'+title+'" nahi mila. Spelling check karo ya TMDB/IMDb ID daalo.');
    id=s.results[0].id;
  }
  // 3) Details TMDB se (poster, backdrop, seasons, cast, genres, rating sab yahin se)
  const AP={append_to_response:'external_ids,credits'};
  let d;
  try{
    d=await tmdb(`/${tv?'tv':'movie'}/${id}`,AP);
  }catch(e){
    // Type galat chuna ho to dusre type se try karo
    if(e.status!==404||!(tmdbId||imdb))throw e;
    tv=!tv;
    d=await tmdb(`/${tv?'tv':'movie'}/${id}`,AP);
  }
  const cast=((d.credits&&d.credits.cast)||[]).slice(0,18).filter(c=>c&&c.name).map(c=>({
    name:c.name,character:c.character||'',photo:c.profile_path?IMG+'w185'+c.profile_path:''
  }));
  const crew=(d.credits&&d.credits.crew)||[];
  const dir=crew.find(c=>c&&c.job==='Director');
  const meta={
    tagline:d.tagline||'',
    rating:d.vote_average?Math.round(Number(d.vote_average)*10)/10:null,
    runtime:d.runtime||((Array.isArray(d.episode_run_time)&&d.episode_run_time[0])||null),
    genres:(d.genres||[]).map(g=>g&&g.name).filter(Boolean),
    director:dir?dir.name:''
  };
  const out={type:tv?'tv':'movie',tmdb_id:String(d.id),
    imdb_id:(d.external_ids&&d.external_ids.imdb_id)||d.imdb_id||imdb||'',
    title:tv?d.name:d.title,year:((tv?d.first_air_date:d.release_date)||'').slice(0,4),
    poster_url:d.poster_path?IMG+'w500'+d.poster_path:'',backdrop_url:d.backdrop_path?IMG+'w1280'+d.backdrop_path:'',overview:d.overview||'',
    cast_json:cast,meta_json:meta};
  if(tv){
    const ss=(d.seasons||[]).filter(s=>s.season_number>0&&s.episode_count>0);
    out.seasons=ss.length||d.number_of_seasons||1;
    out.episodes=Math.max(1,...ss.map(s=>s.episode_count));
    out.season_eps=ss.sort((a,b)=>a.season_number-b.season_number).map(s=>s.episode_count);
  }
  return out;
}
function fillForm(o,force){
  if(!$('title').value.trim())$('title').value=o.title;
  $('type').value=o.type||$('type').value;
  $('tmdbId').value=o.tmdb_id;$('imdbId').value=o.imdb_id||'';lastImdb=String(o.imdb_id||'').toLowerCase();
  $('year').value=o.year;$('poster').value=o.poster_url;$('backdrop').value=o.backdrop_url;$('overview').value=o.overview;
  if(Array.isArray(o.cast_json))castData=o.cast_json;
  if(o.meta_json&&typeof o.meta_json==='object')metaData=o.meta_json;
  if(o.season_eps){
    if(force||!seasonEps.length){seasonEps=o.season_eps.slice();epNames={}}
    $('advanced').open=true;
    renderSeasonRows();
  }
  syncType();syncPrev();
}
const formInfo=()=>({type:$('type').value,tmdbId:$('tmdbId').value,imdbId:$('imdbId').value,title:$('title').value.trim(),year:$('year').value.trim()});
$('fetchBtn').addEventListener('click',async()=>{
  status('titleStatus','TMDB se la raha hoon…');
  try{const o=await lookup(formInfo());fillForm(o,true);status('titleStatus',`Mil gaya: ${o.title} (${o.year||'?'})`+(o.seasons?` · ${o.seasons} seasons · ${o.episodes} eps/season`:''))}
  catch(err){status('titleStatus',err.message)}
});
async function autoFromId(){
  const id=$('tmdbId').value.trim();
  if(!/^\d+$/.test(id)||id===lastAuto)return;
  lastAuto=id;
  if(!$('tmdbKey').value.trim()){status('titleStatus','Auto-fill ke liye pehle TMDB key daalo');return}
  status('titleStatus','TMDB se la raha hoon…');
  try{const o=await lookup({...formInfo(),tmdbId:id});fillForm(o,true);status('titleStatus',`Mil gaya: ${o.title} (${o.year||'?'})`+(o.season_eps?` · ${o.season_eps.length} seasons · ${o.season_eps.reduce((a,b)=>a+b,0)} episodes`:''))}
  catch(err){status('titleStatus',err.message);lastAuto=''}
}
$('tmdbId').addEventListener('paste',()=>setTimeout(autoFromId,60));
$('tmdbId').addEventListener('change',autoFromId);
async function autoFromImdb(){
  const id=$('imdbId').value.trim().toLowerCase();
  if(!/^tt\d{7,10}$/.test(id)||id===lastImdb||$('tmdbId').value.trim())return;
  lastImdb=id;
  if(!$('tmdbKey').value.trim()){status('titleStatus','IMDb se auto-fill ke liye pehle TMDB key daalo');return}
  status('titleStatus','IMDb se TMDB par dhoond raha hoon…');
  try{const o=await lookup({...formInfo(),tmdbId:'',imdbId:id});fillForm(o,true);status('titleStatus',`Mil gaya: ${o.title} (${o.year||'?'})`+(o.season_eps?` · ${o.season_eps.length} seasons`:''))}
  catch(err){status('titleStatus',err.message);lastImdb=''}
}
$('imdbId').addEventListener('paste',()=>setTimeout(autoFromImdb,60));
$('imdbId').addEventListener('change',autoFromImdb);

/* ---- season rows (form) ---- */
function syncSeasonInputs(){
  const set=(id,v)=>{const el=document.getElementById(id);if(el)el.value=v};
  set('seasons',seasonEps.length||'');
  set('episodes',seasonEps.length?Math.max(1,...seasonEps):'');
  set('totalEps',seasonEps.length?seasonEps.reduce((a,b)=>a+(+b||0),0):'');
}
function shiftNames(drop){
  const o={};for(const[k,v]of Object.entries(epNames)){const[s,e]=k.split('-').map(Number);if(s===drop)continue;o[(s>drop?s-1:s)+'-'+e]=v}epNames=o}
function renderSeasonRows(){
  $('seasonRows').innerHTML=seasonEps.map((n,i)=>`<div style="display:flex;gap:8px;align-items:center;margin:6px 0;flex-wrap:wrap"><span style="min-width:70px">Season ${i+1}</span><input type="number" min="0" max="5000" value="${n}" data-sn="${i}" style="max-width:110px"><span class="muted">episodes</span><button type="button" class="iconbtn" data-sadd="${i}">+ Episode</button><button type="button" class="danger iconbtn" data-sdel="${i}">Delete</button></div>`).join('')||'<p class="muted">Abhi koi season nahi. "+ Season" dabao ya TMDB ID paste karo.</p>';
  document.querySelectorAll('[data-sn]').forEach(b=>b.oninput=()=>{seasonEps[+b.dataset.sn]=Math.max(0,Math.min(5000,+b.value||0));syncSeasonInputs()});
  document.querySelectorAll('[data-sadd]').forEach(b=>b.onclick=()=>{seasonEps[+b.dataset.sadd]++;renderSeasonRows()});
  document.querySelectorAll('[data-sdel]').forEach(b=>b.onclick=()=>{const i=+b.dataset.sdel;if(!confirm('Season '+(i+1)+' hatau?'))return;seasonEps.splice(i,1);shiftNames(i+1);renderSeasonRows()});
  syncSeasonInputs();
}
$('addSeason').addEventListener('click',()=>{seasonEps.push(seasonEps.length?seasonEps[seasonEps.length-1]:10);renderSeasonRows()});

/* ---- per-title servers (All / Selected) ---- */
function getServers(){return $('srvMode').value==='selected'?[...document.querySelectorAll('[data-srv]:checked')].map(c=>c.dataset.srv):null}
function renderSrvList(sel=getServers()||[]){
  $('srvList').innerHTML=providers.length?providers.map(p=>`<label style="display:flex;align-items:center;gap:8px;margin:4px 0;cursor:pointer"><input type="checkbox" style="width:auto;margin:0;flex:0 0 auto" data-srv="${esc(p.provider_key)}" ${sel.includes(p.provider_key)?'checked':''}> <span>${esc(p.name)} <small class="muted">${esc(p.provider_key)}</small></span></label>`).join(''):'<span class="muted">Servers list khali hai. Servers tab me server add karo.</span>';
}
function syncSrv(){$('srvList').style.display=$('srvMode').value==='selected'?'':'none'}
$('srvMode').addEventListener('change',syncSrv);

/* ---- per-title categories (checkboxes) ---- */
function getCats(){return [...document.querySelectorAll('[data-cb]:checked')].map(c=>+c.dataset.cb)}
function renderCatBoxes(sel=getCats()){
  const s=sel.map(Number),cc=cats.filter(isCustom);
  $('catBoxes').innerHTML=cc.length?cc.map(c=>`<label style="display:inline-flex;align-items:center;gap:8px;margin:4px 8px 4px 0;padding:8px 14px;border:1px solid #262638;border-radius:999px;cursor:pointer;width:auto"><input type="checkbox" style="width:auto;margin:0" data-cb="${c.id}" ${s.includes(Number(c.id))?'checked':''}> ${esc(c.name)}</label>`).join(''):'<span class="muted">Abhi koi category nahi. Categories tab me banao.</span>';
}

/* ---- title form ---- */
const syncType=()=>{$('tvOnly').style.display='none';$('seasonBox').style.display=$('type').value==='tv'?'':'none';$('okField').style.display=$('type').value==='tv'?'none':''};
const syncPrev=()=>{const u=$('poster').value.trim();$('posterPrev').style.display=u?'':'none';if(u)$('posterPrev').src=u};
$('type').addEventListener('change',syncType);$('poster').addEventListener('input',syncPrev);
function clearForm(){$('titleForm').reset();$('titleId').value='';$('formHead').textContent='Add a movie or series';status('titleStatus','');$('advanced').open=false;seasonEps=[];epNames={};castData=[];metaData={};lastAuto='';lastImdb='';renderSeasonRows();renderSrvList([]);renderCatBoxes([]);syncSrv();syncType();syncPrev()}
$('resetForm').addEventListener('click',clearForm);
$('titleForm').addEventListener('submit',async e=>{e.preventDefault();const id=$('titleId').value;
  try{
    const tv=$('type').value==='tv';
    if($('srvMode').value==='selected'&&!getServers().length){status('titleStatus','Selected servers me kam se kam 1 server tick karo (ya All servers chuno)');return}
    const need=(!$('tmdbId').value.trim()&&!$('imdbId').value.trim())||!$('poster').value.trim()||!$('year').value.trim()||(tv&&(!$('seasons').value||!$('episodes').value));
    if(need&&$('tmdbKey').value.trim()){status('titleStatus','Baaki details TMDB se la raha hoon…');fillForm(await lookup(formInfo()))}
    const payload={id,title:$('title').value,type:$('type').value,tmdb_id:$('tmdbId').value,imdb_id:$('imdbId').value.trim(),ok_id:$('okId').value.trim(),year:$('year').value,poster_url:$('poster').value,backdrop_url:$('backdrop').value,overview:$('overview').value,seasons:$('seasons').value,episodes:$('episodes').value,visible:$('visible').checked,placement:$('placement').value,season_eps:seasonEps,servers:getServers(),ep_names:epNames,cats:getCats(),cast_json:castData,meta_json:metaData};
    const wantHero=$('heroOn').checked;
    const wantHeroH=$('heroHomeOn').checked;
    
    const res=await api('titles.php',{method:id?'PUT':'POST',body:JSON.stringify(payload)});clearForm();status('titleStatus','Saved successfully.');await loadAll();
    let tid=id?Number(id):Number((res&&(res.id||(res.title&&res.title.id)))||0);
    if(!tid){const m=titles.filter(t=>t.title===payload.title).sort((a,b)=>Number(b.id)-Number(a.id))[0];tid=m?Number(m.id):0}
    if(tid&&wantHero!==hero.includes(tid)){await heroApi({action:'set',title_id:tid,on:wantHero});await loadAll()}
          if(tid&&wantHeroH!==heroH.includes(tid)){await heroApi({action:'set',list:'home',title_id:tid,on:wantHeroH});await loadAll()}
  }catch(err){status('titleStatus',err.message)}});
function editTitle(t){
  if(!t)return;showView('add');
  $('formHead').textContent='Edit: '+t.title;$('titleId').value=t.id;$('title').value=t.title;$('type').value=t.type;$('tmdbId').value=t.tmdb_id||'';lastAuto=String(t.tmdb_id||'');
  $('imdbId').value=t.imdb_id||'';lastImdb=String(t.imdb_id||'').toLowerCase();
  $('okId').value=t.ok_id?('https://ok.ru/video/'+t.ok_id):'';
  $('year').value=t.year||'';$('poster').value=t.poster_url||'';$('backdrop').value=t.backdrop_url||'';$('overview').value=t.overview||'';$('seasons').value=t.seasons||'';$('episodes').value=t.episodes||'';$('visible').checked=!!Number(t.visible);$('placement').value=t.placement||'ani';$('heroOn').checked=hero.includes(Number(t.id));
    $('heroHomeOn').checked=heroH.includes(Number(t.id));
  seasonEps=Array.isArray(t.season_eps)?t.season_eps.slice():(t.seasons?Array(+t.seasons).fill(+t.episodes||1):[]);
  epNames=(t.ep_names&&!Array.isArray(t.ep_names))?{...t.ep_names}:{};
  castData=Array.isArray(t.cast_json)?t.cast_json.slice():[];
  metaData=(t.meta_json&&!Array.isArray(t.meta_json))?{...t.meta_json}:{};
  renderSeasonRows();const sv=Array.isArray(t.servers)?t.servers:null;$('srvMode').value=sv?'selected':'all';renderSrvList(sv||[]);syncSrv();
  renderCatBoxes(Array.isArray(t.cats)?t.cats:[]);
  $('advanced').open=true;syncType();syncPrev();scrollTo({top:0,behavior:'smooth'});
}

/* ---- sab titles ko TMDB se refresh ---- */
$('refreshAll').addEventListener('click',async()=>{
  const list=titles.filter(t=>t.tmdb_id||t.imdb_id);
  if(!list.length){status('importStatus','Kisi title me TMDB/IMDb ID nahi hai.');return}
  if(!confirm(list.length+' titles TMDB se refresh karu?'))return;
  let n=0,bad=0;
  for(const t of list){
    try{
      const o=await lookup({type:t.type,tmdbId:t.tmdb_id,imdbId:t.imdb_id,title:t.title,year:t.year});
      await api('titles.php',{method:'PUT',body:JSON.stringify({id:t.id,title:t.title,type:t.type,tmdb_id:o.tmdb_id,imdb_id:o.imdb_id||t.imdb_id||'',year:o.year||t.year||'',poster_url:o.poster_url||t.poster_url||'',backdrop_url:o.backdrop_url||t.backdrop_url||'',overview:o.overview||t.overview||'',seasons:o.seasons??t.seasons??'',episodes:o.episodes??t.episodes??'',season_eps:o.season_eps,cast_json:o.cast_json||[],meta_json:o.meta_json||{},visible:!!Number(t.visible)})});
      n++;
    }catch(_){bad++}
    status('importStatus',`Refresh: ${n} ho gaye, ${bad} fail (${n+bad}/${list.length})`);
  }
  await loadAll();
});

/* ---- sab existing titles ke liye TMDB ID + Full Overview + Cast sync ---- */
if($('syncCastAll'))$('syncCastAll').addEventListener('click',async()=>{
  if(!$('tmdbKey').value.trim()){status('importStatus','Pehle Add / Edit tab me TMDB API key daalo.');return}
  const missing=titles.filter(t=>!(Array.isArray(t.cast_json)&&t.cast_json.length>0));
  const list=missing.length?missing:titles.slice();
  if(!list.length){status('importStatus','Koi title nahi hai.');return}
  const already=titles.length-missing.length;
  if(!confirm(missing.length
    ? `${already}/${titles.length} already synced. Baaki ${missing.length} titles me Cast & Details sync karu?`
    : `Sabhi ${titles.length} titles already synced hain. Dobara sab refresh karu?`))return;
  let n=0,bad=0;
  for(const t of list){
    try{
      const o=await lookup({type:t.type,tmdbId:t.tmdb_id,imdbId:t.imdb_id,title:t.title,year:t.year});
      await api('titles.php',{method:'PUT',body:JSON.stringify({id:t.id,title:t.title,type:t.type,tmdb_id:o.tmdb_id,imdb_id:o.imdb_id||t.imdb_id||'',year:o.year||t.year||'',poster_url:o.poster_url||t.poster_url||'',backdrop_url:o.backdrop_url||t.backdrop_url||'',overview:o.overview||t.overview||'',seasons:o.seasons??t.seasons??'',episodes:o.episodes??t.episodes??'',season_eps:o.season_eps,cast_json:o.cast_json||[],meta_json:o.meta_json||{},visible:!!Number(t.visible)})});
      n++;
    }catch(_){bad++}
    const doneNow=(missing.length?already:0)+n;
    status('importStatus',`Cast Synced: ${doneNow}/${titles.length} · ${bad} skipped (${n+bad}/${list.length} processed)`);
  }
  await loadAll();
});

/* ---- title table ---- */
function renderTitles(){
  const q=$('tSearch').value.trim().toLowerCase(),f=$('tFilter').value;
  const list=titles.filter(t=>(!q||t.title.toLowerCase().includes(q))&&(!f||(f==='hidden'?!Number(t.visible):t.type===f)));
  $('titlesTable').innerHTML=list.map(t=>`<tr><td>${t.poster_url?`<img class="thumb" src="${esc(t.poster_url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`:''}${esc(t.title)} <small class="muted">${esc(t.year||'')}</small>${t.ok_id?' <span class="pill ok">ok.ru</span>':''}${Number(t.ok_eps)>0?` <span class="pill ok">ok.ru ×${Number(t.ok_eps)}</span>`:''}</td><td>${t.type==='tv'?'Series':'Movie'}</td><td>${esc(t.tmdb_id||'—')}${t.imdb_id?`<br><small class="muted">${esc(t.imdb_id)}</small>`:''}</td><td>${t.type==='tv'?`${esc(t.seasons||'?')} / ${esc(t.episodes||'?')}`:'—'}</td><td><span class="pill ${Number(t.visible)?'ok':'off'}">${Number(t.visible)?'Visible':'Hidden'}</span> <span class="pill">${t.placement==='home'?'Home':t.placement==='both'?'ANI + Home':'ANI'}</span></td><td style="white-space:nowrap"><button class="iconbtn" data-vis="${t.id}">${Number(t.visible)?'Hide':'Show'}</button> ${t.type==='tv'?`<button class="secondary iconbtn" data-manage="${t.id}">Manage</button> `:''}<button class="secondary iconbtn" data-edit="${t.id}">Edit</button> <button class="danger iconbtn" data-del="${t.id}">Delete</button></td></tr>`).join('')||'<tr><td colspan="6">No titles found.</td></tr>';
  document.querySelectorAll('[data-edit]').forEach(b=>b.onclick=()=>editTitle(titles.find(t=>String(t.id)===b.dataset.edit)));
  document.querySelectorAll('[data-manage]').forEach(b=>b.onclick=()=>openManage(titles.find(t=>String(t.id)===b.dataset.manage)));
  document.querySelectorAll('[data-vis]').forEach(b=>b.onclick=async()=>{const t=titles.find(x=>String(x.id)===b.dataset.vis);try{await api('titles.php',{method:'PATCH',body:JSON.stringify({id:t.id,visible:!Number(t.visible)})});await loadAll()}catch(e){alert(e.message)}});
  document.querySelectorAll('[data-del]').forEach(b=>b.onclick=async()=>{if(!confirm('Delete this title?'))return;try{await api('titles.php',{method:'DELETE',body:JSON.stringify({id:b.dataset.del})});await loadAll()}catch(e){alert(e.message)}});
}
$('tSearch').addEventListener('input',renderTitles);$('tFilter').addEventListener('change',renderTitles);

/* ---- HOME library: series group card + alag movies ---- */
function libCard(t){
  const tv=t.type==='tv',n=Array.isArray(t.season_eps)?t.season_eps.reduce((a,b)=>a+b,0):(t.seasons&&t.episodes?t.seasons*t.episodes:'?');
  const info=tv?`Series · ${t.seasons||'?'} season · ${n} eps`:'Movie';
  return `<div class="lc"><img src="${esc(t.poster_url||'')}" alt="" loading="lazy" onerror="this.style.visibility='hidden'"><b title="${esc(t.title)}">${esc(t.title)}</b><small class="muted">${info}${Number(t.visible)?'':' · Hidden'}</small>${tv?`<button class="iconbtn" data-hm="${t.id}">Manage</button>`:''}<button class="secondary iconbtn" data-he="${t.id}">Edit</button><button class="secondary iconbtn" data-hh="${t.id}">${hero.includes(Number(t.id))?'⭐ In hero':'☆ Hero'}</button><button class="secondary iconbtn" data-hv="${t.id}">${Number(t.visible)?'Hide':'Show'}</button></div>`;
}
function renderHome(){
  const q=$('hSearch').value.trim().toLowerCase(),c=$('hCat').value;
  const L=titles.filter(t=>(!q||t.title.toLowerCase().includes(q))&&(!c||(c==='none'?!(t.cats||[]).length:(t.cats||[]).map(Number).includes(+c))));
  const S=L.filter(t=>t.type==='tv'),M=L.filter(t=>t.type!=='tv');
  $('homeGrid').innerHTML=`<h3>📺 Series (${S.length})</h3><div class="lib">${S.map(libCard).join('')||'<span class="muted">Koi series nahi</span>'}</div><h3>🎬 Movies (${M.length})</h3><div class="lib">${M.map(libCard).join('')||'<span class="muted">Koi movie nahi</span>'}</div>`;
  $('seriesGrid').innerHTML=`<div class="lib">${titles.filter(t=>t.type==='tv').map(libCard).join('')||'<span class="muted">Koi series nahi. Add / Edit se banao.</span>'}</div>`;
}
$('hSearch').addEventListener('input',renderHome);$('hCat').addEventListener('change',renderHome);
['homeGrid','seriesGrid'].forEach(id=>$(id).addEventListener('click',async e=>{
  const b=e.target.closest('button');if(!b)return;const d=b.dataset;
  const f=x=>titles.find(t=>String(t.id)===x);
  if(d.hm)openManage(f(d.hm));
  else if(d.he)editTitle(f(d.he));
  else if(d.hh){const tid=Number(d.hh);try{await heroApi({action:'set',title_id:tid,on:!hero.includes(tid)});await loadAll()}catch(err){alert(err.message)}}
  else if(d.hv){const t=f(d.hv);try{await api('titles.php',{method:'PATCH',body:JSON.stringify({id:t.id,visible:!Number(t.visible)})});await loadAll()}catch(err){alert(err.message)}}
}));

/* ---- HERO banner (ANI home) ---- */
const heroApi=b=>api('hero.php',{method:'POST',body:JSON.stringify(b)});
function renderHero(){
  const list=hero.map(id=>titles.find(t=>Number(t.id)===id)).filter(Boolean);
  $('heroList').innerHTML=list.map((t,i)=>{
    const ani=!t.placement||t.placement==='ani'||t.placement==='both';
    const warn=!Number(t.visible)?' · Hidden':(!ani?' · Home only: ANI me nahi dikhega':'');
    return `<div class="panel" style="margin:10px 0;padding:12px"><div style="display:flex;gap:10px;flex-wrap:wrap;align-items:center"><span>${i+1}.</span>${t.poster_url?`<img class="thumb" src="${esc(t.poster_url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`:''}<b style="flex:1 1 160px">${esc(t.title)}</b><small class="muted">${t.type==='tv'?'Series':'Movie'}${warn}</small><button type="button" class="iconbtn" data-hu="${t.id}" ${i===0?'disabled':''}>↑</button><button type="button" class="iconbtn" data-hdn="${t.id}" ${i===list.length-1?'disabled':''}>↓</button><button type="button" class="danger iconbtn" data-hr="${t.id}">Remove</button></div></div>`;
  }).join('')||'<p class="muted">Abhi koi title hero me nahi. App me ANI home par latest 5 titles hero me dikhte hain.</p>';
  $('heroPick').innerHTML='<option value="">Title chuno…</option>'+titles.filter(t=>!hero.includes(Number(t.id))).map(t=>`<option value="${t.id}">${esc(t.title)} (${t.type==='tv'?'Series':'Movie'})</option>`).join('');
}
$('heroAdd').addEventListener('click',async()=>{
  const v=Number($('heroPick').value);if(!v){status('heroStatus','Pehle title chuno');return}
  try{await heroApi({action:'set',title_id:v,on:true});status('heroStatus','Hero me add ho gaya.');await loadAll()}catch(err){status('heroStatus',err.message)}
});
$('heroList').addEventListener('click',async e=>{
  const b=e.target.closest('button');if(!b)return;const d=b.dataset;
  try{
    if(d.hu)await heroApi({action:'move',title_id:+d.hu,dir:'up'});
    else if(d.hdn)await heroApi({action:'move',title_id:+d.hdn,dir:'down'});
    else if(d.hr)await heroApi({action:'set',title_id:+d.hr,on:false});
    else return;
    await loadAll();
  }catch(err){status('heroStatus',err.message)}
});


/* ---- HOME hero (NoxFlix Home ke upar ANI titles) ---- */
function renderHeroHome(){
  const list=heroH.map(id=>titles.find(t=>Number(t.id)===id)).filter(Boolean);
  $('heroListHome').innerHTML=list.map((t,i)=>{
    const warn=!Number(t.visible)?' · Hidden':'';
    return `<div class="panel" style="margin:10px 0;padding:12px"><div style="display:flex;gap:10px;flex-wrap:wrap;align-items:center"><span>${i+1}.</span>${t.poster_url?`<img class="thumb" src="${esc(t.poster_url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`:''}<b style="flex:1 1 160px">${esc(t.title)}</b><small class="muted">${t.type==='tv'?'Series':'Movie'}${warn}</small><button type="button" class="iconbtn" data-hhu="${t.id}" ${i===0?'disabled':''}>↑</button><button type="button" class="iconbtn" data-hhd="${t.id}" ${i===list.length-1?'disabled':''}>↓</button><button type="button" class="danger iconbtn" data-hhr="${t.id}">Remove</button></div></div>`;
  }).join('')||'<p class="muted">Abhi Home hero me koi ANI title nahi.</p>';
  $('heroPickHome').innerHTML='<option value="">Title chuno…</option>'+titles.filter(t=>!heroH.includes(Number(t.id))).map(t=>`<option value="${t.id}">${esc(t.title)} (${t.type==='tv'?'Series':'Movie'})</option>`).join('');
}
$('heroAddHome').addEventListener('click',async()=>{
  const v=Number($('heroPickHome').value);if(!v){status('heroStatusHome','Pehle title chuno');return}
  try{await heroApi({action:'set',list:'home',title_id:v,on:true});status('heroStatusHome','Home hero me add ho gaya.');await loadAll()}catch(err){status('heroStatusHome',err.message)}
});
$('heroListHome').addEventListener('click',async e=>{
  const b=e.target.closest('button');if(!b)return;const d=b.dataset;
  try{
    if(d.hhu)await heroApi({action:'move',list:'home',title_id:+d.hhu,dir:'up'});
    else if(d.hhd)await heroApi({action:'move',list:'home',title_id:+d.hhd,dir:'down'});
    else if(d.hhr)await heroApi({action:'set',list:'home',title_id:+d.hhr,on:false});
    else return;
    await loadAll();
  }catch(err){status('heroStatusHome',err.message)}
});

/* ---- HOME Top 10 ---- */
function renderTop10(){
  const list=top10.map(id=>titles.find(t=>Number(t.id)===id)).filter(Boolean);
  $('heroListTop').innerHTML=list.map((t,i)=>{
    const warn=!Number(t.visible)?' · Hidden':'';
    return `<div class="panel" style="margin:10px 0;padding:12px"><div style="display:flex;gap:10px;flex-wrap:wrap;align-items:center"><b>#${i+1}</b>${t.poster_url?`<img class="thumb" src="${esc(t.poster_url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`:''}<b style="flex:1 1 160px">${esc(t.title)}</b><small class="muted">${t.type==='tv'?'Series':'Movie'}${warn}</small><button type="button" class="iconbtn" data-tu="${t.id}" ${i===0?'disabled':''}>↑</button><button type="button" class="iconbtn" data-td="${t.id}" ${i===list.length-1?'disabled':''}>↓</button><button type="button" class="danger iconbtn" data-tr="${t.id}">Remove</button></div></div>`;
  }).join('')||'<p class="muted">Abhi Top 10 khaali hai (purani ok.ru Top 10 dikhegi).</p>';
}
let topPick=0;
function topShowResults(){
  const q=$('topSearch').value.trim().toLowerCase();
  if(!q){$('topResults').innerHTML='';return}
  const L=titles.filter(t=>t.title.toLowerCase().includes(q)).slice(0,8);
  $('topResults').innerHTML=L.map(t=>{
    const cur=top10.indexOf(Number(t.id));
    return `<div class="panel" data-tp="${t.id}" style="margin:6px 0;padding:8px 12px;cursor:pointer;display:flex;gap:10px;align-items:center">${t.poster_url?`<img class="thumb" src="${esc(t.poster_url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`:''}<b style="flex:1">${esc(t.title)}</b><small class="muted">${t.type==='tv'?'Series':'Movie'}${cur>=0?' · abhi Rank #'+(cur+1):''}</small></div>`;
  }).join('')||'<p class="muted">Koi title nahi mila.</p>';
}
$('topSearch').addEventListener('input',topShowResults);
$('topResults').addEventListener('click',e=>{
  const r=e.target.closest('[data-tp]');if(!r)return;
  topPick=Number(r.dataset.tp);
  const t=titles.find(x=>Number(x.id)===topPick);if(!t)return;
  const cur=top10.indexOf(topPick);
  $('topSelName').textContent=t.title;
  $('topRank').value=cur>=0?cur+1:Math.min(top10.length+1,10);
  $('topSel').hidden=false;$('topResults').innerHTML='';$('topRank').focus();
});
$('topCancel').addEventListener('click',()=>{topPick=0;$('topSel').hidden=true});
$('topSet').addEventListener('click',async()=>{
  if(!topPick)return;
  const rank=Math.round(Number($('topRank').value));
  if(!rank||rank<1||rank>10){status('heroStatusTop','Rank 1 se 10 ke beech daalo');return}
  const cur=top10.indexOf(topPick);
  try{
    let pos,target;
    if(cur<0){
      if(top10.length>=10){status('heroStatusTop','Top 10 full hai. Pehle koi title Remove karo.');return}
      await heroApi({action:'set',list:'top10',title_id:topPick,on:true});
      pos=top10.length;target=Math.min(rank-1,top10.length);
    }else{
      pos=cur;target=Math.min(rank-1,top10.length-1);
    }
    while(pos>target){await heroApi({action:'move',list:'top10',title_id:topPick,dir:'up'});pos--}
    while(pos<target){await heroApi({action:'move',list:'top10',title_id:topPick,dir:'down'});pos++}
    topPick=0;$('topSel').hidden=true;$('topSearch').value='';$('topResults').innerHTML='';
    status('heroStatusTop','Rank set ho gaya.');await loadAll();
  }catch(err){status('heroStatusTop',err.message)}
});
$('heroListTop').addEventListener('click',async e=>{
  const b=e.target.closest('button');if(!b)return;const d=b.dataset;
  try{
    if(d.tu)await heroApi({action:'move',list:'top10',title_id:+d.tu,dir:'up'});
    else if(d.td)await heroApi({action:'move',list:'top10',title_id:+d.td,dir:'down'});
    else if(d.tr)await heroApi({action:'set',list:'top10',title_id:+d.tr,on:false});
    else return;
    await loadAll();
  }catch(err){status('heroStatusTop',err.message)}
});

/* ---- PROMO banner (NoxFlix Home) ---- */
const syncPromoPrev=()=>{const u=$('promoImg').value.trim();$('promoPrev').style.display=/^https?:/.test(u)?'':'none';if(/^https?:/.test(u))$('promoPrev').src=u};
$('promoImg').addEventListener('input',syncPromoPrev);
async function loadPromo(){
  try{const p=await api('promo.php');$('promoOn').checked=!!Number(p.on);$('promoImg').value=p.img||'';$('promoUrl').value=p.url||'';$('promoTitle').value=p.title||'';syncPromoPrev()}
  catch(e){status('promoStatus',e.message)}
}
$('promoSave').addEventListener('click',async()=>{
  try{await api('promo.php',{method:'POST',body:JSON.stringify({on:$('promoOn').checked,img:$('promoImg').value.trim(),url:$('promoUrl').value.trim(),title:$('promoTitle').value.trim()})});status('promoStatus','Saved.')}
  catch(e){status('promoStatus',e.message)}
});

/* ---- CATEGORIES & ROWS (admin): ANI tab list + Home list ---- */
const catApi=b=>api('cats.php',{method:'POST',body:JSON.stringify(b)});
function catRow(c,list,i,n){
  const custom=isCustom(c);
  const info=custom?titles.filter(t=>(t.cats||[]).map(Number).includes(Number(c.id))).length+' titles':'fixed row';
  const place=custom?`<select data-cp="${c.id}" style="flex:0 0 auto;max-width:150px"><option value="ani"${c.placement==='ani'||!c.placement?' selected':''}>ANI tab</option><option value="home"${c.placement==='home'?' selected':''}>Home</option><option value="both"${c.placement==='both'?' selected':''}>Both</option></select>`:'';
  return `<div class="panel crow" style="margin:10px 0;padding:12px"><div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center"><span>${i+1}.</span><input data-cn="${c.id}" value="${esc(c.name)}" maxlength="60" style="flex:1 1 180px"><small class="muted">${info}${Number(c.visible)?'':' · Hidden'}</small>${place}<button type="button" class="iconbtn" data-cs="${c.id}">Save</button><button type="button" class="iconbtn" data-cu="${c.id}" data-list="${list}" ${i===0?'disabled':''}>↑</button><button type="button" class="iconbtn" data-cdn="${c.id}" data-list="${list}" ${i===n-1?'disabled':''}>↓</button><button type="button" class="secondary iconbtn" data-ct="${c.id}">${Number(c.visible)?'Hide':'Show'}</button>${custom?`<button type="button" class="danger iconbtn" data-cd="${c.id}">Delete</button>`:''}</div></div>`;
}
function renderCats(){
  const keep=$('hCat').value;
  $('hCat').innerHTML='<option value="">All categories</option>'+cats.filter(isCustom).map(c=>`<option value="${c.id}">${esc(c.name)}</option>`).join('')+'<option value="none">Uncategorized</option>';
  $('hCat').value=[...$('hCat').options].some(o=>o.value===keep)?keep:'';
  const ani=cats.filter(c=>c.placement!=='home').sort((a,b)=>(a.sort_order||0)-(b.sort_order||0)||a.id-b.id);
  const home=cats.filter(c=>c.placement==='home'||c.placement==='both').sort((a,b)=>(a.home_order||0)-(b.home_order||0)||a.id-b.id);
  $('catList').innerHTML=`<h3>ANI tab rows (upar se neeche)</h3>${ani.map((c,i)=>catRow(c,'ani',i,ani.length)).join('')||'<p class="muted">Koi row nahi.</p>'}<h3 style="margin-top:22px">Home rows (ANI wali, upar se neeche)</h3>${home.map((c,i)=>catRow(c,'home',i,home.length)).join('')||'<p class="muted">Koi row nahi.</p>'}`;
}
$('catForm').addEventListener('submit',async e=>{e.preventDefault();
  try{await catApi({action:'add',name:$('catName').value,placement:$('catPlace').value});$('catName').value='';status('catStatus','Category add ho gayi.');await loadAll()}catch(err){status('catStatus',err.message)}});
$('catList').addEventListener('click',async e=>{
  const b=e.target.closest('button');if(!b)return;const d=b.dataset;
  try{
    if(d.cs){const row=b.closest('.crow');await catApi({action:'rename',id:+d.cs,name:row.querySelector('[data-cn]').value});status('catStatus','Saved.')}
    else if(d.cu)await catApi({action:'move',id:+d.cu,dir:'up',list:d.list});
    else if(d.cdn)await catApi({action:'move',id:+d.cdn,dir:'down',list:d.list});
    else if(d.ct){const c=cats.find(x=>String(x.id)===d.ct);await catApi({action:'toggle',id:c.id,visible:!Number(c.visible)})}
    else if(d.cd){if(!confirm('Category delete karu? Titles delete nahi honge, bas tag hatega.'))return;await catApi({action:'delete',id:+d.cd})}
    else return;
    await loadAll();
  }catch(err){status('catStatus',err.message)}
});
$('catList').addEventListener('change',async e=>{
  if(!e.target.matches('[data-cp]'))return;
  try{await catApi({action:'placement',id:+e.target.dataset.cp,placement:e.target.value});status('catStatus','Show on badal gaya.');await loadAll()}catch(err){status('catStatus',err.message)}
});

/* ---- MANAGE: series -> season -> har episode alag ---- */
let mgT=null,mgList=[];
const mgApi=b=>api('episodes.php',{method:'POST',body:JSON.stringify({title_id:mgT.id,...b})});
const qs=(s,r)=>(r||document).querySelector(s);
const srvBoxes=sel=>providers.length?providers.map(p=>`<label style="display:inline-block;margin:2px 10px 2px 0"><input type="checkbox" data-es value="${esc(p.provider_key)}" ${sel.includes(p.provider_key)?'checked':''}> ${esc(p.name)}</label>`).join(''):'<span class="muted">Servers list khali hai. Servers tab me server add karo.</span>';
const srvPick=r=>qs('[data-m]',r).value==='selected'?[...r.querySelectorAll('[data-es]:checked')].map(c=>c.value):null;
async function mgLoad(){const d=await api('episodes.php?title_id='+mgT.id);mgList=d.episodes||[];renderManage()}
async function openManage(t){
  if(!t)return;
  mgT=t;showView('series');$('manageHead').textContent='Manage: '+t.title;$('managePanel').hidden=false;status('manageStatus','Loading…');
  try{await mgLoad();status('manageStatus','')}catch(e){status('manageStatus',e.message)}
  $('managePanel').scrollIntoView({behavior:'smooth'});
}
function epRow(e){
  const sel=Array.isArray(e.servers)?e.servers:[],m=e.server_mode==='selected'?'selected':'all';
  return `<div class="mrow" id="ep_${e.id}" style="border-top:1px solid #262638;padding:8px 0"><div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center"><input data-n type="number" min="1" value="${e.ep}" style="max-width:80px" title="Episode number"><input data-nm value="${esc(e.name||'')}" maxlength="255" placeholder="Episode ${e.ep} (naam optional)" style="flex:1 1 180px"><input data-ok value="${e.ok_id?esc('https://ok.ru/video/'+e.ok_id):''}" placeholder="ok.ru link (optional)" style="flex:1 1 220px"><select data-m style="max-width:170px"><option value="all" ${m==='all'?'selected':''}>All servers</option><option value="selected" ${m==='selected'?'selected':''}>Selected servers</option></select><label><input data-v type="checkbox" ${Number(e.visible)?'checked':''}> Visible</label><button type="button" class="iconbtn" data-esave="${e.id}">Save</button><button type="button" class="danger iconbtn" data-edel="${e.id}">Delete</button></div><div class="sl" style="margin:6px 0 0;display:${m==='selected'?'block':'none'}">${srvBoxes(sel)}</div></div>`;
}
function renderManage(){
  const by={};mgList.forEach(e=>{(by[e.season]=by[e.season]||[]).push(e)});
  const seasons=Object.keys(by).map(Number).sort((a,b)=>a-b);
  const canGen=Array.isArray(mgT.season_eps)&&mgT.season_eps.length;
  let h=`<div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-bottom:12px"><input id="mgSn" type="number" min="1" placeholder="Season no." style="max-width:110px"><input id="mgCnt" type="number" min="1" max="5000" placeholder="Episodes" style="max-width:110px"><button type="button" class="iconbtn" data-addseason="1">+ Add season</button>${canGen?`<button type="button" class="secondary iconbtn" data-gen="1">Create from TMDB counts (${mgT.season_eps.join(', ')})</button>`:''}</div>`;
  h+=seasons.map(s=>{const L=by[s];return `<details open class="panel" style="margin:10px 0;padding:12px"><summary><b>Season ${s}</b> · ${L.length} episodes</summary><div style="margin:8px 0;display:flex;gap:8px;flex-wrap:wrap"><button type="button" class="iconbtn" data-addep="${s}">+ Episode</button><button type="button" class="danger iconbtn" data-delseason="${s}">Delete season</button></div><details style="margin:6px 0"><summary>Servers for whole season</summary><div class="mrow" id="ss_${s}" style="margin-top:6px"><select data-m style="max-width:170px"><option value="all">All servers</option><option value="selected">Selected servers</option></select><div class="sl" style="display:none;margin:6px 0">${srvBoxes([])}</div><button type="button" class="iconbtn" data-ssave="${s}">Apply to all episodes in Season ${s}</button></div></details><details style="margin:6px 0"><summary>ok.ru links for whole season</summary><div style="margin-top:6px"><textarea id="okl_${s}" rows="5" placeholder="Har line: episode number | ok.ru link&#10;1 | https://ok.ru/video/123&#10;2 | https://ok.ru/video/456" style="width:100%"></textarea><button type="button" class="iconbtn" data-okbulk="${s}">Save ok.ru links</button></div></details>${L.map(epRow).join('')}</details>`}).join('')||'<p class="muted">Abhi koi episode nahi. Upar season number aur episodes daalke add karo.</p>';
  $('manageBody').innerHTML=h;
}
$('manageBody').addEventListener('change',e=>{
  if(!e.target.matches('[data-m]'))return;
  const r=e.target.closest('.mrow');if(!r)return;
  qs('.sl',r).style.display=e.target.value==='selected'?'block':'none';
});
$('manageBody').addEventListener('click',async ev=>{
  const b=ev.target.closest('button');if(!b||!mgT)return;const d=b.dataset;
  try{
    if(d.esave){
      const r=$('ep_'+d.esave),sv=srvPick(r);
      if(sv&&!sv.length){status('manageStatus','Selected servers me kam se kam 1 server tick karo');return}
      await mgApi({action:'save',id:+d.esave,ep:+qs('[data-n]',r).value,name:qs('[data-nm]',r).value,ok_id:qs('[data-ok]',r).value.trim(),visible:qs('[data-v]',r).checked,server_mode:qs('[data-m]',r).value,servers:sv});
      status('manageStatus','Episode saved.')}
    else if(d.edel){if(!confirm('Episode delete karu?'))return;await mgApi({action:'delete',id:+d.edel})}
    else if(d.addep){await mgApi({action:'add',season:+d.addep,count:1})}
    else if(d.delseason){if(!confirm('Season '+d.delseason+' ke saare episodes delete karu?'))return;await mgApi({action:'delete_season',season:+d.delseason})}
    else if(d.ssave){
      const r=$('ss_'+d.ssave),sv=srvPick(r);
      if(sv&&!sv.length){status('manageStatus','Selected servers me kam se kam 1 server tick karo');return}
      await mgApi({action:'season_servers',season:+d.ssave,server_mode:qs('[data-m]',r).value,servers:sv});
      status('manageStatus','Season ke saare episodes me servers set ho gaye.')}
    else if(d.addseason){const sn=+$('mgSn').value,c=+$('mgCnt').value;if(!sn||!c){status('manageStatus','Season number aur episodes count daalo');return}await mgApi({action:'add',season:sn,count:c})}
    else if(d.gen){await mgApi({action:'generate',season_eps:mgT.season_eps})}
    else if(d.okbulk){const r=await mgApi({action:'okids',season:+d.okbulk,lines:$('okl_'+d.okbulk).value});status('manageStatus','ok.ru links saved: '+r.updated+(r.bad?', '+r.bad+' lines galat thi':''))}
    else return;
    await loadAll();mgT=titles.find(x=>String(x.id)===String(mgT.id))||mgT;await mgLoad();
  }catch(err){status('manageStatus',err.message)}
});
$('manageClose').addEventListener('click',()=>{$('managePanel').hidden=true});

/* ---- bulk "Show on" change ---- */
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
$('exportBtn').addEventListener('click',()=>{const blob=new Blob([JSON.stringify({titles,providers,cats},null,2)],{type:'application/json'});const a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download='noxflix-backup-'+new Date().toISOString().slice(0,10)+'.json';a.click();URL.revokeObjectURL(a.href)});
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

/* ---- download servers ---- */
function renderDlServers(){
  const box=$('dlServersList');if(!box)return;
  box.innerHTML=dlServers.map((s,i)=>`<div class="panel" style="margin:10px 0;padding:14px"><div class="row"><div style="flex:2;min-width:0"><strong>${i+1}. ${esc(s.name)}</strong> <span class="pill">${esc((s.source_type||'web').toUpperCase())}</span><div class="muted" style="font-size:12px;overflow-wrap:anywhere">${esc(s.server_key)}</div></div>
  <div style="flex:0 0 auto;display:flex;gap:8px;align-items:center;flex-wrap:wrap"><button class="iconbtn" data-dup="${i}" ${i===0?'disabled':''} aria-label="Move up">↑</button><button class="iconbtn" data-ddown="${i}" ${i===dlServers.length-1?'disabled':''} aria-label="Move down">↓</button>
  <span class="muted">Allow DL</span><button class="toggle ${Number(s.download_allowed??1)?'on':''}" data-dla="${s.id}" aria-label="Toggle download ${esc(s.name)}"></button>
  <span class="muted">${Number(s.enabled)?'ON':'OFF'}</span><button class="toggle ${Number(s.enabled)?'on':''}" data-dlt="${s.id}" aria-label="Toggle ${esc(s.name)}"></button>
  <button class="secondary iconbtn" data-dledit="${s.id}">Edit</button><button class="danger iconbtn" data-dldel="${s.id}">Delete</button></div></div>
  <details><summary>URL templates</summary><p style="overflow-wrap:anywhere"><b>Movie:</b> ${esc(s.movie_template)}</p><p style="overflow-wrap:anywhere"><b>TV:</b> ${esc(s.tv_template)}</p></details></div>`).join('')||'<p class="muted">Abhi koi download server nahi. Neeche "+ Add download server" se add karo.</p>';
  const patch=async body=>{try{await api('dl_servers.php',{method:'PATCH',body:JSON.stringify(body)});await loadAll()}catch(e){alert(e.message)}};
  const byId=b=>dlServers.find(x=>String(x.id)===b);
  document.querySelectorAll('[data-dlt]').forEach(b=>b.onclick=()=>{const s=byId(b.dataset.dlt);patch({id:s.id,enabled:!Number(s.enabled)})});
  document.querySelectorAll('[data-dla]').forEach(b=>b.onclick=()=>{const s=byId(b.dataset.dla);patch({id:s.id,download_allowed:!Number(s.download_allowed??1)})});
  const move=(i,d)=>{const ids=dlServers.map(s=>s.id);[ids[i],ids[i+d]]=[ids[i+d],ids[i]];patch({order:ids})};
  document.querySelectorAll('[data-dup]').forEach(b=>b.onclick=()=>move(+b.dataset.dup,-1));
  document.querySelectorAll('[data-ddown]').forEach(b=>b.onclick=()=>move(+b.dataset.ddown,1));
  document.querySelectorAll('[data-dldel]').forEach(b=>b.onclick=async()=>{if(!confirm('Delete this download server?'))return;try{await api('dl_servers.php',{method:'DELETE',body:JSON.stringify({id:b.dataset.dldel})});await loadAll()}catch(e){alert(e.message)}});
  document.querySelectorAll('[data-dledit]').forEach(b=>b.onclick=()=>{const s=byId(b.dataset.dledit);$('dlProvDetails').open=true;$('dlProvHead').textContent='Edit download server: '+s.name;$('dlid').value=s.id;$('dlkey').value=s.server_key;$('dlkey').disabled=true;$('dlname').value=s.name;$('dltype').value=s.source_type||'web';$('dlmovie').value=s.movie_template;$('dltv').value=s.tv_template;$('dlenabled').checked=!!Number(s.enabled);$('dlallowed').checked=!!Number(s.download_allowed??1);$('dlProviderForm').scrollIntoView({behavior:'smooth',block:'center'})});
}
function resetDlProv(){if(!$('dlProviderForm'))return;$('dlProviderForm').reset();$('dlid').value='';$('dlkey').disabled=false;$('dlProvHead').textContent='Add download server'}
if($('dlcancel'))$('dlcancel').addEventListener('click',()=>{resetDlProv();$('dlProvDetails').open=false});
if($('dlProviderForm'))$('dlProviderForm').addEventListener('submit',async e=>{e.preventDefault();const id=$('dlid').value;
  const body={id,server_key:$('dlkey').value,name:$('dlname').value,source_type:$('dltype').value,movie_template:$('dlmovie').value,tv_template:$('dltv').value,enabled:$('dlenabled').checked,download_allowed:$('dlallowed').checked,sort_order:99};
  try{await api('dl_servers.php',{method:id?'PUT':'POST',body:JSON.stringify(body)});resetDlProv();status('dlProviderStatus','Saved.');await loadAll()}catch(err){status('dlProviderStatus',err.message)}});

renderSeasonRows();renderCatBoxes([]);syncSrv();syncType();showView('home');checkAuth();