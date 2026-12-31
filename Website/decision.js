'use strict';
// The browser and the API use the same bounded vocabulary and offline defaults.
// Only canonical cues and the requested duration cross the network.
const TimerDecision = (() => {
  const profiles = [
    // Cue, synonyms, tvOS theme, browser scenery, suggested minutes
    ['dragon','dragon dragons','fuseDragon',4,10],
    ['coaster','coaster coasters rollercoaster','coaster',3,15],
    ['castle','castle','goodnight',0,20],
    ['balloon','balloon balloons','clockBalloonValley',3,15],
    ['lantern','lantern lanterns','clockSkyLanterns',4,15],
    ['valley','valley meadow spring','clockValley',1,15],
    ['ocean','ocean coral fish underwater aquarium sea beach swim','clockCoralGarden',2,15],
    ['space','space stars rocket planets','clockStarObservatory',4,15],
    ['party','party birthday celebration','confetti',3,30],
    ['bath','bath bathtime bubbles','fuseBubbleBath',2,10],
    ['sleep','bed bedtime pajamas pyjamas sleep nap sleepy goodnight','goodnight',0,20],
    ['clean','clean cleanup tidy toys chores cleaning tidying','blocks',3,5],
    ['read','read reading story stories storytime books book','clockSkyLanterns',4,15],
    ['focus','study studying homework practice focus work pomodoro','clockValley',1,25],
    ['relax','breathe breathing rest calm meditate quiet yoga','clockLotusPond',2,5],
    ['play','play playtime recess break games','clockBalloonValley',3,10],
    ['random','random shuffle surprise','random',null,30],
    ['christmas','christmas','fuseChristmasTree',0,null],
    ['halloween','halloween','pumpkin',4,null],
    ['newyear','newyear nye','fuseDisco',4,null]
  ];
  const aliases = new Map(profiles.flatMap(([cue, words]) => words.split(' ').map(word => [word,cue])));
  const units = {h:3600,m:60,s:1};
  const words = 'zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen'.split(' ');
  const tens = 'twenty thirty forty fifty sixty seventy eighty ninety'.split(' ');
  function parse(text) {
    if (typeof text !== 'string' || !text.trim() || text.length > 240) return null;
    let input = text.toLowerCase().trim().replace(/\bnew year(?:['’]?s)?(?: eve)?\b/g, 'newyear');
    if (/(?:^|\s)[−-]\s*\d|\d[.,:/-]\d|\b(or|minus|negative|point|except|without|not|no)\b/.test(input)) return null;
    input = input.replace(/(\d)(h|m)(?=\d)/g,'$1$2 ')
      .replace(/\b(?:an?|one) hour and a half\b/g,'90 minutes')
      .replace(/\b(?:half (?:an? )?hour|(?:an? )?half-hour)\b/g,'30 minutes')
      .replace(/\b(?:a )?quarter (?:of )?(?:an? )?hour\b/g,'15 minutes')
      .replace(/\b(?:a|an) (?=hour|minute|second)/g,'1 ')
      .replace(/\b(twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)(?:[ -](one|two|three|four|five|six|seven|eight|nine))?\b/g,
        (_,a,b) => (tens.indexOf(a)+2)*10+(b ? words.indexOf(b) : 0))
      .replace(/\b[a-z]+\b/g,w=>words.includes(w)?words.indexOf(w):w);
    let seconds = 0, seen = new Set(), invalid = false;
    const rest = input.replace(/\b(\d+)\s*-?\s*(hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)(?=\b|\d)/g,(_,n,u)=>{
      if (seen.has(u[0])) invalid=true;
      seen.add(u[0]);
      seconds+=Number(n)*units[u[0]];
      return ' ';
    });
    if (invalid || /\d|\b(half|quarter|hours?|minutes?|seconds?|days?|weeks?|tomorrow|today|at|tonight|next|yesterday|hundred|thousand)\b/.test(rest)) return null;
    const tokens = rest.match(/[a-z]+/g) || [];
    const cues = [...new Set(tokens.map(w=>aliases.get(w)).filter(Boolean))];
    const size = /\b(huge|giant|extra large)\b/.test(rest)?150:/\b(large|big)\b/.test(rest)?125:/\bsmall\b/.test(rest)?75:100;
    const name = rest.replace(/\b(please|set|make|create|me|a|an|the|and|timer|countdown|for|to|until|called|named|with|in|extra|large|big|small|huge|giant|digits|numbers|text)\b/g,' ')
      .replace(/\s+/g,' ').trim().slice(0,42);
    return {request:{seconds:seen.size?seconds:null,cues,size}, name:name.charAt(0).toUpperCase()+name.slice(1)};
  }
  function decide(input) {
    if (!input || !Array.isArray(input.cues)) return null;
    const {seconds,cues,size=100}=input;
    if (cues.length>profiles.length || !cues.every(c=>profiles.some(p=>p[0]===c)) ||
        ![75,100,125,150].includes(size) ||
        (seconds!==null && (!Number.isInteger(seconds)||seconds<1||seconds>359999))) return null;
    const matches = profiles.filter(p=>cues.includes(p[0]));
    const events = matches.filter(p=>p[4]===null);
    if (events.length>1 || (!matches.length && seconds===null)) return null;
    const event = seconds===null && events.length ? events[0][0] : null;
    const activity = matches.find(p=>['sleep','clean','read','focus','bath','play'].includes(p[0]));
    const visual = matches.find(p=>p[0]==='random') || matches[0] || ['timer','','beams',1,10];
    return {mode:event?'event':'duration',event,seconds:event?null:seconds??(activity||visual)[4]*60,
      scene:visual[3],theme:visual[2],size};
  }
  // Resolve calendar dates in the browser's local time zone, never on the API host.
  const holidays = new Map([
    ['christmas',[11,25,'Christmas']],
    ['halloween',[9,31,'Halloween']],
    ['newyear',[0,1]]
  ]);
  function holiday(event, now=Date.now()) {
    if (!holidays.has(event)) return null;
    const [month,day,title] = holidays.get(event);
    const target = new Date(new Date(now).getFullYear(),month,day);
    if (+now >= +target) target.setFullYear(target.getFullYear()+1);
    return {end:+target,name:title ?? String(target.getFullYear())};
  }
  return {parse,decide,holiday};
})();
if(typeof module!=='undefined') module.exports=TimerDecision;
