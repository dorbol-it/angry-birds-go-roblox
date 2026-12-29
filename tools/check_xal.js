// Checks files against the game's own asset list (assets.xal: name, size, MD5).
// usage: node check_xal.js <assets.xal> <root> [<root2> ...]   (each root is the folder that contains "data")
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const [, , xal, ...roots] = process.argv; const d = fs.readFileSync(xal), n = d.readUInt32LE(8), list = []; let o = 15;
for (let i = 0; i < n; i++) { const l = d.readUInt16LE(o); list.push({ md5: d.toString('hex', o + 6, o + 22), md5b: d.toString('hex', o + 22, o + 38), size: Number(d.readBigUInt64LE(o + 38)), rest: d.toString('hex', o + 46, o + 64), name: d.toString('latin1', o + 64, o + 64 + l).replace(/\\/g, '/') }); o += 64 + l; }
console.log('entries', n, 'list ends at', o, 'of', d.length);
const idx = roots.map(r => { const m = new Map(), w = p => { for (const e of fs.readdirSync(p, { withFileTypes: true })) { const q = path.join(p, e.name); e.isDirectory() ? w(q) : m.set(path.relative(r, q).replace(/\\/g, '/').toLowerCase(), q); } }; w(r); return m; });
const res = { ok: [], differs: [], missing: [] }, from = roots.map(() => 0), used = new Set();
for (const e of list) {
  let st = 'missing';
  for (let i = 0; i < idx.length; i++) { const p = idx[i].get(e.name.toLowerCase()); if (!p) continue; used.add(p); const h = crypto.createHash('md5').update(fs.readFileSync(p)).digest('hex'); if (h === e.md5 || h === e.md5b) { st = 'ok'; from[i]++; break; } st = 'differs'; e.at = p; e.have = fs.statSync(p).size; }
  res[st].push(e);
}
console.log('ok', res.ok.length, '(by root:', from.join(', ') + ')', 'differs', res.differs.length, 'missing', res.missing.length);
for (const k of ['differs', 'missing']) for (const e of res[k]) console.log(' ', k, e.size, e.name, e.have !== undefined ? 'have ' + e.have : '');
const extra = idx.flatMap(m => [...m.values()]).filter(p => !used.has(p)); console.log('files not in the list', extra.length); extra.slice(0, 40).forEach(p => console.log('   ', p));
