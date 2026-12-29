// The look of every track: node gen_look.js
// 1. The original sky domes (environments/themeXXX/models/skybox*.xgm, exported with export_kart props) painted onto the six sides of Roblox's Sky.
// 2. The dark edges and the speed lines (vignette.xgm, speed_lines.xgm) as pictures for the screen.
// 3. Data/Look.luau: tint, glow, dark edges and speed lines from every track.xml.
// Pictures go to roblox/look/*.png and, one small quad each, into roblox/look/look1..n.glb for the upload.
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process'), { readPng, writePng } = require('./png.js');
const ROOT = path.join(__dirname, '..'), SHARP = process.argv[2] === 'sharp', OUT = path.join(ROOT, SHARP ? 'roblox/look/sharp' : 'roblox/look'), EXP = path.join(ROOT, 'tools/abgtool/target/release/export_kart.exe'), SIZE = SHARP ? 1024 : 512;
// sharp: the domes with their pictures four times larger (first tools/sharpen.js for every skydome)
const sharp = (t, th) => { if (!t) return t; for (const f of fs.readdirSync(path.join(ROOT, 'converted/187/tex/environments', th, 'textures')).filter(f => /^skydome/.test(f))) { const q = readPng(path.join(ROOT, 'converted/187/tex/environments', th, 'textures', f)); if (q.W === t.W && q.H === t.H && q.p.equals(t.p)) { const b = path.join(OUT, th + '_' + f.replace('.png', '') + '.bin'); if (!fs.existsSync(b)) { console.log('  not enlarged:', f); return t; } console.log('  sharp:', f); return { W: t.W * 4, H: t.H * 4, p: fs.readFileSync(b) }; } } return t; };
fs.mkdirSync(OUT, { recursive: true });
const EXT = path.join(ROOT, 'extracted/187/environments'), TMP = 'tmp' + (SHARP ? process.argv[3] || '' : '');
const TRACKS = { theme002: ['run000', 'run001', 'run002', 'run003'], theme003: ['run000', 'run003', 'run006'], theme004: ['run000', 'run003', 'run006'], theme005: ['run000', 'run003', 'run006'], theme006: ['run001', 'run002', 'run003'] };

// a model as triangles in Roblox axes (units), with picture and corner colours
function model(file, near, name) {
  execFileSync(EXP, ['props', path.join(ROOT, 'converted/187/tex/environments', near), name, path.join(OUT, TMP), `M=${file}`], { cwd: ROOT, stdio: 'pipe' });
  const b = fs.readFileSync(path.join(OUT, TMP, name + '.glb')), l = b.readUInt32LE(12), j = JSON.parse(b.slice(20, 20 + l)), bin = b.slice(28 + l);
  const lua = fs.readFileSync(path.join(OUT, TMP, name + '_model.luau'), 'utf8');
  const get = (i, n, f) => { const a = j.accessors[i], v = j.bufferViews[a.bufferView], o = []; for (let k = 0; k < a.count * n; k++) o.push(f(bin, v.byteOffset + (a.byteOffset || 0), k)); return o; };
  const F = (d, o, k) => d.readFloatLE(o + 4 * k), U = (d, o, k) => d.readUInt32LE(o + 4 * k), B = (d, o, k) => d[o + k];
  return j.meshes.map(m => {
    const p = m.primitives[0], c = lua.match(new RegExp('\\b' + m.name + ' = \\{([^}]*)\\}'))[1].split(',').map(Number);
    const pos = get(p.attributes.POSITION, 3, F).map((v, k) => v / 3 + (k % 3 === 2 ? -c[2] : c[k % 3]));
    const t = j.materials[p.material].pbrMetallicRoughness.baseColorTexture; let tex = null;
    if (t) { const v = j.bufferViews[j.images[j.textures[t.index].source].bufferView], f = path.join(OUT, TMP, '_t.png'); fs.writeFileSync(f, bin.slice(v.byteOffset, v.byteOffset + v.byteLength)); tex = readPng(f); if (SHARP) tex = sharp(tex, near); }
    let r = 0; for (let k = 0; k < pos.length; k += 3) r = Math.max(r, Math.hypot(pos[k], pos[k + 1], pos[k + 2]));
    return { name: m.name, pos, uv: get(p.attributes.TEXCOORD_0, 2, F), col: get(p.attributes.COLOR_0, 4, B), idx: get(p.indices, 1, U), tex, r };
  }).sort((a, b) => b.r - a.r).map((m, i) => { if (i && m.tex) { let dark = 0, clear = 0; const n = m.tex.p.length / 4; for (let q = 0; q < n; q++) { if (m.tex.p[4 * q + 3] < 250) clear++; if (Math.max(m.tex.p[4 * q], m.tex.p[4 * q + 1], m.tex.p[4 * q + 2]) < 24) dark++; } m.add = clear < n * 0.02; } return m; }); // sun and northern lights: a picture without holes in front of the dome is light that is added
}
function sample(t, u, v) {
  if (!t) return [255, 255, 255, 255];
  const x = (u - Math.floor(u)) * t.W - 0.5, y = (v - Math.floor(v)) * t.H - 0.5, x0 = Math.floor(x), y0 = Math.floor(y), fx = x - x0, fy = y - y0, o = [0, 0, 0, 0];
  for (const [dx, dy, w] of [[0, 0, (1 - fx) * (1 - fy)], [1, 0, fx * (1 - fy)], [0, 1, (1 - fx) * fy], [1, 1, fx * fy]]) { const q = (((y0 + dy + t.H) % t.H) * t.W + (x0 + dx + t.W) % t.W) * 4; for (let k = 0; k < 4; k++) o[k] += t.p[q + k] * w; }
  return o;
}
// one view: right, up, forward; perspective with 90 degrees, or flat (ortho = half width) for the screen pictures
function draw(meshes, R, U, F, W, ortho) {
  const p = Buffer.alloc(W * W * 4); const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  for (const m of meshes) for (let t = 0; t < m.idx.length; t += 3) {
    let poly = [0, 1, 2].map(k => { const i = m.idx[t + k], v = [m.pos[3 * i], m.pos[3 * i + 1], m.pos[3 * i + 2]]; return { x: dot(v, R), y: dot(v, U), z: ortho ? 1 : dot(v, F), a: [m.uv[2 * i], m.uv[2 * i + 1], m.col[4 * i], m.col[4 * i + 1], m.col[4 * i + 2], m.col[4 * i + 3]] }; });
    if (!ortho) { const near = m.r * 1e-4, o = []; for (let k = 0; k < poly.length; k++) { const a = poly[k], b = poly[(k + 1) % poly.length]; if (a.z > near) o.push(a); if ((a.z > near) !== (b.z > near)) { const s = (near - a.z) / (b.z - a.z); o.push({ x: a.x + (b.x - a.x) * s, y: a.y + (b.y - a.y) * s, z: near, a: a.a.map((q, i) => q + (b.a[i] - q) * s) }); } } poly = o; }
    for (let k = 1; k + 1 < poly.length; k++) {
      const v = [poly[0], poly[k], poly[k + 1]].map(q => ({ X: (ortho ? q.x / ortho : q.x / q.z) * W / 2 + W / 2, Y: W / 2 - (ortho ? q.y / ortho : q.y / q.z) * W / 2, w: 1 / q.z, a: q.a }));
      const A = (v[1].X - v[0].X) * (v[2].Y - v[0].Y) - (v[2].X - v[0].X) * (v[1].Y - v[0].Y); if (Math.abs(A) < 1e-9) continue;
      const x0 = Math.max(0, Math.floor(Math.min(v[0].X, v[1].X, v[2].X))), x1 = Math.min(W - 1, Math.ceil(Math.max(v[0].X, v[1].X, v[2].X))), y0 = Math.max(0, Math.floor(Math.min(v[0].Y, v[1].Y, v[2].Y))), y1 = Math.min(W - 1, Math.ceil(Math.max(v[0].Y, v[1].Y, v[2].Y)));
      for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
        const X = x + 0.5, Y = y + 0.5, b1 = ((X - v[0].X) * (v[2].Y - v[0].Y) - (v[2].X - v[0].X) * (Y - v[0].Y)) / A, b2 = ((v[1].X - v[0].X) * (Y - v[0].Y) - (X - v[0].X) * (v[1].Y - v[0].Y)) / A, b0 = 1 - b1 - b2;
        if (b0 < -1e-6 || b1 < -1e-6 || b2 < -1e-6) continue;
        const w = b0 * v[0].w + b1 * v[1].w + b2 * v[2].w, at = i => (b0 * v[0].a[i] * v[0].w + b1 * v[1].a[i] * v[1].w + b2 * v[2].a[i] * v[2].w) / w;
        const s = sample(m.tex, at(0), at(1)), q = (y * W + x) * 4, al = s[3] * at(5) / 65025; if (m.add) { for (let c = 0; c < 3; c++) p[q + c] = Math.min(255, p[q + c] + s[c] * at(2 + c) / 255 * al); continue; } const was = p[q + 3] / 255, full = al + was * (1 - al); if (full <= 0) continue;
        for (let c = 0; c < 3; c++) p[q + c] = Math.min(255, (s[c] * at(2 + c) / 255 * al + p[q + c] * was * (1 - al)) / full);
        p[q + 3] = Math.round(full * 255);
      }
    }
  }
  return { W, H: W, p };
}
// the six sides as they are seen from the inside; Up and Down turned the way Roblox wants them (found with a test sky)
const SIDES = JSON.parse(fs.readFileSync(path.join(__dirname, 'sky_sides.json'), 'utf8'));
const pics = []; // name, picture
if (process.argv[2] === 'test') { // every side in its own colour, white along its top, black along its right side
  const col = { Ft: [255, 0, 0], Bk: [0, 255, 0], Lf: [0, 0, 255], Rt: [255, 255, 0], Up: [255, 0, 255], Dn: [0, 255, 255] };
  for (const s in col) { const W = 128, p = Buffer.alloc(W * W * 4); for (let y = 0; y < W; y++) for (let x = 0; x < W; x++) { const c = y < 24 ? [255, 255, 255] : x >= W - 24 ? [0, 0, 0] : col[s], q = (y * W + x) * 4; p[q] = c[0]; p[q + 1] = c[1]; p[q + 2] = c[2]; p[q + 3] = 255; } pics.push(['test_' + s, { W, H: W, p }]); }
} else if (process.argv[2] === 'extra') { // tyre marks as they are; glares and flares are added light: their brightness becomes the picture's opacity
  const T = path.join(ROOT, 'converted/187/tex/effects');
  for (const n of ['skid', 'skid_snow']) pics.push([n, readPng(path.join(T, n + '.png'))]);
} else if (process.argv[2] === 'flares') { // glares and flares are added light: their brightness becomes the picture's opacity. Four times larger along a smooth curve (cubic B-spline): the originals are 64 pixels wide and fill half the screen
  const T = path.join(ROOT, 'converted/187/tex/effects'), K = 4, B = t => [(1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t * t + 4) / 6, (-3 * t ** 3 + 3 * t * t + 3 * t + 1) / 6, t ** 3 / 6];
  for (const n of ['glare1', 'glare2', 'glare3', 'glare4', 'glare5', 'glare6', 'glare7', 'glare8', 'glare9', 'glare10', 'flare1', 'flare3', 'flare4', 'flare6', 'flare7', 'flare8', 'flare9']) {
    const s = readPng(path.join(T, n + '.png')), W = s.W * K, H = s.H * K, p = Buffer.alloc(W * H * 4), at = (x, y, c) => x < 0 || y < 0 || x >= s.W || y >= s.H ? 0 : s.p[(y * s.W + x) * 4 + c];
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const u = (x + 0.5) / K - 0.5, v = (y + 0.5) / K - 0.5, x0 = Math.floor(u), y0 = Math.floor(v), bx = B(u - x0), by = B(v - y0), c = [0, 0, 0], o = (y * W + x) * 4;
      for (let j = 0; j < 4; j++) for (let i = 0; i < 4; i++) for (let k = 0; k < 3; k++) c[k] += bx[i] * by[j] * at(x0 + i - 1, y0 + j - 1, k);
      const a = Math.max(...c); for (let k = 0; k < 3; k++) p[o + k] = a > 0.5 ? Math.round(c[k] * 255 / a) : 255; p[o + 3] = Math.round(a);
    }
    pics.push([n, { W, H, p }]);
  }
} else {
  // lamps (sprite_helper points with <Sprites>) and sun flares (flare_source / flare_trigger with <LensFlareN>)
  const H = JSON.parse(fs.readFileSync(path.join(ROOT, 'converted/helpers187.json'), 'utf8')); let fl = '';
  for (const th in TRACKS) for (const run of TRACKS[th]) {
    const x = fs.readFileSync(path.join(ROOT, 'converted/187/xml/environments', th, 'tracks', run, 'track.xml'), 'utf8'), key = th + '_' + run, num = n => parseInt((n.match(/(\d+)$/) || [0, 0])[1]), at = m => '{' + m.slice(12, 15).map(v => +v.toFixed(2)).join(', ') + '}';
    const val = (t, k) => { const m = t.match(new RegExp('<' + k + '>([^<]*)<')); return m ? m[1] : undefined; };
    const sp = {}; for (const m of x.matchAll(/<Sprite(\d+)>([\s\S]*?)<\/Sprite\1>/g)) sp[+m[1]] = m[2];
    const lamps = []; let none = 0; const list = H[key].filter(h => /^sprite_helper/i.test(h[0])), zero = list.some(h => num(h[0]) === 0);
    for (const [n, m] of list) { const t = sp[num(n)] || sp[num(n) - 1]; if (!t) { none++; continue; } const c = t.match(/<Colour r="(\d+)" g="(\d+)" b="(\d+)"/); lamps.push(`{${at(m)}, "${val(t, 'TextureName').replace('.bmp', '')}", {${c.slice(1, 4).join(', ')}}, ${parseFloat(val(t, 'NearScale'))}, ${parseFloat(val(t, 'FarScale'))}, ${parseFloat(val(t, 'FarScaleDistance'))}}`); }
    const tr = {}; for (const [n, m] of H[key]) if (/^flare_trigger/i.test(n)) tr[num(n)] = m; const src = H[key].filter(h => /^flare_source\d*$/i.test(h[0])).sort((a, b) => num(a[0]) - num(b[0])), flares = [];
    for (const m of x.matchAll(/<LensFlare(\d+)>([\s\S]*?)<\/LensFlare\1>/g)) {
      const i = +m[1], off = src.some(h => num(h[0]) === 0) ? 0 : 1, s = src.find(h => num(h[0]) === i + off); if (!s) continue; const g = k => parseFloat(val(m[2], k)), parts = [];
      for (let k = 1; k < 9; k++) if (g('MaxStrength' + k) > 0 && g('Size' + k) > 0) parts.push(`{"${val(m[2], 'Texture' + k).replace('.bmp', '')}", ${g('MaxStrength' + k)}, ${g('Size' + k)}, ${g('Offset' + k)}}`);
      if (parts.length) flares.push(`{At = ${at(s[1])}, Near = ${at((tr[i + off] || s[1]))}, Radius = ${g('Radius')}, In = ${g('FadeInSpeed')}, Out = ${g('FadeOutSpeed')}, ${parts.join(', ')}}`);
    }
    console.log(key, lamps.length, 'lamps', none ? '(' + none + ' without entry)' : '', flares.length, 'flares');
    fl += `\t${key} = {\n\t\tLamps = {${lamps.join(', ')}},\n\t\tFlares = {\n${flares.map(q => '\t\t\t' + q + ',\n').join('')}\t\t},\n\t},\n`;
  }
  if (!SHARP) fs.writeFileSync(path.join(ROOT, 'roblox/src/ABG/Data/Lights.luau'), '-- Generated by tools/gen_look.js from the track.xml files and named points of 1.8.7. Do not edit.\n-- Lamps: place, picture, colour, size near, size far, distance of the far size. Flares: sun, place that switches it on, radius, how fast it comes and goes, then\n-- its pictures: name, greatest strength, size, offset (how far from the middle of the screen towards the sun)\nreturn {\n' + fl + '}\n');
  
  const lua = [];
  const skies = {};
  // distance fog of every scene: head of shaders.xmat (names, then size, flags, floats). Last eight: start, greatest share, end, exponent, colour
  const X = fs.readFileSync(path.join(ROOT, 'extracted/187/shaders.xmat')), scenes = []; let o = 8; while (/^[A-Za-z]\w+$/.test(X.slice(o, o + 64).toString('latin1').split('\0')[0])) { scenes.push(X.slice(o, o + 64).toString('latin1').split('\0')[0]); o += 64; }
  const fog = {}; for (const n of scenes) { const size = X.readUInt32LE(o), c = (size - 4) / 4; if (c >= 24) fog[n] = [...Array(8)].map((_, i) => +X.readFloatLE(o + 8 + 4 * (c - 8 + i)).toFixed(3)); o += 4 + size; }
  for (const th in TRACKS) for (const run of TRACKS[th]) {
    const n = 'skybox' + run.slice(3), dir = path.join(EXT, th, 'models'), f = [n, 'skybox'].find(q => fs.existsSync(path.join(dir, q + '.xgm'))), base = th.slice(5) + '_' + f; // CSkyBox::CSkyBox
    const x = fs.readFileSync(path.join(ROOT, 'converted/187/xml/environments', th, 'tracks', run, 'track.xml'), 'utf8');
    const g = (block, tag) => { const b = x.match(new RegExp('<' + block + '>([\\s\\S]*?)</' + block + '>')); const v = b && b[1].match(new RegExp('<' + tag + '>([^<]*)<')); return v ? parseFloat(v[1]) : undefined; };
    // the material of the dome (SkyBoxAltFog) mixes its picture with this colour, so tracks that share a dome can have different skies
    const i = g('AlternativeFog', 'Intensity') || 0, tint = i > 0 ? [i, ...['Red', 'Green', 'Blue'].map(c => g('AlternativeFog', c))] : null, same = Object.keys(skies).find(k => k.startsWith(base) && JSON.stringify(skies[k].tint) === JSON.stringify(tint) && skies[k].base === base), key = same || (tint ? base + '_' + run : base);
    skies[key] ??= { file: path.join(dir, f + '.xgm'), th, tint, base };
    const e = [`Sky = "${key}"`], q = fog[th + '_' + run]; if (q && q[1] > 0 && q[2] > q[0]) e.push(`Fog = {${q.join(', ')}}`);
    if (g('Bloom', 'Bloom_Intensity')) e.push(`Bloom = {${g('Bloom', 'Bloom_Color_Threshold')}, ${g('Bloom', 'Bloom_Intensity')}}`);
    if (g('DepthOfField', 'DOF_InGame_Strength')) e.push(`Blur = {${g('DepthOfField', 'DOF_InGame_FocalDistance')}, ${g('DepthOfField', 'DOF_InGame_Deadzone')}, ${g('DepthOfField', 'DOF_InGame_Strength')}}`);
    e.push(`Edge = {${g('Vignette', 'SpeedScale')}, ${g('Vignette', 'FadeSpeed')}}`, `Lines = {${g('Vignette', 'SpeedLineThreshold')}, ${g('Vignette', 'SpeedLineRotation')}, ${g('Vignette', 'SpeedLineFadeSpeed')}}`);
    lua.push(`\t${th}_${run} = {${e.join(', ')}},`);
  }
  if (!SHARP) fs.writeFileSync(path.join(ROOT, 'roblox/src/ABG/Data/Look.luau'), '-- Generated by tools/gen_look.js from the track.xml files of 1.8.7. Do not edit.\n-- Fog: start, greatest share, end, exponent, r, g, b; Bloom: threshold, strength; Edge: speed for full dark edges, how fast;\n-- Lines: share of that speed from which the speed lines show, how far they turn (degrees), how fast they fade; Blur: distance, free range, strength\nreturn {\n' + lua.join('\n') + '\n}\n');
  if (process.argv[2] === 'data') process.exit();
  if (SHARP && process.argv[3]) for (const k in skies) if (!k.startsWith(process.argv[3])) delete skies[k];
  if (process.argv[2] === 'tinted') for (const k in skies) if (!skies[k].tint) delete skies[k]; // only what is new after the first upload
  for (const k in skies) { const m = model(skies[k].file, skies[k].th, 'sky_' + k); console.log(k, m.map(q => q.name + ' ' + Math.round(q.r)).join(', ')); for (const s in SIDES) { const [R, U, F] = SIDES[s], q = draw(m, R, U, F, SIZE); let hole = 0; for (let i = 3; i < q.p.length; i += 4) { if (q.p[i] < 250) hole++; q.p[i] = 255; } if (hole) console.log('  hole in', s, hole); const t = skies[k].tint; if (t) for (let i = 0; i < q.p.length; i++) if (i % 4 < 3) q.p[i] = Math.max(0, Math.min(255, q.p[i] * (1 - t[0]) + 255 * t[1 + i % 4] * t[0])); for (let i = 0; i < q.p.length; i++) if (i % 4 < 3) q.p[i] = Math.round(q.p[i] / 1.2); pics.push([k + '_' + s, q]); } // darker by the exposure that brings the scenery to the brightness of the original (Look.luau, BRIGHT): together 1
  }
  if (!SHARP) for (const [n, f] of [['edges', 'vignette'], ['lines', 'speed_lines']]) { const m = model(path.join(EXT, 'theme002/models', f + '.xgm'), 'theme002', f); let h = 0; for (const q of m) for (let i = 0; i < q.pos.length; i += 3) h = Math.max(h, Math.abs(q.pos[i + 1]), Math.abs(q.pos[i + 2])); console.log(f, m[0].tex && m[0].tex.W, 'half', h); const q = draw(m, [0, 0, -1], [0, 1, 0], [1, 0, 0], 1024, h); if (n === 'lines') for (let i = 0; i < q.p.length; i += 4) { const a = Math.max(q.p[i], q.p[i + 1], q.p[i + 2]); if (a) { for (let c = 0; c < 3; c++) q.p[i + c] = Math.round(q.p[i + c] * 255 / a); q.p[i + 3] = Math.round(q.p[i + 3] * a / 255); } } pics.push([n, q]); }
}
let bin, views, images, n = 0; const quad = [];
const start = () => { bin = []; views = []; images = []; bin.size = 0; }, put = b => { const pad = (4 - bin.size % 4) % 4; if (pad) { bin.push(Buffer.alloc(pad)); bin.size += pad; } views.push({ buffer: 0, byteOffset: bin.size, byteLength: b.length }); bin.push(b); bin.size += b.length; return views.length - 1; };
const fl = a => { const b = Buffer.alloc(a.length * 4); a.forEach((x, i) => b.writeFloatLE(x, i * 4)); return b; };
function finish() {
  if (!images.length) return; const ix = Buffer.alloc(24);[0, 1, 2, 0, 2, 3].forEach((x, i) => ix.writeUInt32LE(x, i * 4));
  const a = [put(fl([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0])), put(fl([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1])), put(fl([0, 1, 1, 1, 1, 0, 0, 0])), put(ix)];
  const j0 = { asset: { version: '2.0' }, scene: 0, scenes: [{ nodes: images.map((_, i) => i) }], nodes: images.map((q, i) => ({ name: q.name, mesh: i, translation: [i * 3, 0, 0] })), meshes: images.map((q, i) => ({ name: q.name, primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: i }] })), materials: images.map((q, i) => ({ name: q.name, pbrMetallicRoughness: { baseColorTexture: { index: i }, metallicFactor: 0, roughnessFactor: 1 } })), textures: images.map((_, i) => ({ source: i })), images, accessors: [{ bufferView: a[0], componentType: 5126, count: 4, type: 'VEC3', min: [-1, -1, 0], max: [1, 1, 0] }, { bufferView: a[1], componentType: 5126, count: 4, type: 'VEC3' }, { bufferView: a[2], componentType: 5126, count: 4, type: 'VEC2' }, { bufferView: a[3], componentType: 5125, count: 6, type: 'SCALAR' }], bufferViews: views, buffers: [{ byteLength: 0 }] };
  let body = Buffer.concat(bin); while (body.length % 4) body = Buffer.concat([body, Buffer.alloc(1)]); j0.buffers[0].byteLength = body.length;
  let j = JSON.stringify(j0); while (Buffer.byteLength(j) % 4) j += ' '; const jb = Buffer.from(j), h = Buffer.alloc(20), b2 = Buffer.alloc(8);
  h.writeUInt32LE(0x46546C67, 0); h.writeUInt32LE(2, 4); h.writeUInt32LE(28 + jb.length + body.length, 8); h.writeUInt32LE(jb.length, 12); h.writeUInt32LE(0x4E4F534A, 16); b2.writeUInt32LE(body.length, 0); b2.writeUInt32LE(0x004E4942, 4);
  const f = `look${process.argv[2] ? '_' + process.argv[2] + (SHARP ? process.argv[3] || '' : '') : ''}${/test|extra|flares/.test(process.argv[2]) ? '' : ++n}.glb`; fs.writeFileSync(path.join(OUT, f), Buffer.concat([h, jb, b2, body])); console.log(f, images.length, 'pictures', Math.round(body.length / 1024), 'KB'); start();
}
start();
for (const [k, q] of pics) { const f = path.join(OUT, k + '.png'); writePng(f, q); const d = fs.readFileSync(f); if (bin.size + d.length > (SHARP ? 9e6 : 4.5e6)) finish(); images.push({ name: k, mimeType: 'image/png', bufferView: put(d) }); }
finish();
fs.rmSync(path.join(OUT, TMP), { recursive: true, force: true });
