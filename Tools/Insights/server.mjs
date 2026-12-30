// Run behind a first-party reverse proxy. Expose POST /api/usage only.
// The dashboard listens on a separate loopback port.
import { DatabaseSync } from 'node:sqlite'
import { createServer } from 'node:http'
import { readFileSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'

const actions = new Set(('launch create edit delete duration date finish restart pause resume adjust ' +
  'photo video export airplay coaster fuse scenery castle webSling hwvh other short medium long').split(' '))
const platforms = new Set(['iOS','macOS','tvOS'])
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const object = v => v && typeof v === 'object' && !Array.isArray(v)

export function valid(batch) {
  if (!object(batch) || Object.keys(batch).sort().join(',') !== 'counts,nonce,platform' ||
      typeof batch.nonce !== 'string' || !uuid.test(batch.nonce) ||
      !platforms.has(batch.platform) || !object(batch.counts)) return false
  const rows = Object.entries(batch.counts)
  return rows.length > 0 && rows.every(([k,n]) => actions.has(k) &&
    Number.isSafeInteger(n) && n > 0 && n <= 9999)
}

export function store(path) {
  const db = new DatabaseSync(path)
  db.exec(`PRAGMA secure_delete=ON;
    CREATE TABLE IF NOT EXISTS totals(day TEXT, platform TEXT, action TEXT, n INTEGER,
      PRIMARY KEY(day,platform,action));
    CREATE TABLE IF NOT EXISTS receipts(nonce TEXT PRIMARY KEY, day TEXT);
    CREATE INDEX IF NOT EXISTS expiry ON receipts(day);`)
  const add = db.prepare(`INSERT INTO totals VALUES(date('now'),?,?,?)
    ON CONFLICT(day,platform,action) DO UPDATE SET n=n+excluded.n`)
  const receipt = db.prepare("INSERT OR IGNORE INTO receipts VALUES(?,date('now'))")
  const prune = () => db.exec(`DELETE FROM receipts WHERE day < date('now','-7 days');
    DELETE FROM totals WHERE day < date('now','-89 days');`)
  prune()
  const cleanup = setInterval(prune, 3600000)
  cleanup.unref()
  return {
    add(batch) {
      if (!valid(batch)) return 400
      db.exec('BEGIN IMMEDIATE')
      try {
        if (receipt.run(batch.nonce.toLowerCase()).changes) {
          for (const [key,n] of Object.entries(batch.counts)) add.run(batch.platform,key,n)
        }
        db.exec('COMMIT')
        return 204
      } catch (e) { db.exec('ROLLBACK'); throw e }
    },
    report: () => db.prepare("SELECT * FROM totals WHERE day >= date('now','-89 days') ORDER BY day DESC").all(),
    close() { clearInterval(cleanup); db.close() }
  }
}

export function intake(db) {
  let window = 0, count = 0
  return createServer({requestTimeout: 10000}, async (req,res) => {
    res.setHeader('Cache-Control','no-store')
    function end(status) { res.writeHead(status); res.end() }
    if (req.url !== '/api/usage' || req.method !== 'POST') return end(404)
    if (req.headers.origin || !/^application\/json(?:;|$)/i.test(req.headers['content-type'] || '')) return end(415)
    const now = Math.floor(Date.now()/60000)
    if (now !== window) { count = 0; window = now }
    if (++count > 300) return end(429)
    const size = Number(req.headers['content-length'])
    if (!Number.isInteger(size) || size < 1 || size > 1024) return end(413)
    let batch
    try {
      let data = ''
      for await (const chunk of req) data += chunk.toString('latin1')
      batch = JSON.parse(data)
    } catch { return end(400) }
    try { end(db.add(batch)) } catch { end(503) }
  })
}

export function dashboard(db) {
  const page = readFileSync(new URL('./index.html', import.meta.url))
  return createServer((req,res) => {
    if (req.headers.host !== '127.0.0.1:' + req.socket.localPort || req.method !== 'GET' ||
        !['/','/totals'].includes(req.url)) { res.writeHead(404); res.end(); return }
    res.setHeader('Cache-Control','no-store')
    res.setHeader('X-Content-Type-Options','nosniff')
    res.setHeader('Content-Security-Policy',"default-src 'none'; connect-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; frame-ancestors 'none'")
    res.setHeader('Content-Type',req.url === '/' ? 'text/html; charset=utf-8' : 'application/json')
    res.end(req.url === '/' ? page : JSON.stringify(db.report()))
  })
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.umask(0o077)
  const dir = process.env.COUNTDOWN_STORE || '.build/insights'
  mkdirSync(dir,{recursive:true})
  const data = store(join(dir,'usage.sqlite'))
  intake(data).listen(8176,'127.0.0.1')
  dashboard(data).listen(8177,'127.0.0.1',() => console.log('Local dashboard http://127.0.0.1:8177'))
}
