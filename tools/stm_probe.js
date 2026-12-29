// side-by-side look at the pieces of an STM file: node stm_probe.js <track.stm>
const fs = require('fs'), d = fs.readFileSync(process.argv[2]), u = o => d.readUInt32LE(o);
const T = []; for (let i = 0; i < u(12); i++) { const o = 16 + 64 * i, n = d.toString('latin1', o + 4, o + 40); T.push({ kind: u(o), name: n.slice(0, n.indexOf('\0')), off: u(o + 40), disk: u(o + 44), size: u(o + 56), fix: u(o + 60) }); }
const words = (o, n, w = 8) => { for (let i = 0; i < n; i += w * 4) { const a = []; for (let k = 0; k < w; k++) { const v = u(o + i + 4 * k), f = d.readFloatLE(o + i + 4 * k); a.push((v < 100000 ? String(v) : Math.abs(f) > 1e-3 && Math.abs(f) < 1e5 ? f.toFixed(3) : v.toString(16)).padStart(9)); } console.log((i).toString(16).padStart(5), a.join(' ')); } };
const P = T.find(e => e.kind === 1); console.log('PVS', P); words(P.off, 96);
// printable runs inside the pvs, first occurrence of each family
let last = ''; for (let o = P.off; o < P.off + P.size;) { let e = o; while (e < P.off + P.size && d[e] > 31 && d[e] < 127) e++; if (e - o >= 7) { const s = d.toString('latin1', o, e), f = s.replace(/[\d_]+/g, '').slice(0, 6); if (f !== last) console.log('  str +0x' + (o - P.off).toString(16), s); last = f; } o = e + 1; }
for (const e of T.filter(e => e.kind === 6).slice(0, 3)) { console.log('SECTION', e); words(e.off, e.size); console.log(' stream'); words(e.off + e.disk, 64); }
const K = T.find(e => e.kind === 3); console.log('KD', K); words(K.off, 96); for (const p of [0, 4, 8, 12]) { console.log(' at ptr word', p, u(K.off + p)); if (u(K.off + p) < K.size - 200) words(K.off + u(K.off + p), 192); }
const M = T.find(e => e.kind === 2); console.log('META'); words(M.off, 32);
