// Draws what tools/guidump.luau listed: node tools/guishot.js <dump.txt> <out.png> [background colour, default 6aa0c8]
const fs = require('fs'), { readPng, writePng } = require('./png.js'), L = fs.readFileSync(process.argv[2], 'utf8').replace(/\r/g, '').split('\n');
const UI = __dirname + '/../roblox/ui/', sheets = {}, sheet = n => sheets[n] ||= readPng(UI + n + '.png'), hex = s => [0, 2, 4].map(i => parseInt(s.slice(i, i + 2), 16));
const [, W, H] = L.find(l => l[0] === 'S').split(' ').map(Number), p = Buffer.alloc(W * H * 4, 255), bg = hex(process.argv[4] || '6aa0c8'); for (let i = 0; i < W * H; i++) for (let k = 0; k < 3; k++) p[i * 4 + k] = bg[k];
const blend = (x, y, c, a) => { if (x < 0 || y < 0 || x >= W || y >= H || a <= 0) return; const i = (y * W + x) * 4; for (let k = 0; k < 3; k++) p[i + k] = p[i + k] * (1 - a) + c[k] * a; };
function draw(im, x, y, w, h, rot, rx, ry, rw, rh, tint, alpha, grad) { // box filter when it is made smaller
  if (w <= 0 || h <= 0) return; if (!rw) { rw = im.W; rh = im.H; } const cx = x + w / 2, cy = y + h / 2, c = Math.cos(rot * Math.PI / 180), s = Math.sin(rot * Math.PI / 180), R = Math.ceil(Math.hypot(w, h) / 2) + 1, n = Math.max(1, Math.min(4, Math.ceil(Math.abs(rw) / w)));
  for (let Y = Math.max(0, Math.floor(cy - R)); Y < Math.min(H, cy + R); Y++) for (let X = Math.max(0, Math.floor(cx - R)); X < Math.min(W, cx + R); X++) { let A = 0, C = [0, 0, 0];
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) { const dx = X + (i + 0.5) / n - cx, dy = Y + (j + 0.5) / n - cy, u = (dx * c + dy * s) / w + 0.5, v = (-dx * s + dy * c) / h + 0.5; if (u < 0 || v < 0 || u >= 1 || v >= 1) continue; const sx = Math.floor(rx + u * rw), sy = Math.floor(ry + v * rh); if (sx < 0 || sy < 0 || sx >= im.W || sy >= im.H) continue; const o = (sy * im.W + sx) * 4, a = im.p[o + 3]; A += a; for (let k = 0; k < 3; k++) C[k] += im.p[o + k] * a; }
    if (!A) continue; const t = grad ? tint.map((q, k) => q + (grad[k] - q) * Math.max(0, Math.min(1, (Y - y) / h))) : tint; blend(X, Y, C.map((q, k) => q / A * t[k] / 255), A / (n * n * 255) * alpha); } }
for (const l of L) { const q = l.split(' ');
  if (q[0] === 'F') { const [x, y, w, h] = q.slice(1, 5).map(Number), c = hex(q[5]); for (let Y = y; Y < y + h; Y++) for (let X = x; X < x + w; X++) blend(X, Y, c, +q[6]); }
  if (q[0] === 'I' && q[1][0] !== '?') { const v = q.slice(2, 11).map(Number); draw(sheet(q[1]), v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], hex(q[11]), +q[12]); }
  if (q[0] === 'T') { const G = (global.G ||= {})[q[1]] ||= (() => { const t = fs.readFileSync(__dirname + '/../roblox/src/ABG/Data/Glyphs.luau', 'utf8'), i = t.indexOf(`\t${q[1]} = {`), o = {}; for (const g of t.slice(i, t.indexOf('\n\t}}', i)).matchAll(/\[(\d+)\] = \{([^}]*)\}/g)) o[g[1]] = g[2].split(',').map(Number); return o; })(), k = +q[4] / 100, rot = +q[5];
    for (const layer of +q[9] ? ['_fill'] : ['_outline', '_fill']) for (const e of q[10].split(',')) { const [ox, code] = e.split(':').map(Number), g = G[code]; if (g) draw(sheet(q[1] + layer), +q[2] + ox, +q[3], g[2] * k, g[3] * k, rot, g[0], g[1], g[2], g[3], layer === '_fill' ? hex(q[6]) : [0, 0, 0], +q[7], layer === '_fill' && q[8] !== '-' ? hex(q[8]) : null); } }
}
writePng(process.argv[3], { W, H, p });
