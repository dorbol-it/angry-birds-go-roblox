// Compact listing of 1.8.7 functions with tuning names filled in: node lst.js <regex> [max functions]; node lst.js --debug lists the tuning values
const m = require('./armdis.js'), rd = a => { const o = m.off(a); return o < 0 ? null : m.u(o); };
const str = a => { const o = m.off(a); if (o < 0) return null; const e = m.d.indexOf(0, o); const s = m.d.toString('latin1', o, e); return s.length > 1 && s.length < 60 && /^[\x20-\x7e]+$/.test(s) ? s : null; };
const by = n => m.F.find(f => f.name.includes(n));
function base(n) { const f = by(n), lit = parseInt(m.one(rd(f.a), f.a).match(/0x([0-9a-f]+)/)[1], 16); return (f.a + 12 + lit) >>> 0; } // ldr r3,=x ; add r3,pc,r3
const FB = base('13GetDebugFloatE'), BB = base('12GetDebugBoolE');
const names = { f: {}, b: {} }, values = {};
{ // walk the XML reader: remember the last string and every store into the two tables
  const f = by('SetDebugTweakablesFromXML'), R = {}; let last = null, prev = null; const put = t => { if (t && t !== last) { prev = last; last = t; } }; // a value is stored after the next name was already loaded
  for (let a = f.a; a < f.a + f.size; a += 4) {
    const w = rd(a), s = m.one(w, a); let g;
    if ((g = s.match(/^ldr\w* (\w+), =0x([0-9a-f]+)/))) R[g[1]] = parseInt(g[2], 16);
    else if ((g = s.match(/^add\w* (\w+), pc, (\w+)$/)) && R[g[2]] !== undefined) { R[g[1]] = (a + 8 + R[g[2]]) >>> 0; put(str(R[g[1]])); }
    else if ((g = s.match(/^add\w* (\w+), (\w+), #(\d+)$/)) && R[g[2]] !== undefined) { R[g[1]] = R[g[2]] + +g[3]; put(str(R[g[1]])); }
    else if ((g = s.match(/^v?str(b?)\w* \w+, \[(\w+)(?:, #(?:0x)?([0-9a-f]+))?\]/)) && R[g[2]] !== undefined) {
      const t = R[g[2]] + (g[3] ? parseInt(g[3], 16) : 0);
      if (t >= FB && t < FB + 1024 && !g[1]) names.f[(t - FB) / 4] = prev; if (t >= BB && t < BB + 256 && g[1]) names.b[t - BB] = prev;
    }
  }
}
const xml = require('fs').readFileSync(__dirname + '/../roblox/src/ABG/Data/Tweakables.luau', 'utf8');
for (const g of xml.matchAll(/(\w+) = ([-\d.]+|true|false),/g)) values[g[1].toLowerCase()] = g[2];
const show = n => n ? n + '=' + (values[n.toLowerCase()] ?? '?') : '?';
if (process.argv[2] === '--debug') { for (const k of Object.keys(names.f)) console.log('float', k, show(names.f[k])); for (const k of Object.keys(names.b)) console.log('bool', k, show(names.b[k])); process.exit(); }
const re = new RegExp(process.argv[2]), seen = new Set(); let k = 0;
for (const f of m.F) {
  if (!re.test(f.name) || seen.has(f.a) || k++ >= +(process.argv[3] || 1)) continue; seen.add(f.a);
  const T = new Set(), L = []; let r0 = null;
  for (let a = f.a; a < f.a + f.size; a += 4) {
    let s = m.one(rd(a), a), g;
    if ((g = s.match(/^mov r0, #(\d+)$/))) r0 = +g[1];
    if ((g = s.match(/^b\w* ([0-9a-f]+)$/)) && !/^bl/.test(s) || (g = s.match(/^b\w* ([0-9a-f]+)$/))) { const t = parseInt(g[1], 16); if (t >= f.a && t < f.a + f.size) T.add(t); }
    if (/13GetDebugFloat/.test(s)) s = `F${r0} ${show(names.f[r0])}`; else if (/12GetDebugBool/.test(s)) s = `B${r0} ${show(names.b[r0])}`;
    if (/^bl/.test(s)) s = s.replace(/ [0-9a-f]+ </, ' <').replace(/<_ZNK?(\w+)>/, (_, x) => '<' + x + '>');
    L.push([a, s]);
  }
  console.log(`\n### ${f.name} ${f.a.toString(16)}`); let line = '';
  const flush = () => { if (line) console.log(line); line = ''; };
  for (const [a, s] of L) {
    if (T.has(a)) { flush(); line = a.toString(16) + ':'; }
    if (/SetSleep|^(stm|vstm|ldm|vldm).*sp!/.test(s)) continue;
    line += (line ? ' ; ' : '') + s.replace(/, #0x0\]/, ']'); if (line.length > 150 || /^b(?!l)/.test(s)) flush();
  }
  flush();
}
