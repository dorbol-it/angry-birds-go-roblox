// Several models in one GLB, to upload them together: node tools/merge_glb.js <out prefix> <max MB> <file.glb> ...
// Node names become <file>__<node>; the same picture is stored once. Studio takes them apart again by that name.
const fs = require('fs'), path = require('path'), crypto = require('crypto'), [, , out, max, ...files] = process.argv;
const read = f => { const d = fs.readFileSync(f), l = d.readUInt32LE(12); return { g: JSON.parse(d.toString('utf8', 20, 20 + l)), bin: d.subarray(28 + l), name: path.basename(f, '.glb'), size: d.length }; };
const packs = []; for (const f of files) { const m = read(f); let p = packs.find(p => p.size + m.size < max * 1048576); if (!p) packs.push(p = { size: 0, list: [] }); p.size += m.size; p.list.push(m); }
packs.forEach((p, n) => {
  const G = { asset: { version: '2.0' }, scene: 0, scenes: [{ nodes: [] }], nodes: [], meshes: [], materials: [], textures: [], images: [], samplers: [{}], accessors: [], bufferViews: [], buffers: [{}] }, bins = []; let at = 0; const seen = {};
  const put = (b, v) => { const pad = (4 - at % 4) % 4; if (pad) { bins.push(Buffer.alloc(pad)); at += pad; } const o = { ...v, buffer: 0, byteOffset: at, byteLength: b.length }; bins.push(b); at += b.length; G.bufferViews.push(o); return G.bufferViews.length - 1; };
  for (const { g, bin, name } of p.list) {
    const slice = i => { const v = g.bufferViews[i]; return bin.subarray(v.byteOffset || 0, (v.byteOffset || 0) + v.byteLength); }, views = {}, view = i => { if (views[i] === undefined) { const { byteOffset, byteLength, buffer, ...r } = g.bufferViews[i]; views[i] = put(slice(i), r); } return views[i]; };
    const img = (g.images || []).map(m => { const b = slice(m.bufferView), h = crypto.createHash('md5').update(b).digest('hex'); if (seen[h] === undefined) { G.images.push({ ...m, bufferView: put(b, {}) }); seen[h] = G.images.length - 1; } return seen[h]; });
    const t0 = G.textures.length, m0 = G.materials.length, a0 = G.accessors.length, e0 = G.meshes.length;
    for (const t of g.textures || []) G.textures.push({ source: img[t.source], sampler: 0 });
    for (const m of g.materials || []) { const c = JSON.parse(JSON.stringify(m)), t = c.pbrMetallicRoughness && c.pbrMetallicRoughness.baseColorTexture; if (t) t.index += t0; c.name = name + '_' + c.name; G.materials.push(c); }
    for (const a of g.accessors) G.accessors.push({ ...a, bufferView: view(a.bufferView) });
    for (const m of g.meshes) G.meshes.push({ ...m, name: `${name}__${m.name || ''}`, primitives: m.primitives.map(q => ({ ...q, attributes: Object.fromEntries(Object.entries(q.attributes).map(([k, v]) => [k, v + a0])), indices: q.indices + a0, material: q.material === undefined ? undefined : q.material + m0 })) });
    for (const x of g.nodes) { G.scenes[0].nodes.push(G.nodes.length); G.nodes.push({ ...x, name: `${name}__${x.name}`, mesh: x.mesh + e0 }); }
  }
  if (g0(p.list[0].g)) G.samplers = p.list[0].g.samplers;
  G.buffers[0].byteLength = at; let j = Buffer.from(JSON.stringify(G)); j = Buffer.concat([j, Buffer.alloc((4 - j.length % 4) % 4, 32)]); let b = Buffer.concat(bins); b = Buffer.concat([b, Buffer.alloc((4 - b.length % 4) % 4)]);
  const h = Buffer.alloc(20), c = Buffer.alloc(8); h.write('glTF', 0); h.writeUInt32LE(2, 4); h.writeUInt32LE(28 + j.length + b.length, 8); h.writeUInt32LE(j.length, 12); h.write('JSON', 16); c.writeUInt32LE(b.length, 0); c.write('BIN\0', 4);
  const f = `${out}${n + 1}.glb`; fs.writeFileSync(f, Buffer.concat([h, j, c, b])); console.log(f, ((28 + j.length + b.length) / 1048576).toFixed(1) + ' MB', G.nodes.length + ' meshes', G.images.length + ' pictures', p.list.map(x => x.name).join(' '));
});
function g0(g) { return g.samplers && g.samplers.length === 1; }
