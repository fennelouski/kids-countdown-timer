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
// This display-only show lives outside the saved timer. Stopping launches
// leaves every rocket already in the air free to burst and fall.
function dateFireworks(canvas) {
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  const colors=['#ffae43','#41edff','#ff598a','#79ffbe','#d69aff'];
  let playing=false, shells=[], frame, next, index;

  function launch(now) {
    const side=index%2 ? 1 : -1;
    shells.push({start:now,side,index});
    if(index%3===0) shells.push({start:now,side:-side,index});
    shells=shells.slice(-12);
    next=now+950;
    index++;
  }
  function paint(ctx,{start,side,index},now,w,h) {
    const age=(now-start)/1000, unit=Math.min(w,h);
    const x=w*(.5+side*(.26+.055*Math.sin(index*5))), y=h*(.20+.045*Math.cos(index*3));
    const size=unit*.003;
    if(age<1) {
      ctx.fillStyle='#ffcf65';
      for(let i=0;i<26;i++) {
        const t=(age-i*.012)/.7;
        if(t<0 || t>1)continue;
        ctx.globalAlpha=1-i/26;
        ctx.beginPath();
        ctx.arc(x+side*w*.14*(1-t),y+(h*.9-y)*(1-t)**2,size*(2-i/15),0,Math.PI*2);
        ctx.fill();
      }
    }
    const t=age-.7;
    if(t<0)return;
    const tint=index%4===2 ? '#ff598a' : colors[(index+(side>0?1:0))%colors.length];
    const distance=time=>unit*.21*(1-Math.exp(-3*time));
    const fall=time=>unit*.065*time*time;
    const tail=Math.max(0,t-.18);
    const reach=distance(t), trail=distance(tail);
    for(let i=0;i<96;i++) {
      const a=i*2.399963, c=Math.cos(a), s=Math.sin(a);
      let r=Math.sqrt(1-(i/48-1)**2)*(.85+.15*Math.cos(11*i+index)), dx=c*r, dy=s*r;
      if(index%4===1) {
        r=i%3 ? 1 : .58;
        dx=c*r; dy=s*r;
      } else if(index%4===2) {
        dx=s**3; dy=(-13*c+5*Math.cos(2*a)+2*Math.cos(3*a)+Math.cos(4*a))/16;
      }
      const px=x+dx*reach, py=y+dy*reach+fall(t);
      ctx.globalAlpha=Math.min(1,Math.max(0,(2.6-t)*.75))*(.75+.25*Math.cos(i+6*t));
      ctx.strokeStyle=ctx.fillStyle=i%5 ? tint : '#fff9d2';
      ctx.beginPath();
      ctx.arc(px,py,size*1.25,0,2*Math.PI);
      ctx.fill();
      ctx.globalAlpha*=.52;
      ctx.lineWidth=size;
      ctx.beginPath();
      ctx.moveTo(x+dx*trail,y+dy*trail+fall(tail));
      ctx.lineTo(px,py);
      ctx.stroke();
      ctx.globalAlpha*=.26;
      ctx.beginPath();
      ctx.arc(px,py,size*4,0,2*Math.PI);
      ctx.fill();
    }
  }
  function render() {
    cancelAnimationFrame(frame);
    const now=performance.now();
    if(reduced.matches) { shells=[]; index=0; }
    shells=shells.filter(shell=>now-shell.start<3400);
    if(playing && (reduced.matches || now>=next)) launch(reduced.matches ? now-1500 : now);
    canvas.hidden=!shells.length;
    if(canvas.hidden)return;
    const ratio=Math.min(devicePixelRatio,2);
    const w=Math.round(canvas.clientWidth*ratio), h=Math.round(canvas.clientHeight*ratio);
    if(canvas.width!==w || canvas.height!==h) { canvas.width=w; canvas.height=h; }
    const ctx=canvas.getContext('2d');
    ctx.clearRect(0,0,w,h);
    ctx.save();
    ctx.globalCompositeOperation='lighter';
    for(const shell of shells)paint(ctx,shell,now,w,h);
    ctx.restore();
    if(!reduced.matches)frame=requestAnimationFrame(render);
  }
  reduced.addEventListener('change',render);
  return {
    get playing(){return playing;},
    toggle(){
      playing=!playing;
      next=index=0;
      render();
    },
    reset(){
      playing=false;
      shells=[];
      render();
    }
  };
}
const fireworks=dateFireworks(el('fireworks'));
function tick(){
  if(!timer){if(mode==='event')draw(span());return;}
  const left=timer.paused??Math.max(0,timer.end-Date.now());
  draw(left);
  el('bar').style.width=mode==='duration'?100*(1-left/timer.total)+'%':'0';
  const message=left===0?(mode==='event'?'The day is here!':'Time’s up!'):timer.paused?'Paused':'';
  if(el('state').textContent!==message)el('state').textContent=message;
  el('pause').hidden=left===0;
  el('restart').hidden=mode==='event';
  el('pause').textContent=mode==='event' ? (fireworks.playing?'Pause fireworks':'Play fireworks')
                                         : (timer.paused?'Resume':'Pause');
  if(left===0 && !timer.finished){fireworks.reset();timer.finished=true;persist();}
}
function play(){
  document.body.classList.add('play');
  form.hidden=true;
  el('controls').hidden=el('expand').hidden=false;
  previous=null;
  tick();
  stage.scrollIntoView({block:'nearest'});
  el(mode==='event' && !timer.finished ? 'pause' : 'edit').focus({preventScroll:true});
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
  if(mode==='event'){
    if(timer.end>Date.now())fireworks.toggle();
    tick();
    return;
  }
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
  fireworks.reset();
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
  if(result.event) {
    const {end,name}=TimerDecision.holiday(result.event);
    el('date').value=localTime(new Date(end));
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
