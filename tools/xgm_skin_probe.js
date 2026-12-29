// check the 1.8.7 skinned model layout (chunks 0x11 + 0x24) on every character model
const fs = require('fs'), path = require('path'), { walk } = require('./kpx.js'); let ok = 0, bad = 0; const subs = {};
for (const p of walk(process.argv[2]).filter(p => /\.xgm$/.test(p))) {
  const d = fs.readFileSync(p), u = o => d.readUInt32LE(o); let o = u(4), sk = null;
  while (o + 8 <= d.length) {
    const id = u(o) & 0xffff, s = u(o + 4);
    if (id === 0x24) sk = [o, s];
    if (id === 0x11 && s > 8) {
      const w = Array.from({ length: 15 }, (_, k) => u(o + 4 * k)), nv = (w[14 - 4] - 84) / 12, e = [];
      const [nrm, idx, sub, uv, , mat, col] = w.slice(8);
      if (uv - nrm !== nv * 12) e.push('normals'); if (col - uv !== nv * 8) e.push('uv'); if (s - col !== nv * 4) e.push('colour');
      if (!sk || (sk[1] - 12) / 40 !== nv) e.push('weights');
      const subw = d.subarray(o + sub, o + mat).toString('hex'), mats = d.subarray(o + mat, o + idx).toString('hex');
      const nt = Math.floor((nrm - idx) / 6); let mx = 0; for (let i = 0; i < nt * 3; i++) mx = Math.max(mx, d.readUInt16LE(o + idx + 2 * i)); if (mx !== nv - 1) e.push('max index ' + mx + ' nv ' + nv);
      if (sk) for (let v = 0; v < nv; v++) { let t = 0; for (let k = 0; k < 8; k++) { const f = d.readFloatLE(sk[0] + 12 + 40 * v + 4 * k); t += f; if (f > 0 && d[sk[0] + 12 + 40 * v + 32 + k] === 255) e.push('bone ff'); } if (Math.abs(t - 1) > 0.02) { e.push('weights sum ' + t); break; } }
      e.length ? (bad++, console.log('BAD', path.basename(p), e.slice(0, 4).join('; '))) : ok++;
      const k = `w3-6=${w.slice(3, 7)} w12=${w[12]}`; (subs[k] = subs[k] || []).push(path.basename(p) + ' nv' + nv + ' nt' + nt + ' sub ' + subw + ' mat ' + mats);
      sk = null;
    }
    if (id === 0x16 || s < 8) break; o += s;
  }
}
console.log('ok', ok, 'bad', bad); for (const k in subs) console.log(k, subs[k].length, '\n   ', subs[k].slice(0, 4).join('\n    '));
