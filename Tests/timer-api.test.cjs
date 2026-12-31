const test = require('node:test');
const assert = require('node:assert/strict');
const api = require('../Website/api/timer.js');
const {parse,decide,holiday} = require('../Website/decision.js');
const config = text => decide(parse(text)?.request);
test('phrases, explicit duration, scene priority, size and dates',()=>{
  assert.equal(config('20-minute countdown timer').seconds,1200);
  assert.equal(config('eighteen minutes for bedtime').theme,'goodnight');
  assert.equal(config('get ready for bed').seconds,1200);
  assert.equal(config('1 hour and twenty-five minutes for homework').seconds,5100);
  assert.equal(config('1h30m').seconds,5400);
  assert.equal(config('an hour and a half').seconds,5400);
  assert.equal(config('half an hour for a story').seconds,1800);
  assert.equal(config('cleanup with a dragon').theme,'fuseDragon');
  assert.equal(config('cleanup with a dragon').seconds,300);
  assert.equal(config('coaster with huge text').size,150);
  assert.equal(config('30 seconds for breathing').seconds,30);
  assert.equal(config('countdown to Christmas').event,'christmas');
  assert.equal(config('10 minutes Christmas').mode,'duration');
  assert.equal(config('New Year’s Eve').event,'newyear');
  assert.equal(config('NYE').event,'newyear');
  for(const phrase of ['','-5 minutes','0 minutes','10 or 20 minutes','100 hours','5.5 minutes','3 minutes 5 min','unknown','5 minutes tomorrow','9'.repeat(300)])
    assert.equal(config(phrase),null,phrase);
});
test('New Year suggestions use the incoming Gregorian year and local midnight',()=>{
  for(const year of [2026,2027,2031]) {
    const midnight=+new Date(year+1,0,1);
    const expected={end:midnight,name:String(year+1)};
    assert.deepEqual(holiday('newyear',new Date(year,0,1)),expected);
    assert.deepEqual(holiday('newyear',midnight-1),expected);
    assert.deepEqual(holiday('newyear',midnight),{end:+new Date(year+2,0,1),name:String(year+2)});
  }
  assert.deepEqual(holiday('christmas',new Date(2026,9,31)),{end:+new Date(2026,11,25),name:'Christmas'});
  assert.deepEqual(holiday('halloween',new Date(2026,9,31)),{end:+new Date(2027,9,31),name:'Halloween'});
});
test('no raw description, name or unknown values in suggested payload',()=>{
  const data=parse('18 minutes for Sam bedtime').request;
  assert.deepEqual(data,{seconds:1080,cues:['sleep'],size:100});
  assert.equal(decide({...data,cues:['Sam']}),null);
});
test('API method, schema, limits and response',()=>{
  function call(body,method='POST',mime='application/json'){
    const res={setHeader(){},status(s){this.code=s;return this},end(){},json(data){this.data=data}};
    api({method,body,headers:{'content-type':mime}},res);
    return res;
  }
  assert.equal(call({},'GET').code,405);
  assert.equal(call({},'POST','text/plain').code,415);
  assert.equal(call({text:'x'.repeat(2100)}).code,413);
  assert.equal(call({text:'unknown'}).code,422);
  assert.equal(call({text:'5 minute cleanup'}).data.theme,'blocks');
  assert.equal(call({seconds:900,cues:['coaster']}).data.theme,'coaster');
});
