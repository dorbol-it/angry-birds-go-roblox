// Take single meshes, with their pictures, out of an exported GLB: node tools/pick_glb.js <file.glb> <out.glb> <mesh name> ...
const fs = require('fs'), f = process.argv[2], n = 1, OUT = process.argv[3], NAMES = process.argv.slice(4), d = fs.readFileSync(f), jl = d.readUInt32LE(12), g = JSON.parse(d.toString('utf8', 20, 20 + jl)), bin = d.subarray(28 + jl);
const size = nd => { let s = 0; for (const p of g.meshes[nd.mesh].primitives) for (const a of [...Object.values(p.attributes), p.indices]) s += g.bufferViews[g.accessors[a].bufferView].byteLength; return s; };
g.nodes = g.nodes.filter(x => NAMES.includes(g.meshes[x.mesh].name));
const total = g.nodes.reduce((s, x) => s + size(x), 0), groups = Array.from({ length: n }, () => []); let sum = 0;
for (const nd of [...g.nodes].sort((a, b) => (g.meshes[a.mesh].primitives[0].material - g.meshes[b.mesh].primitives[0].material))) { groups[Math.min(n - 1, Math.floor(sum / total * n))].push(nd); sum += size(nd); }
groups.forEach((nodes, k) => {
  const o = { asset: g.asset, scene: 0, scenes: [{ nodes: nodes.map((_, i) => i) }], nodes: [], meshes: [], materials: [], textures: [], images: [], accessors: [], bufferViews: [], buffers: [] }; if (g.samplers) o.samplers = g.samplers;
  const maps = {}, buf = []; let len = 0;
  const once = (kind, i, make) => { const m = maps[kind] ||= new Map(); if (!m.has(i)) { const v = make(); m.set(i, o[kind].length); o[kind].push(v); } return m.get(i); };
  const view = i => once('bufferViews', i, () => { const v = g.bufferViews[i], b = bin.subarray(v.byteOffset || 0, (v.byteOffset || 0) + v.byteLength), r = { ...v, byteOffset: len }; const pad = (4 - b.length % 4) % 4; buf.push(b, Buffer.alloc(pad)); len += b.length + pad; return r; });
  const acc = i => once('accessors', i, () => ({ ...g.accessors[i], bufferView: view(g.accessors[i].bufferView) }));
  const img = i => once('images', i, () => ({ ...g.images[i], bufferView: view(g.images[i].bufferView) })), tex = i => once('textures', i, () => ({ ...g.textures[i], source: img(g.textures[i].source) }));
  const mat = i => once('materials', i, () => { const m = structuredClone(g.materials[i]), t = m.pbrMetallicRoughness?.baseColorTexture; if (t) t.index = tex(t.index); return m; });
  for (const nd of nodes) o.nodes.push({ ...nd, mesh: once('meshes', nd.mesh, () => ({ ...g.meshes[nd.mesh], primitives: g.meshes[nd.mesh].primitives.map(p => ({ ...p, attributes: Object.fromEntries(Object.entries(p.attributes).map(([a, b]) => [a, acc(b)])), indices: acc(p.indices), material: mat(p.material) })) })) });
  o.buffers = [{ byteLength: len }]; for (const q of ['textures', 'images']) if (!o[q].length) delete o[q];
  let js = Buffer.from(JSON.stringify(o)); js = Buffer.concat([js, Buffer.alloc((4 - js.length % 4) % 4, 32)]); const h = Buffer.alloc(20), b = Buffer.alloc(8); h.write('glTF'); h.writeUInt32LE(2, 4); h.writeUInt32LE(28 + js.length + len, 8); h.writeUInt32LE(js.length, 12); h.write('JSON', 16); b.writeUInt32LE(len); b.write('BIN\0', 4);
  const out = OUT; fs.writeFileSync(out, Buffer.concat([h, js, b, ...buf])); console.log(out, (fs.statSync(out).size / 1e6).toFixed(1) + ' MB', nodes.length, 'meshes', o.materials.length, 'materials');
});
