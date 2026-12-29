// Outlines of the karts, built from the karts themselves: node tools/gen_outlines.js
// The original draws the outline model inside out and pushed out along its normals by 0.045 - (width + height) / 80000 (CSceneManager::Initialise, ABG_Outline: cull mode 2).
// Its outline models are coarser than the karts and stick out in front of them in places as black patches, so the shell is made from the kart's own meshes here (DERIVED).
// Reads roblox/karts/<kart>/<kart>.glb, writes roblox/karts/outlines<n>.glb (meshes <kart>__<name>) and the new middles into <kart>_model.luau. Wheels keep the original outline.
const fs = require('fs'), path = require('path'), T = 0.012 * 3, D = 'roblox/karts/', LUA = 'roblox/src/ABG/Models/';
function read(f) { const d = fs.readFileSync(f), jl = d.readUInt32LE(12), j = JSON.parse(d.toString('utf8', 20, 20 + jl)), B = 28 + jl;
  const get = (a, n) => { const A = j.accessors[a], V = j.bufferViews[A.bufferView], o = B + (V.byteOffset || 0) + (A.byteOffset || 0), ct = A.componentType, sz = { 5123: 2, 5125: 4, 5126: 4 }[ct], st = V.byteStride || sz * n, r = []; for (let i = 0; i < A.count; i++) { const v = []; for (let k = 0; k < n; k++) { const q = o + i * st + k * sz; v.push(ct === 5123 ? d.readUInt16LE(q) : ct === 5125 ? d.readUInt32LE(q) : d.readFloatLE(q)); } r.push(v); } return r; };
  const m = {}; for (const n of j.nodes) { const p = j.meshes[n.mesh].primitives[0]; m[n.name] = { P: get(p.attributes.POSITION, 3), N: get(p.attributes.NORMAL, 3), I: get(p.indices, 1).map(v => v[0]) }; } return m; }
const out = []; let karts = 0;
for (const k of fs.readdirSync(D).sort()) {
  const lf = D + k + '/' + k + '_model.luau'; if (!/^kart_/.test(k) || !fs.existsSync(lf)) continue; let lua = fs.readFileSync(LUA + k + '_model.luau', 'utf8');
  const C = {}; for (const m of lua.matchAll(/^\t\t(\w+) = \{([-\d.e]+), ([-\d.e]+), ([-\d.e]+)\},/gm)) C[m[1]] = [+m[2] * 3, +m[3] * 3, -m[4] * 3];
  const names = Object.keys(C).filter(n => /Outline$/.test(n) && !/^Wheel/.test(n)); if (!names.length) continue; karts++;
  const g = read(D + k + '/' + k + '.glb');
  for (const n of names) {
    const stem = n.replace(/Outline$/, ''), src = Object.keys(g).filter(q => new RegExp('^' + stem + '\\d+$').test(q)); if (!src.length) throw Error(k + ' ' + n + ' has no mesh');
    const at = new Map(), V = [], I = [];
    for (const s of src) { const { P, N, I: idx } = g[s], id = P.map((p, i) => { const q = p.map((x, a) => x + C[s][a]), key = q.map(x => Math.round(x * 2000)).join(); let v = at.get(key); if (v === undefined) { v = V.length; at.set(key, v); V.push({ p: q, n: [] }); } if (!V[v].n.some(o => o[0] * N[i][0] + o[1] * N[i][1] + o[2] * N[i][2] > 0.98)) V[v].n.push(N[i]); return v; });
      for (let t = 0; t < idx.length; t += 3) { const a = id[idx[t]], b = id[idx[t + 1]], c = id[idx[t + 2]]; if (a !== b && b !== c && a !== c) I.push(a, c, b); } }
    for (const v of V) { let s = [0, 1, 2].map(a => v.n.reduce((x, o) => x + o[a], 0)), l = Math.hypot(...s); if (l < 0.2) { s = v.n[0]; l = Math.hypot(...s) || 1; } s = s.map(x => x / l); const c = Math.max(Math.min(...v.n.map(o => o[0] * s[0] + o[1] * s[1] + o[2] * s[2])), 0.5); v.s = s; v.q = v.p.map((x, a) => x + s[a] * T / c); }
    const lo = [0, 1, 2].map(a => V.reduce((x, v) => Math.min(x, v.q[a]), 1e9)), hi = [0, 1, 2].map(a => V.reduce((x, v) => Math.max(x, v.q[a]), -1e9)), mid = lo.map((x, a) => (x + hi[a]) / 2);
    out.push({ name: k + '__' + n, V, I, mid, h: hi.map((x, a) => x - mid[a]) });
    const f = x => String(+x.toFixed(7)); const re = new RegExp('^\\t\\t' + n + ' = \\{.*\\},', 'm'); lua = lua.replace(re, `\t\t${n} = {${f(mid[0] / 3)}, ${f(mid[1] / 3)}, ${f(-mid[2] / 3)}},`);
  }
  fs.writeFileSync(LUA + k + '_model.luau', lua);
}
const PER = 110; for (let f = 0; f * PER < out.length; f++) {
  const views = [], acc = [], bufs = [], nodes = [], meshes = []; let off = 0; const put = (b, t) => { while (b.length % 4) b = Buffer.concat([b, Buffer.alloc(1)]); views.push({ buffer: 0, byteOffset: off, byteLength: b.length, target: t }); bufs.push(b); off += b.length; return views.length - 1; };
  const fl = a => { const b = Buffer.alloc(a.length * 4); a.forEach((v, i) => b.writeFloatLE(v, 4 * i)); return b; };
  out.slice(f * PER, (f + 1) * PER).forEach((o, i) => { const n = o.V.length, A = acc.length; const ib = Buffer.alloc(o.I.length * 4); o.I.forEach((v, q) => ib.writeUInt32LE(v, 4 * q));
    acc.push({ bufferView: put(fl(o.V.flatMap(v => v.q.map((x, a) => x - o.mid[a]))), 34962), componentType: 5126, count: n, type: 'VEC3', min: o.h.map(x => -x), max: o.h }, { bufferView: put(fl(o.V.flatMap(v => v.s.map(x => -x))), 34962), componentType: 5126, count: n, type: 'VEC3' }, { bufferView: put(ib, 34963), componentType: 5125, count: o.I.length, type: 'SCALAR' });
    meshes.push({ name: o.name, primitives: [{ attributes: { POSITION: A, NORMAL: A + 1 }, indices: A + 2, material: 0 }] }); nodes.push({ name: o.name, mesh: i, translation: [i * 20, 0, 0] }); });
  let jb = Buffer.from(JSON.stringify({ asset: { version: '2.0' }, scene: 0, scenes: [{ nodes: nodes.map((_, i) => i) }], nodes, meshes, materials: [{ name: 'outline', pbrMetallicRoughness: { baseColorFactor: [0, 0, 0, 1], metallicFactor: 0, roughnessFactor: 1 } }], accessors: acc, bufferViews: views, buffers: [{ byteLength: off }] })); while (jb.length % 4) jb = Buffer.concat([jb, Buffer.from(' ')]);
  const h = Buffer.alloc(12); h.write('glTF'); h.writeUInt32LE(2, 4); h.writeUInt32LE(28 + jb.length + off, 8); const c1 = Buffer.alloc(8); c1.writeUInt32LE(jb.length, 0); c1.write('JSON', 4); const c2 = Buffer.alloc(8); c2.writeUInt32LE(off, 0); c2.write('BIN\0', 4, 'latin1');
  fs.writeFileSync(D + 'outlines' + (f + 1) + '.glb', Buffer.concat([h, c1, jb, c2, ...bufs])); console.log('outlines' + (f + 1), nodes.length, 'meshes', (28 + jb.length + off) >> 10, 'KB');
}
console.log(karts, 'karts', out.length, 'outlines, most triangles', Math.max(...out.map(o => o.I.length / 3)), 'all', out.reduce((s, o) => s + o.I.length / 3, 0));
