import test from 'node:test'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { randomUUID } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { valid, store, intake, dashboard } from '../Tools/Insights/server.mjs'
const batch = () => ({platform:'iOS', nonce:randomUUID(), counts:{duration:4,short:4,castle:4}})
test('all client counters accepted, arbitrary fields rejected', () => {
  const swift=readFileSync(new URL('../Sources/Usage.swift',import.meta.url),'utf8')
  const names=swift.split('enum Action:')[1].split('}')[0].split('case ').slice(1)
    .flatMap(line=>line.trim().split(/,\s*/))
  assert.equal(names.length,24)
  for(const name of names) assert.ok(valid({...batch(),counts:{[name]:1}}),name)
  for(const counts of [{title:1},{timerID:1},{date:'2026'},{date:0},{date:10000},{date:-3},{date:1.2},{date:true},[],{}])
    assert.equal(valid({...batch(),counts}),false)
  for(const fields of [{email:'example'},{nonce:'device'},{platform:'other'},{screenshot:'image'}])
    assert.equal(valid({...batch(),...fields}),false)
})
test('intake separates private reports, deduplicates retries, stores only totals', async t => {
  const db=store(':memory:')
  const servers=[intake(db),dashboard(db)]
  t.after(()=>{for(const s of servers)s.close();db.close()})
  const [url,admin]=await Promise.all(servers.map(async s=>{
    s.listen(0,'127.0.0.1');await once(s,'listening')
    return 'http://127.0.0.1:'+s.address().port
  }))
  const post=(body,headers={})=>fetch(url+'/api/usage',{method:'POST',body:JSON.stringify(body),headers:{'Content-Type':'application/json',...headers}})
  const b=batch()
  assert.equal((await post(b)).status,204)
  assert.equal((await post(b)).status,204)
  assert.equal((await post(batch())).status,204)
  assert.equal((await post({...batch(),platform:'tvOS'})).status,204)
  assert.equal((await post({...b,extra:'private'})).status,400)
  assert.equal((await post(b,{Origin:'https://example.org'})).status,415)
  assert.equal((await post('a'.repeat(1200))).status,413)
  assert.equal((await fetch(url+'/totals')).status,404)
  assert.equal((await fetch(url+'/api/usage')).status,404)
  assert.equal((await fetch(admin)).status,200)
  const report=await (await fetch(admin+'/totals')).json()
  assert.equal(report.length,6)
  assert.equal(report.find(r=>r.platform==='iOS'&&r.action==='duration').n,8)
  assert.equal(report.find(r=>r.platform==='tvOS'&&r.action==='castle').n,4)
  for(const row of report)assert.deepEqual(Object.keys(row).sort(),['action','day','n','platform'])
})

test('emailed counts stay separate and cannot inject text into dashboard', async () => {
  const {runInNewContext} = await import('node:vm')
  const html=readFileSync(new URL('../Tools/Insights/index.html',import.meta.url),'utf8')
  const script=html.split('<script>')[1].split('</script>')[0]
  const elements=new Map()
  const element=()=>({style:{},children:[],append(item){this.children.push(item)},replaceChildren(){this.children=[]}})
  const document={createElement:element,querySelector(key){
    if(!elements.has(key)) elements.set(key,element())
    return elements.get(key)
  }}
  const $=document.querySelector
  $('#days').value='30'
  let calls=0
  runInNewContext(script,{document,fetch:async()=>{calls++;return {ok:true,json:async()=>[]}}})
  await new Promise(resolve=>setImmediate(resolve))
  $('#counts').value='duration=8 date=2 castle=6'
  $('#inspect').onclick()
  assert.equal($('aside').children[0].children[0].textContent,'10')
  $('#counts').value='duration=1 title=private'
  $('#inspect').onclick()
  assert.ok($('#error').textContent)
  $('#clear').onclick()
  assert.equal($('aside').children[0].children[0].textContent,'0')
  assert.equal(calls,1)
})
