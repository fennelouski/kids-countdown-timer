'use strict';
const el = id => document.getElementById(id);
const stage = el('stage'), form = el('builder'), clock = el('clock');
const parts = ['hours','minutes','seconds'].map(el);
const choices = ['Moon Castle','Valley','Coral Garden','Balloon Valley','Sky Lanterns'];
const key = 'countdown-v1';
let textSize = 100;
let mode = 'duration', scene = 0, timer = null, previous;
const localTime = date => new Date(+date-date.getTimezoneOffset()*60000).toISOString().slice(0,16);
el('date').value = localTime(new Date(Date.now()+86400000));
function setScene(i) {
  scene=i;
  el('sceneName').textContent=choices[i];
  stage.style.backgroundImage=el('scenes').children[i].style.backgroundImage;
  [...el('scenes').children].forEach((b,n)=>b.setAttribute('aria-pressed',String(n===i)));
}
choices.forEach((label,i)=>{
  const button=document.createElement('button');
  button.type='button';
  button.setAttribute('aria-label',label);
  button.title=label;
  button.style.backgroundImage='url(/'+label.replaceAll(' ','')+'.jpg)';
  button.onclick=()=>setScene(i);
  el('scenes').append(button);
});
for(let i=0;i<25;i++) {
  const dot=document.createElement('i');
  dot.style.cssText='left:'+Math.random()*100+'%;top:'+Math.random()*100+'%;animation-delay:-'+Math.random()*18+'s';
  el('sky').append(dot);
}
function select(type) {
  mode=type;
  const date=mode==='event';
  el('event').setAttribute('aria-pressed',String(date));
  el('duration').setAttribute('aria-pressed',String(!date));
  el('times').hidden=date;
  parts.forEach(p=>p.disabled=date);
  el('date').disabled=el('dateLabel').hidden=!date;
  preview();
}
el('event').onclick=()=>select('event');
el('duration').onclick=()=>select('duration');
function duration() {
  return parts.reduce((n,p)=>60*n+Number(p.value),0)*1000;
}
function span() {
  return mode==='duration'?duration():Date.parse(el('date').value)-Date.now();
}
function draw(ms) {
  const seconds=Math.max(0,Math.ceil(ms/1000)||0);
  const pad=n=>String(n).padStart(2,'0');
  const days=mode==='event'?Math.floor(seconds/86400):0;
  const hours=Math.floor(seconds/3600)-days*24;
  const final=timer && mode==='duration' && seconds<=9;
  const value=final?String(seconds):(days?days+'d ':'')+(hours||days?pad(hours)+':':'')+pad(Math.floor(seconds/60)%60)+':'+pad(seconds%60);
  if(value===previous)return;
  previous=value;
  clock.classList.toggle('long',value.length>6);
  clock.textContent=value;
  clock.style.setProperty('--zoom', String(textSize/100));
  clock.style.animation='none';
  if(final && !timer.paused) {
    void clock.offsetWidth;
    clock.style.animation='pulse .88s ease-out';
  }
}
function preview() {
  el('title').textContent=el('name').value.trim()||'My countdown';
  parts[2].setCustomValidity('');
  el('date').setCustomValidity('');
  draw(span());
}
form.oninput=preview;
function persist(){
  try {
    if(timer) localStorage.setItem(key,JSON.stringify(timer));
    else localStorage.removeItem(key);
  } catch { /* Countdown still works when storage is disabled. */ }
}
function tick(){
  if(!timer){if(mode==='event')draw(span());return;}
  const left=timer.paused??Math.max(0,timer.end-Date.now());
  draw(left);
  el('bar').style.width=mode==='duration'?100*(1-left/timer.total)+'%':'0';
  const message=left===0?(mode==='event'?'The day is here!':'Time’s up!'):timer.paused?'Paused':'';
  if(el('state').textContent!==message)el('state').textContent=message;
  el('pause').hidden=mode==='event'||left===0;
  el('restart').hidden=mode==='event';
  el('pause').textContent=timer.paused?'Resume':'Pause';
  if(left===0 && !timer.finished){timer.finished=true;persist();}
}
function play(){
  document.body.classList.add('play');
  form.hidden=true;
  el('controls').hidden=el('expand').hidden=false;
  previous=null;
  tick();
  stage.scrollIntoView({block:'nearest'});
  el('edit').focus({preventScroll:true});
}
form.onsubmit=e=>{
  e.preventDefault();
  if (document.activeElement===el("phrase")) { configure(); return; }
  const total=span();
  if(!Number.isFinite(total)||total<=0){
    const date=mode==='event';
    const input=date?el('date'):parts[2];
    input.setCustomValidity(date?'Choose a future date and time.':'Enter at least one second.');
    input.reportValidity();
    return;
  }
  timer={mode,scene,textSize,name:el('name').value,total,end:mode==='event'?Date.parse(el('date').value):Date.now()+total};
  persist(); play();
};
el('pause').onclick=()=>{
  if(timer.paused){timer.end=Date.now()+timer.paused;delete timer.paused;}
  else if(timer.end>Date.now())timer.paused=timer.end-Date.now();
  persist(); tick();
};
el('restart').onclick=()=>{
  timer.end=Date.now()+timer.total;
  delete timer.paused;delete timer.finished;
  persist(); tick();
};
function expand(on){
  stage.classList.toggle('big',on);
  el('expand').setAttribute('aria-label',on?'Shrink timer':'Expand timer');
  for(const item of document.querySelectorAll('header,footer,aside,.note'))item.hidden=on;
}
el('expand').onclick=()=>expand(!stage.classList.contains('big'));
document.addEventListener('keydown',e=>{if(e.key==='Escape')expand(false);});
el('edit').onclick=()=>{
  expand(false);
  timer=null;persist();
  document.body.classList.remove('play');
  form.hidden=false;
  el('controls').hidden=el('expand').hidden=true;
  el('state').textContent='';
  el('bar').style.width='0';
  preview();
  el('name').focus();
};
try {
  const saved=JSON.parse(localStorage.getItem(key));
  if(saved && ['event','duration'].includes(saved.mode) && Number.isInteger(saved.scene) && choices[saved.scene] &&
     typeof saved.name==='string' && Number.isFinite(saved.end) && saved.total>0) {
    el('name').value=saved.name;
    if(saved.mode==='event')el('date').value=localTime(new Date(saved.end));
    else parts.forEach((p,i)=>p.value=Math.floor(saved.total/[3600000,60000,1000][i])%(i?60:100));
    if([75,100,125,150].includes(saved.textSize)) textSize=saved.textSize;
    mode=saved.mode;scene=saved.scene;timer=saved;
  }
} catch {}
setScene(scene); select(mode);
if(timer)play();
setInterval(tick,200);
document.addEventListener('visibilitychange',tick);

const phrase=el('phrase'), waiting=el('waiting'), feedback=el('feedback');
const speedKey='countdown-latency-v1';
let speed={samples:[],until:0};
try {
  const stored=JSON.parse(localStorage.getItem(speedKey));
  if(Array.isArray(stored?.samples)&&stored.samples.every(Number.isFinite)&&Number.isFinite(stored.until)) speed=stored;
} catch {}
function measure(ms) {
  speed.samples=[...speed.samples,ms].slice(-5);
  if(speed.samples.length===5 && speed.samples.reduce((a,b)=>a+b,0)>25000)
    speed={samples:[],until:Date.now()+1800000};
  try { localStorage.setItem(speedKey,JSON.stringify(speed)); } catch {}
}
async function suggestion(request,local) {
  if(speed.until>Date.now() || !navigator.onLine) return local;
  const controller=new AbortController();
  const start=performance.now();
  let skipped=false, timeout;
  const stop=new Promise(resolve=>{
    timeout=setTimeout(()=>resolve(local),9500);
    el('skip').onclick=waiting.oncancel=e=>{ e.preventDefault(); skipped=true; resolve(local); };
  });
  waiting.showModal();
  try {
    const remote=fetch('/api/timer',{method:'POST',credentials:'omit',redirect:'error',
      headers:{'Content-Type':'application/json'},body:JSON.stringify(request),signal:controller.signal})
      .then(r=>r.ok?r.json():null).then(result=>{
        if (!result || result.mode!==local.mode || result.event!==local.event ||
            result.seconds!==local.seconds || result.size!==local.size ||
            !(Number.isInteger(result.scene)&&choices[result.scene] || result.scene===null&&local.scene===null)) return local;
        return result;
      }).catch(()=>local);
    return await Promise.race([remote,stop]);
  } catch { return local; }
  finally {
    clearTimeout(timeout);
    controller.abort();
    waiting.close();
    if(!skipped) measure(performance.now()-start);
  }
}
async function configure() {
  if(waiting.open || timer) return;
  const parsed=TimerDecision.parse(phrase.value);
  const local=TimerDecision.decide(parsed?.request);
  if(!local) {
    feedback.textContent='Try a single duration, like “20 minutes for reading”, or choose the time below.';
    phrase.focus();
    return;
  }
  const result=await suggestion(parsed.request,local);
  if (timer) return;
  const holidays={christmas:[11,25,'Christmas'],halloween:[9,31,'Halloween'],newyear:[11,31,'New Year’s Eve']};
  if(result.event) {
    const [month,day,name]=holidays[result.event];
    const date=new Date(new Date().getFullYear(),month,day);
    if(+date<=Date.now()) date.setFullYear(date.getFullYear()+1);
    el('date').value=localTime(date);
    el('name').value=name;
  } else {
    parts.forEach((p,i)=>p.value=Math.floor(result.seconds/[3600,60,1][i])%(i?60:100));
    el('name').value=parsed.name || 'My countdown';
  }
  previous=null;
  textSize=result.size;
  setScene(result.scene??Math.floor(Math.random()*choices.length));
  select(result.mode);
  phrase.value='';
  feedback.textContent='Ready to start. You can change any detail below.';
  form.querySelector('.primary').focus({preventScroll:true});
}
el('apply').onclick=configure;
phrase.onkeydown=e=>{ if(e.key==='Enter'&&!e.isComposing){ e.preventDefault(); configure(); } };
