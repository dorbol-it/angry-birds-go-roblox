// The original effects (xml/effects/**) as values for Roblox's ParticleEmitter.
// Writes roblox/src/ABG/Data/Fx1..n.luau (effects), Data/TrackFx.luau (what stands where on every track) and roblox/fx/fxtex.glb
// (one small quad per picture, so that all pictures can be uploaded at once; the quads carry the picture ids after the import).
// Meanings read from 1.8.7: CXGSParticle::InternalSpawnParticle_Common, ProcessParticles, QueueRender (a sprite is Size * 0.5 wide),
// Blending from the material records of shaders.xmat: BaseParticle = colour x alpha over the picture; BaseParticleAdditive = colour added, alpha ignored; BP_preMultiAlpha = colour
// added, alpha only darkens what is behind (alpha 0 = pure light). A Roblox particle of Size 1 is 2 studs wide (measured).
// speed is lost by (1 - Dampening) per second, LifeDelta changes how fast a particle ages, Scale is growth per second.
const fs = require('fs'), path = require('path'), { readPng, writePng } = require('./png.js');
const ROOT = path.join(__dirname, '..'), IN = path.join(ROOT, 'converted/187'), S = 3;
const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);
const round = (x, n = 3) => { const v = Math.round(x * 10 ** n) / 10 ** n; return Object.is(v, -0) ? 0 : v; };
const texFile = {};
for (const f of walk(path.join(IN, 'tex'))) { const k = path.basename(f, '.png').toLowerCase(); if (!texFile[k] || /[\\/]effects[\\/]/.test(f)) texFile[k] = f; }

const used = new Map(); // key -> {name, turned, straight, cols, rows}
const models = {};
const lostLight = {}; // an additive picture shows its colours even where its alpha is low: such pictures get a copy whose alpha is the brightness
function dim(name) { if (lostLight[name] === undefined) { const { p } = readPng(texFile[name]); let a = 0, b = 0; for (let i = 0; i < p.length; i += 4) { const m = Math.max(p[i], p[i + 1], p[i + 2]); a += m; b += m * (1 - p[i + 3] / 255); } lostLight[name] = b / Math.max(a, 1) > 0.1; } return lostLight[name]; }
function picture(name, turned, pre, cols, rows, add) {
  const glow = add && dim(name), k = name + (turned ? '_t' + cols + 'x' + rows : '') + (glow ? '_g' : '');
  const u = used.get(k) || { name, turned, pre: 0, cols, rows, glow }; if (pre) u.pre++; used.set(k, u); return k;
}
function emitter(xml) {
  const text = k => (xml.match(new RegExp('<' + k + '>([^<]*)<')) || [])[1];
  const num = (k, d) => { const t = text(k); if (t === undefined || t === '') return d; const v = parseFloat(t); return isNaN(v) ? d : v; };
  const vec = (k, ks = ['x', 'y', 'z'], d = 0) => { const m = xml.match(new RegExp('<' + k + '>([\\s\\S]*?)</' + k + '>')); return m ? ks.map(a => { const q = m[1].match(new RegExp('<' + a + '>([^<]*)<')); return q ? parseFloat(q[1]) || 0 : d; }) : null; };
  const life = num('Life', 5), part = k => { const t = text(k); if (!t) return undefined; return /%/.test(t) ? life * parseFloat(t) * 0.01 : parseFloat(t); };
  const E = {};
  const rate = num('SpawnRate', 0);
  if (rate < 0) E.n = -rate; else E.r = rate;
  if (num('InitialDelay', 0) > 0) E.d = num('InitialDelay', 0);
  if (num('BurstMaxRespawnDelay', 0) > 0) E.every = [num('BurstMinRespawnDelay', 0), num('BurstMaxRespawnDelay', 0)];
  const ld = Math.abs(num('LifeDelta', 0));
  E.life = [round(Math.min(life / (1 + ld), 20)), round(Math.min(ld < 0.95 ? life / (1 - ld) : life * 3, 20))];
  // growth
  const s0 = [num('SizeX', 0.4), num('SizeY', 0.4)], g1 = [num('ScaleX', 0), num('ScaleY', 0)], g2 = [num('ScaleXEnd', 0), num('ScaleYEnd', 0)], mt = part('ScaleMidTime') || 0;
  const at = (q, t) => mt <= 0 || t <= mt ? s0[q] + g1[q] * t : s0[q] + g1[q] * mt + g2[q] * (t - mt);
  const times = new Set([0, life]); if (mt > 0 && mt < life) times.add(mt);
  for (const q of [0, 1]) { // where a size goes through zero it turns over: keep that corner
    const ks = [...times].sort((a, b) => a - b); for (let i = 0; i + 1 < ks.length; i++) { const a = at(q, ks[i]), b = at(q, ks[i + 1]); if (a * b < 0) times.add(ks[i] + (ks[i + 1] - ks[i]) * a / (a - b)); }
  }
  const ts = [...times].sort((a, b) => a - b);
  const model = text('ModelName');
  const xyz = v => v.map((x, i) => round(i === 2 ? -x * S : x * S));
  E.p = xyz(vec('PositionXYZ') || [0, 0, 0]);
  const box = vec('PositionDelta'); if (box && box.some(x => Math.abs(x) > 0.01)) E.box = box.map(x => round(Math.abs(x) * 2 * S));
  const V = vec('Velocity') || vec('VelocityXYZ') || [0, 0, 0], D = vec('VelocityDelta') || [0, 0, 0], A = vec('Acceleration');
  if (A && A.some(x => x)) E.a = xyz(A);
  const k = Math.max(0, 1 - num('Dampening', 0)); if (k > 0) E.k = round(k);
  if (text('LocalPosition') === 'true') E.lock = true;
  // colours: start, middle held from MidColourTime to MidColourTimeEnd, end
  const C = ['alpha', 'red', 'green', 'blue'], c0 = vec('StartColour', C, 255) || [255, 255, 255, 255], c2 = vec('EndColour', C, 255) || c0, c1 = vec('MidColour', C, 255);
  let m1 = part('MidColourTime') || 0, m2 = part('MidColourTimeEnd'); if (m2 === undefined) m2 = m1; m1 = Math.min(m1, life); m2 = Math.min(Math.max(m2, m1), life);
  const cs = m1 > 0 && c1 ? [[0, c0], [m1, c1], ...(m2 > m1 + 1e-4 ? [[m2, c1]] : []), [life, c2]] : [[0, c0], [life, c2]];
  if (cs.length > 2 && cs[cs.length - 1][0] - cs[cs.length - 2][0] < 1e-4) cs.splice(cs.length - 1, 1);
  E.c = cs.map(([t, c]) => [round(t / life), round(1 - Math.min(c[0], 255) / 255), c[1], c[2], c[3]]);
  E.c[E.c.length - 1][0] = 1;
  const mat = text('MaterialName') || '';
  // light: how much of it is added (1) instead of covering (0)
  const relight = () => {
    if (/Additive/.test(mat)) { E.add = 1; for (const q of E.c) q[1] = 0; }
    else if (/preMultiAlpha/.test(mat)) {
      let cover = 0, shown = 0; const raw = E.c.map(q => ({ t: q[0], a: 1 - q[1], m: Math.max(q[2], q[3], q[4]) / 255 }));
      raw.forEach((q, i) => { const w = ((raw[i + 1] || q).t - (raw[i - 1] || q).t) / 2; cover += q.a * w; shown += Math.max(q.a, q.m) * w; });
      E.c.forEach((q, i) => { const v = Math.max(raw[i].a, raw[i].m); q[1] = round(1 - v); if (v > 0) for (let c = 2; c < 5; c++) q[c] = Math.round(Math.min(q[c] / v, 255)); });
      // a colour of nothing at one end would tint the way there: it takes its neighbour's
      E.c.forEach((q, i) => { if (q[1] === 1) { const o = E.c[i + 1] || E.c[i - 1]; if (o) for (let c = 2; c < 5; c++) q[c] = o[c]; } });
      const l = round(1 - cover / Math.max(shown, 1e-6), 2); if (l > 0.02) E.add = l;
    }
  };
  if (/NoZ/.test(mat)) E.top = true;
  const solid = model && /kingpig(balloon|fan)/i.test(model); // their own materials (BP_IBL, MP_DiffIBL) take no notice of the alpha
  if (solid) { E.solid = true; for (const q of E.c) q[1] = 0; }
  else if (model && E.c.every(q => q[1] === 1) && E.c.some(q => q[2] + q[3] + q[4] > 0)) { E.add = 1; E.c = E.c.map(q => [q[0], round(1 - Math.max(q[2], q[3], q[4]) / 255), q[2], q[3], q[4]]); } // pure light
  if (!model) relight();
  if (text('RemoveWhenEmitterRemoved') === 'true') E.rm = true; // vanishes when the effect is taken away
  if (model && /kingpigfan\.xgm/i.test(model) && E.r === 2) { // ours: one fan for as long as the ring (two would grow and vanish through each other), and a speed that does not flicker at 60 pictures a second
    delete E.r; E.n = 1; E.long = 4; }
  if (model) { // a flying model: moved by ABG/Effects itself, so its values stay as they are
    const name = path.basename(model.replace(/\\/g, '/')).replace(/\.xgm$/i, '').toLowerCase(); models[name] = (models[name] || 0) + 1;
    E.m = name; delete E.box; if (box && box.some(x => x)) E.pd = box.map(x => round(Math.abs(x) * S));
    E.v = xyz(V); if (D.some(x => x)) E.vd = D.map(x => round(Math.abs(x) * S));
    E.life = [life, ld];
    E.z = ts.map(t => [round(t / life), round(Math.abs(at(0, t)))]);
    const sd = Math.abs(num('SizeXDelta', 0)); if (sd > 0) E.zd = round(sd);
    const r = (k2) => { const q = vec(k2); return q && q.some(x => x) ? [round(-q[0], 1), round(-q[1], 1), round(q[2], 1)] : undefined; };
    E.mr = r('ModelRotation'); E.mrd = r('ModelRotationDelta'); E.ms = r('ModelRotationVelocity'); E.msd = r('ModelRotationVelocityDelta');
    if (E.long) { E.life = [E.long, 0]; E.z = [[0, 0.5], [0.0625, 1.75], [1, 1.75]]; E.ms = [0, -1500, 0]; delete E.long; }
    for (const q in E) if (E[q] === undefined) delete E[q];
    return E;
  }
  const w = ts.map(t => [Math.max(Math.abs(at(0, t)) * 0.25 * S, 0.002), Math.max(Math.abs(at(1, t)) * 0.25 * S, 0.002)]);
  E.z = ts.map((t, i) => [round(t / life), round(Math.sqrt(w[i][0] * w[i][1]))]); E.z[E.z.length - 1][0] = 1;
  const sd = Math.max(Math.abs(num('SizeXDelta', 0)), Math.abs(num('SizeYDelta', 0))) * 0.25 * S; if (sd > 0.01) E.zd = round(sd);
  // speed: a direction, a range and an angle in place of a box of speeds
  const v = [V[0], V[1], -V[2]], d = D.map(Math.abs), len = Math.hypot(...v), dl = Math.hypot(...d);
  const vo = text('VelocityOrient') === 'true', fixed = text('FixedAxis');
  if (len > 0.05 && len > dl * 0.25) {
    const u = v.map(x => x / len), along = Math.abs(u[0]) * d[0] + Math.abs(u[1]) * d[1] + Math.abs(u[2]) * d[2];
    E.dir = u.map(x => round(x)); E.s = [round(Math.max(len - along, 0) * S), round((len + along) * S)];
    const across = q => { const c = u[(q + 1) % 3] ** 2 + u[(q + 2) % 3] ** 2; return d[q] * Math.sqrt(c); };
    const wide = Math.max(across(0), across(1), across(2)); if (wide > 0.01) E.sp = round(Math.min(2 * Math.atan2(wide, len) * 180 / Math.PI, 360), 1);
  } else if (dl > 0.05 || len > 0.05) { E.s = [0, round((dl * 0.8 + len) * S)]; E.sp = 360; if (d[1] < dl * 0.05) E.flat = true; } // in all directions; flat: only sideways
  const cols = Math.max(num('AnimCols', 1), 1), rows = Math.max(num('AnimRows', 1), 1), sq = w.map(([x, y]) => Math.log2(y / x) / 2);
  if (vo) E.o = 1; else if (fixed === '-y' || fixed === 'y') E.o = 2;
  if (sq.some(x => Math.abs(x) > 0.02)) E.q = ts.map((t, i) => [round(t / life), round(Math.max(-3, Math.min(3, vo ? -sq[i] : sq[i])))]), E.q[E.q.length - 1][0] = 1;
  if (E.q && E.q.every(x => x[1] === E.q[0][1])) E.q = E.q[0][1];
  const R = num('Rotation', 0), Rd = Math.abs(num('RotationDelta', 0)), Rv = -num('RotationVelocity', 0), Rvd = Math.abs(num('RotationVelocityDelta', 0));
  if (!vo && (R || Rd)) E.ro = [round(R - Math.min(Rd, 180), 1), round(R + Math.min(Rd, 180), 1)];
  if (Rv || Rvd) E.rv = [round(Rv - Rvd, 1), round(Rv + Rvd, 1)];
  if (cols * rows > 1) { const sp = num('AnimSpeed', 1), once = sp * life; E.f = [cols, rows, once > 0.7 && once < 1.35 ? 0 : round(Math.min(sp * cols * rows, 30), 1)]; }
  const tn = path.basename((text('TextureName') || '').replace(/\\/g, '/')).replace(/\.(tga|bmp|png)$/i, '').toLowerCase();
  if (!texFile[tn]) { console.log('no picture', tn); return null; }
  E.t = picture(tn, vo, /preMultiAlpha/.test(mat), cols, rows, /Additive/.test(mat));
  return E;
}
const FX = path.join(IN, 'xml/effects'), out = {};
for (const f of walk(FX)) {
  const t = fs.readFileSync(f, 'utf8'); if (/<MasterEffects>/.test(t)) continue;
  const id = path.relative(FX, f).replace(/\\/g, '/').replace(/\.xml$/i, '').toLowerCase().replace(/^xml\//, '');
  const list = [...t.matchAll(/<Particle>([\s\S]*?)<\/Particle>/g)].map(m => emitter(m[1])).filter(Boolean);
  const head = t.replace(/<Particle>[\s\S]*?<\/Particle>/g, ''), life = parseFloat((head.match(/<EffectLife>([^<]*)</) || [])[1]) || 0;
  out[id] = { life, list };
}
// ---- Luau
const lua = v => typeof v === 'number' ? String(v) : typeof v === 'boolean' ? String(v) : typeof v === 'string' ? JSON.stringify(v) : Array.isArray(v) ? '{' + v.map(lua).join(', ') + '}' : '{' + Object.entries(v).map(([k, x]) => k + ' = ' + lua(x)).join(', ') + '}';
const DATA = path.join(ROOT, 'roblox/src/ABG/Data'); for (const f of fs.readdirSync(DATA)) if (/^Fx\d+\.luau$/.test(f)) fs.unlinkSync(path.join(DATA, f));
let file = 0, buf = ''; const flush = () => { if (buf) fs.writeFileSync(path.join(DATA, `Fx${++file}.luau`), `-- Generated by tools/gen_fx.js from the original 1.8.7 xml/effects. Do not edit. What the letters mean: ABG/Effects\nreturn {\n${buf}}\n`); buf = ''; };
for (const id in out) { const l = `\t[${JSON.stringify(id)}] = {${out[id].life ? 'Life = ' + round(out[id].life) + ', ' : ''}List = {\n${out[id].list.map(e => '\t\t' + lua(e) + ',\n').join('')}\t}},\n`; if (buf.length + l.length > 180000) flush(); buf += l; }
flush();
// ---- the tracks
const H = JSON.parse(fs.readFileSync(path.join(ROOT, 'converted/helpers187.json'), 'utf8')); let tl = '', lost = [];
const ENV = path.join(IN, 'xml/environments');
for (const f of walk(ENV).filter(f => /vfxlist\.xml$/i.test(f))) {
  const [, th, run] = f.replace(/\\/g, '/').match(/(theme\d+)\/tracks\/(run\d+)/), key = th + '_' + run, help = Object.fromEntries((H[key] || []).map(([n, m]) => [n.toLowerCase(), m])); let l = '';
  for (const m of fs.readFileSync(f, 'utf8').matchAll(/<Effect>([\s\S]*?)<\/Effect>/g)) {
    const g = k => (m[1].match(new RegExp('<' + k + '>([^<]*)<')) || [])[1], id = g('File').replace(/^\//, '').replace(/\.xml$/i, '').toLowerCase();
    if (!out[id]) { lost.push(key + ' ' + id); continue; }
    const e = { Fx: id }; const h = g('Helper');
    if (h) { const q = help[h.toLowerCase()]; if (!q) { lost.push(key + ' ' + h); continue; } e.At = q.slice(12, 15).map(x => round(x)); const n = i => { const r = q.slice(i, i + 3), s = Math.hypot(...r) || 1; return r.map(x => round(x / s, 4)); }; const u = n(4), w = n(8); if (Math.abs(u[1] - 1) > 0.002 || Math.abs(w[2] - 1) > 0.002) { e.Up = u; e.Fwd = w; } }
    else { const b = m[1].match(/<PositionXYZ>([\s\S]*?)<\/PositionXYZ>/); if (b) e.At = ['x', 'y', 'z'].map(a => parseFloat((b[1].match(new RegExp('<' + a + '>([^<]*)<')) || [])[1]) || 0); }
    const b = m[1].match(/<PositionDelta>([\s\S]*?)<\/PositionDelta>/); if (b) e.Box = ['x', 'y', 'z'].map(a => parseFloat((b[1].match(new RegExp('<' + a + '>([^<]*)<')) || [])[1]) || 0);
    if (g('ActivationRadius')) e.Radius = parseFloat(g('ActivationRadius')); if (g('ActivationSplinePosition')) e.From = parseFloat(g('ActivationSplinePosition')), e.To = parseFloat(g('DeactivationSplinePosition')); if (g('AttachedToCamera') === 'true') e.Camera = true;
    l += '\t\t' + lua(e) + ',\n';
  }
  // the start points of the fireworks at the finish
  const fw = Object.entries(help).filter(([n]) => /^vfx_fireworks/.test(n)).map(([, q]) => q.slice(12, 15).map(x => round(x)));
  const tx = fs.readFileSync(path.join(path.dirname(f), 'track.xml'), 'utf8'), own = (k, n) => { const q = tx.match(new RegExp('<' + k + '>([^<]*)<')); return q ? `${n} = ${JSON.stringify(path.basename(q[1], '.xml').toLowerCase())}, ` : ''; };
  tl += `\t${key} = {${own('KartContactDirt', 'Dirt')}${own('KartContactSnow', 'Snow')}Fireworks = ${lua(fw)}, List = {\n${l}\t}},\n`;
}
fs.writeFileSync(path.join(DATA, 'TrackFx.luau'), `-- Generated by tools/gen_fx.js from the vfxlist.xml and the named points of every track. Do not edit. Game units and axes\nreturn {\n${tl}}\n`);
// ---- pictures
const dir = path.join(ROOT, 'roblox/fx'); fs.mkdirSync(dir, { recursive: true });
let bin = Buffer.alloc(0); const views = [], acc = [], nodes = [], meshes = [], mats = [], texs = [], images = [];
const put = b => { while (bin.length % 4) bin = Buffer.concat([bin, Buffer.alloc(1)]); views.push({ buffer: 0, byteOffset: bin.length, byteLength: b.length }); bin = Buffer.concat([bin, b]); return views.length - 1; };
const fl = a => { const b = Buffer.alloc(a.length * 4); a.forEach((x, i) => b.writeFloatLE(x, i * 4)); return b; };
const vp = put(fl([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0])), vn = put(fl([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1])), vt = put(fl([0, 1, 1, 1, 1, 0, 0, 0])), ix = Buffer.alloc(24); [0, 1, 2, 0, 2, 3].forEach((x, i) => ix.writeUInt32LE(x, i * 4)); const vi = put(ix);
acc.push({ bufferView: vp, componentType: 5126, count: 4, type: 'VEC3', min: [-1, -1, 0], max: [1, 1, 0] }, { bufferView: vn, componentType: 5126, count: 4, type: 'VEC3' }, { bufferView: vt, componentType: 5126, count: 4, type: 'VEC2' }, { bufferView: vi, componentType: 5125, count: 6, type: 'SCALAR' });
let i = 0; for (const [k, u] of [...used].sort()) {
  if (process.env.FXONLY && !new RegExp(process.env.FXONLY).test(k)) continue; // only these pictures, into fxtex_part.glb
  const src = readPng(texFile[u.name]); let { W, H: h, p } = src;
  let over = 0, clear = 0; for (let q = 0; q < p.length; q += 4) { if (p[q + 3] < 250) clear++; if (Math.max(p[q], p[q + 1], p[q + 2]) > p[q + 3] + 6) over++; }
  if (u.pre && clear > W * h * 0.02 && over < W * h * 0.01) { p = Buffer.from(p); for (let q = 0; q < p.length; q += 4) { const a = p[q + 3]; if (a > 0) for (let c = 0; c < 3; c++) p[q + c] = Math.min(255, Math.round(p[q + c] * 255 / a)); } console.log('  made straight:', k); }
  if (u.glow) { p = Buffer.from(p); for (let q = 0; q < p.length; q += 4) { const m = Math.max(p[q], p[q + 1], p[q + 2]); p[q + 3] = m; if (m > 0) for (let c = 0; c < 3; c++) p[q + c] = Math.round(p[q + c] * 255 / m); } }
  if (u.turned) { // every cell turned by 90 degrees: up becomes right. A cell keeps its place, its sides change over
    const cw = Math.floor(W / u.cols), ch = Math.floor(h / u.rows), nW = ch * u.cols, nH = cw * u.rows, o = Buffer.alloc(nW * nH * 4);
    for (let r = 0; r < u.rows; r++) for (let c = 0; c < u.cols; c++) for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) { const s0 = ((r * ch + y) * W + c * cw + x) * 4, d0 = ((r * cw + x) * nW + c * ch + (ch - 1 - y)) * 4; p.copy(o, d0, s0, s0 + 4); }
    W = nW; h = nH; p = o;
  }
  const f = path.join(dir, k + '.png'); writePng(f, { W, H: h, p });
  images.push({ name: k, mimeType: 'image/png', bufferView: put(fs.readFileSync(f)) }); texs.push({ source: images.length - 1 });
  mats.push({ name: k, pbrMetallicRoughness: { baseColorTexture: { index: texs.length - 1 }, metallicFactor: 0, roughnessFactor: 1 }, alphaMode: 'BLEND' });
  meshes.push({ name: k, primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: mats.length - 1 }] });
  nodes.push({ name: k, mesh: meshes.length - 1, translation: [i++ * 3, 0, 0] });
}
while (bin.length % 4) bin = Buffer.concat([bin, Buffer.alloc(1)]);
let j = JSON.stringify({ asset: { version: '2.0' }, scene: 0, scenes: [{ nodes: nodes.map((_, q) => q) }], nodes, meshes, materials: mats, textures: texs, images, accessors: acc, bufferViews: views, buffers: [{ byteLength: bin.length }] }); while (Buffer.byteLength(j) % 4) j += ' ';
const head = Buffer.alloc(20), jb = Buffer.from(j), bh = Buffer.alloc(8); head.writeUInt32LE(0x46546C67, 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + jb.length + bin.length, 8); head.writeUInt32LE(jb.length, 12); head.writeUInt32LE(0x4E4F534A, 16); bh.writeUInt32LE(bin.length, 0); bh.writeUInt32LE(0x004E4942, 4);
fs.writeFileSync(path.join(dir, process.env.FXONLY ? 'fxtex_part.glb' : 'fxtex.glb'), Buffer.concat([head, jb, bh, bin]));
console.log(Object.keys(out).length, 'effects in', file, 'files,', used.size, 'pictures,', Math.round((28 + jb.length + bin.length) / 1024), 'KB; models:', Object.entries(models).map(e => e.join(':')).join(' '));
console.log('not found:', [...new Set(lost)].join(', ') || 'nothing');
