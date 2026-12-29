// Text constants used by 1.8.7 functions, in order: node tools/strs.js <regex> [max]
const m = require('./armdis.js'), rd = a => { const o = m.off(a); return o < 0 ? 0 : m.u(o); };
const str = a => { const o = m.off(a); if (o < 0) return null; const s = m.d.toString('latin1', o, m.d.indexOf(0, o)); return s.length > 1 && s.length < 120 && /^[\x20-\x7e]+$/.test(s) ? s : null; };
const re = new RegExp(process.argv[2]), seen = new Set(); let k = 0;
for (const f of m.F) { if (!re.test(f.name) || seen.has(f.a) || k++ >= +(process.argv[3] || 5)) continue; seen.add(f.a); const R = {}, out = [];
  for (let a = f.a; a < f.a + f.size; a += 4) { const s = m.one(rd(a), a); let g; if ((g = s.match(/^ldr\w* (\w+), =0x([0-9a-f]+)/))) R[g[1]] = parseInt(g[2], 16); else if ((g = s.match(/^add\w* (\w+), pc, (\w+)$/)) && R[g[2]] !== undefined) { const t = str((a + 8 + R[g[2]]) >>> 0); if (t) out.push(t); } else if ((g = s.match(/^bl\w* [0-9a-f]+ <_ZNK?(\w+)/)) && process.argv[4]) out.push('<' + g[1].slice(0, 60) + '>'); }
  console.log('### ' + f.name + '\n  ' + out.join(' | ')); }
