const API='api';
const SANDBOX='allow-scripts allow-same-origin allow-forms allow-presentation allow-orientation-lock allow-pointer-lock';
const ALLOW='autoplay; fullscreen; picture-in-picture; encrypted-media';
let allTitles=[], providers=[], T=null, P=null, S=1, E=1;
const $=id=>document.getElementById(id);
const safe=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
async function api(path,opts={}){const r=await fetch(`${API}/${path}`,{credentials:'same-origin',...opts,headers:{'Content-Type':'application/json',...(opts.headers||{})}});const d=await r.json().catch(()=>({error:'Invalid server response'}));if(!r.ok)throw Error(d.error||'Request failed');return d}
const poster=t=>t.poster_url||'';
const store={get(k){try{return JSON.parse(localStorage.getItem(k))}catch{return null}},set(k,v){try{localStorage.setItem(k,JSON.stringify(v))}catch{}}};

/* ---------- Catalogue ---------- */
const io=new IntersectionObserver(es=>es.forEach(e=>{if(e.isIntersecting){e.target.classList.add('in');io.unobserve(e.target)}}),{threshold:.08});
const skeletons=()=>{$('grid').innerHTML=Array(10).fill('<div class="skel"></div>').join('')};

function renderTitles(){
  const q=$('search').value.trim().toLowerCase(),type=$('filter').value;
  const list=allTitles.filter(t=>(!type||t.type===type)&&(!q||t.title.toLowerCase().includes(q)));
  $('status').textContent=list.length?`${list.length} title${list.length===1?'':'s'} available`:'No titles found. Add movies or series from the admin panel.';
  $('grid').innerHTML=list.map((t,i)=>`<article class="card" data-id="${safe(t.id)}" style="transition-delay:${(i%10)*50}ms" tabindex="0" role="button" aria-label="Play ${safe(t.title)}"><img class="poster" src="${safe(poster(t))}" alt="" loading="lazy" onerror="this.style.visibility='hidden'"><span class="badge">${t.type==='tv'?'SERIES':'MOVIE'}</span><div class="play"><i>▶</i></div><div class="cardbody"><h3>${safe(t.title)}</h3><small>${safe(t.year||'')} · ${t.type==='tv'?'TV Series':'Movie'}</small></div></article>`).join('');
  document.querySelectorAll('.card').forEach(c=>{
    io.observe(c);
    const open=()=>openTitle(allTitles.find(t=>String(t.id)===c.dataset.id));
    c.addEventListener('click',open);
    c.addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();open()}});
    if(matchMedia('(hover:hover)').matches){
      c.addEventListener('mousemove',e=>{const r=c.getBoundingClientRect(),x=(e.clientX-r.left)/r.width-.5,y=(e.clientY-r.top)/r.height-.5;c.style.transform=`perspective(700px) rotateY(${x*10}deg) rotateX(${-y*10}deg) translateY(-4px)`});
      c.addEventListener('mouseleave',()=>c.style.transform='');
    }
  });
}
async function load(){
  skeletons();
  try{
    const [td,pd]=await Promise.all([api('titles.php'),api('providers.php')]);
    allTitles=td.titles||[];
    providers=(pd.providers||[]).filter(p=>Number(p.enabled)===1);
    renderTitles();
  }catch(e){$('grid').innerHTML='';$('status').textContent='Could not load catalogue: '+e.message+' — check api/config.php and database setup.'}
}

/* ---------- Player ---------- */
function makeUrl(p,t,s=1,e=1){
  const tpl=t.type==='tv'?p.tv_template:p.movie_template;
  return tpl.replaceAll('{tmdbId}',encodeURIComponent(t.tmdb_id||'')).replaceAll('{season}',String(s)).replaceAll('{episode}',String(e)).replaceAll('{color}','f3264d').replaceAll('{color_name}','red');
}
// A new iframe is built every time so the sandbox setting really applies.
function mountFrame(url,sandboxed){
  const st=$('stage');st.querySelector('iframe')?.remove();
  $('stageMsg').classList.remove('hide');
  const f=document.createElement('iframe');
  f.title='NOXFLIX player';f.allow=ALLOW;f.referrerPolicy='no-referrer';f.allowFullscreen=true;
  if(sandboxed)f.setAttribute('sandbox',SANDBOX);
  f.addEventListener('load',()=>$('stageMsg').classList.add('hide'));
  f.src=url;st.insertBefore(f,$('stageMsg'));
}
function play(){
  if(!T||!P)return;
  mountFrame(makeUrl(P,T,S,E),Number(P.sandbox??1)===1);
  $('playerSub').textContent=T.type==='tv'?`Season ${S} · Episode ${E} · ${P.name}`:`Movie · ${P.name}`;
  store.set('nox:'+T.id,{s:S,e:E,p:P.provider_key});
}
function renderEpisodes(){
  const n=Number(T.episodes)||30;
  $('epGrid').innerHTML=Array.from({length:n},(_,i)=>`<button type="button" class="chip${i+1===E?' on':''}" data-e="${i+1}">${i+1}</button>`).join('');
  $('epGrid').querySelector('.on')?.scrollIntoView({block:'nearest'});
}
function setEpisode(e,run=true){
  const max=Number(T.episodes)||30;
  E=Math.min(Math.max(1,e),max);
  document.querySelectorAll('#epGrid .chip').forEach(c=>c.classList.toggle('on',Number(c.dataset.e)===E));
  document.querySelector('#epGrid .on')?.scrollIntoView({block:'nearest',inline:'nearest'});
  if(run)play();
}
function pickProvider(p,btn){
  P=p;
  document.querySelectorAll('#providerbar button').forEach(x=>x.classList.remove('active'));
  btn.classList.add('active');
  play();
}
function openTitle(t){
  if(!t)return;
  T=t;P=null;
  const saved=store.get('nox:'+t.id)||{};
  S=t.type==='tv'?(saved.s||1):1;E=t.type==='tv'?(saved.e||1):1;
  $('playerTitle').textContent=t.title;
  $('playerPoster').src=poster(t);
  $('playerSub').textContent=t.type==='tv'?'Pick season, episode & server':'Pick a server';
  $('stage').querySelector('iframe')?.remove();
  $('stageMsg').textContent='Loading player…';$('stageMsg').classList.remove('hide');
  const tv=t.type==='tv';
  $('tvControls').hidden=!tv;$('prevEpisode').hidden=!tv;$('nextEpisode').hidden=!tv;
  if(tv){
    const ns=Number(t.seasons)||10;
    $('seasonSelect').innerHTML=Array.from({length:ns},(_,i)=>`<option value="${i+1}"${i+1===S?' selected':''}>Season ${i+1}</option>`).join('');
    renderEpisodes();
  }
  $('providerbar').innerHTML='';
  $('playerModal').classList.add('open');$('playerModal').scrollTop=0;
  document.body.style.overflow='hidden';
  if(!providers.length){$('stageMsg').textContent='No servers are enabled right now.';return}
  const pref=providers.find(p=>p.provider_key===saved.p)||providers[0];
  providers.forEach(p=>{
    const b=document.createElement('button');b.type='button';b.textContent=p.name;
    b.addEventListener('click',()=>pickProvider(p,b));
    $('providerbar').appendChild(b);
    if(p===pref)pickProvider(p,b);
  });
  $('playerHint').textContent=tv?'Tap an episode number to switch. Blank screen? Try another server below.':'Blank screen? Try another server below.';
}
function closePlayer(){
  exitFs();
  $('playerModal').classList.remove('open');
  $('stage').querySelector('iframe')?.remove();
  document.body.style.overflow='';
  T=null;P=null;
}

/* ---------- Fullscreen (native, with iPhone fallback) ---------- */
const fsEl=()=>document.fullscreenElement||document.webkitFullscreenElement;
function pseudoFs(on){$('stage').classList.toggle('pseudo-fs',on)}
function exitFs(){
  if(fsEl())(document.exitFullscreen||document.webkitExitFullscreen).call(document);
  pseudoFs(false);
}
function toggleFs(){
  if(fsEl()||$('stage').classList.contains('pseudo-fs'))return exitFs();
  const st=$('stage'),req=st.requestFullscreen||st.webkitRequestFullscreen;
  if(!req)return pseudoFs(true);
  try{const r=req.call(st);if(r&&r.catch)r.catch(()=>pseudoFs(true))}catch{pseudoFs(true)}
  try{screen.orientation?.lock?.('landscape').catch(()=>{})}catch{}
}

/* ---------- Events ---------- */
$('search').addEventListener('input',renderTitles);
$('filter').addEventListener('change',renderTitles);
$('closePlayer').addEventListener('click',closePlayer);
$('playerModal').addEventListener('click',e=>{if(e.target===$('playerModal'))closePlayer()});
document.addEventListener('keydown',e=>{if(e.key!=='Escape')return;if($('stage').classList.contains('pseudo-fs'))pseudoFs(false);else closePlayer()});
$('fsBtn').addEventListener('click',toggleFs);
$('exitFs').addEventListener('click',exitFs);
$('reloadBtn').addEventListener('click',play);
$('seasonSelect').addEventListener('change',()=>{S=Number($('seasonSelect').value);E=1;renderEpisodes();play()});
$('epGrid').addEventListener('click',e=>{const c=e.target.closest('.chip');if(c)setEpisode(Number(c.dataset.e))});
$('prevEpisode').addEventListener('click',()=>T&&setEpisode(E-1));
$('nextEpisode').addEventListener('click',()=>T&&setEpisode(E+1));
addEventListener('scroll',()=>$('nav').classList.toggle('scrolled',scrollY>20),{passive:true});
addEventListener('mousemove',e=>{if(scrollY>500)return;const x=e.clientX/innerWidth-.5,y=e.clientY/innerHeight-.5;document.querySelectorAll('.orb').forEach((o,i)=>o.style.translate=`${x*(i?-40:40)}px ${y*30}px`)},{passive:true});
load();
