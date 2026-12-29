// Which files does the data refer to that do not exist? node refcheck.js <version>
const fs = require('fs'), path = require('path'), { walk } = require('./kpx.js'), v = process.argv[2];
const ex = `extracted/${v}`, files = walk(ex).map(p => path.relative(ex, p).replace(/\\/g, '/').toLowerCase());
const byBase = new Set(files.map(f => path.posix.basename(f))), byStem = new Set(files.map(f => path.posix.basename(f).replace(/\.[^.]+$/, '')));
const count = {}; files.forEach(f => { const e = path.posix.extname(f); count[e] = (count[e] || 0) + 1; }); console.log('files by type', JSON.stringify(count));
const miss = {}; const add = (kind, ref, from) => { const k = kind + ' ' + ref; (miss[k] = miss[k] || new Set()).add(from); };
// sprites packed in atlases count as existing
for (const f of files.filter(f => f.endsWith('.atlas'))) for (const m of fs.readFileSync(path.join(ex, f)).toString('latin1').matchAll(/[\x20-\x7e]{4,}/g)) { const b = path.posix.basename(m[0].replace(/\\/g, '/').toLowerCase()); byBase.add(b); byStem.add(b.replace(/\.[^.]+$/, '')); }
// model materials -> textures
let mats = 0;
for (const f of files.filter(f => f.endsWith('.xgm'))) {
  const d = fs.readFileSync(path.join(ex, f)); let o = d.readUInt32LE(4);
  while (o + 8 <= d.length) {
    const id = d.readUInt32LE(o) & 0xffff, s = d.readUInt32LE(o + 4); if (s < 8) break;
    if (id === 0x14) for (let k = 0; k < Math.min(4, d.readUInt16LE(o + 0x1c)); k++) { mats++; const t = d.toString('latin1', o + 0x1e + 64 * k, o + 0x5e + 64 * k).split('\0')[0].toLowerCase().replace(/\.\w+$/, ''); if (t && !byStem.has(t)) add('texture', t, path.posix.basename(f)); }
    if (id === 0x16) break; o += s;
  }
}
// xml attribute values that look like file names
let refs = 0; const xml = walk(`converted/${v}/xml`).filter(p => p.endsWith('.xml'));
for (const p of xml) {
  const t = fs.readFileSync(p, 'utf8').replace(/<!--[\s\S]*?-->/g, '');
  for (const m of t.matchAll(/=\s*"([^"<>|]*?\.(xgm|xga|xgt|wav|mp3|xopus|xml|atlas|fnt|stm|tga|png|pak))"/gi)) {
    refs++; const b = path.posix.basename(m[1].replace(/\\/g, '/').toLowerCase()), e = m[2].toLowerCase(), stem = b.replace(/\.[^.]+$/, '');
    if (/%|\*/.test(b)) continue;
    if (!byBase.has(b) && !(['xgt', 'tga', 'png', 'wav', 'mp3', 'xopus', 'xml'].includes(e) && byStem.has(stem))) add('xml-ref', b, path.basename(p));
  }
}
console.log(`model texture slots ${mats}, xml file references ${refs}, xml files ${xml.length}, missing ${Object.keys(miss).length}`);
for (const k of Object.keys(miss).sort()) console.log('  ', k, '<-', miss[k].size, [...miss[k]].slice(0, 3).join(', '));
