// A sharp texture for the race coin: node tools/coin_tex.js   (output: roblox/props/items/coin_256.png)
// The original envobjects/coin texture is only 32x32 (1.8.7 and 2.9.2). The same bird face exists at 128x128 for the spinning coin of the
// menus (effects/fx_mesh/vfx_currencycoin_fe). This puts that face where the 32x32 one is, so the original coin model fits unchanged.
const fs = require('fs'), zlib = require('zlib'), src = fs.readFileSync(__dirname + '/sheets.js', 'utf8');
const { readPng, writePng } = new Function('fs', 'zlib', src.slice(src.indexOf('function readPng'), src.indexOf('function pack(')) + ';return {readPng,writePng}')(fs, zlib);
const old = readPng('converted/187/tex/envobjects/coin.png'), fe = readPng('converted/187/tex/effects/fx_mesh/vfx_currencycoin_fe.png'), S = 256, p = Buffer.alloc(S * S * 4);
const cub = t => { t = Math.abs(t); return t < 1 ? 1.5 * t ** 3 - 2.5 * t * t + 1 : t < 2 ? -0.5 * t ** 3 + 2.5 * t * t - 4 * t + 2 : 0; };
const at = (im, x, y) => { const X = Math.floor(x), Y = Math.floor(y), r = [0, 0, 0]; for (let j = -1; j < 3; j++) for (let i = -1; i < 3; i++) { const w = cub(x - X - i) * cub(y - Y - j), o = (Math.max(0, Math.min(im.H - 1, Y + j)) * im.W + Math.max(0, Math.min(im.W - 1, X + i))) * 4; for (let k = 0; k < 3; k++) r[k] += im.p[o + k] * w; } return r; };
const CX = 54, CY = 72.5, R = 47.5, IN = 40.5, RAD = 0.472, D = Math.PI / 180; // the face in the big picture: middle, radius, inner ring; its radius in the texture
const A = -128 * D, B = -48 * D; // the crest feathers cover the rim between these angles: fill it from the clean rim on both sides
for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
  const u = (x + 0.5) / S, v = (y + 0.5) / S, r = Math.hypot(u - 0.5, v - 0.5) / RAD; let c = at(old, u * old.W - 0.5, v * old.H - 0.5);
  if (r < 1.04) { const q = Math.min(r, 1) * R, a = Math.atan2(v - 0.5, u - 0.5), get = b => at(fe, CX + Math.cos(b) * q, CY + Math.sin(b) * q); c = get(a); if (q > IN && a > A && a < B) { const t = (a - A) / (B - A), l = get(A - (a - A) * 0.2), h = get(B + (B - a) * 0.2); c = l.map((n, k) => n * (1 - t) + h[k] * t); } }
  const o = (y * S + x) * 4; for (let k = 0; k < 3; k++) p[o + k] = Math.max(0, Math.min(255, Math.round(c[k]))); p[o + 3] = 255;
}
writePng('roblox/props/items/coin_256.png', { W: S, H: S, p });
