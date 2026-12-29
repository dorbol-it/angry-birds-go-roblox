// The sky behind the menus four times larger: node tools/menu_sky.js -> roblox/look/menu_sky1..4.png and menu_sea.png
// The original is 1024 x 256, packed hard, and stands on a board 900 studs wide. 1.8.7 and 2.9.2 hold the same picture packed differently: their mean has fewer marks of the packing.
// Then it is enlarged along smooth curves and its edges are drawn clean (shock filter with smoothing along the edges). DERIVED: no new detail is invented.
const { readPng, writePng } = require('./png.js')
const T = v => `converted/${v}/tex/environments/theme002/textures/`
const { enlarge, clean } = require('./sharpen.js')
const a = readPng(T('187') + 'skydome.png'), b = readPng(T('292') + 'skydome.png'), src = new Float32Array(a.W * a.H * 3)
let far = 0; for (let i = 0; i < a.W * a.H; i++) for (let c = 0; c < 3; c++) { const p = a.p[i * 4 + c], q = b.p[i * 4 + c]; far += Math.abs(p - q); src[i * 3 + c] = (p + q) / 2 }
console.log('the two differ by', (far / src.length).toFixed(2), 'of 255 on average')
const INNER = 1016, W = 4 * INNER, H = INNER, V0 = 0.331231833, V1 = 0.945205927, M = 4
const big = clean(enlarge(src, a.W, a.H, W, H), W, H, 16, 0.5, 0.22)
const y0 = Math.round(V0 * H), y1 = Math.round(V1 * H), h = y1 - y0 + 2 * M
for (let t = 0; t < 4; t++) { // each with 4 pixels of its neighbours around it
  const p = Buffer.alloc((INNER + 2 * M) * h * 4)
  for (let y = 0; y < h; y++) for (let x = 0; x < INNER + 2 * M; x++) { const i = ((y0 - M + y) * W + (t * INNER + x - M + W) % W) * 3, o = (y * (INNER + 2 * M) + x) * 4; for (let c = 0; c < 3; c++) p[o + c] = Math.max(0, Math.min(255, Math.round(big[i + c]))); p[o + 3] = 255 }
  writePng(`roblox/look/menu_sky${t + 1}.png`, { W: INNER + 2 * M, H: h, p })
}
const s = readPng(T('292') + 'skydome_ocean.png'), sf = new Float32Array(s.W * s.H * 3); for (let i = 0; i < s.W * s.H; i++) for (let c = 0; c < 3; c++) sf[i * 3 + c] = s.p[i * 4 + c]
const SW = 1024, SH = 256, sea = clean(enlarge(sf, s.W, s.H, SW, SH), SW, SH, 6, 0.4, 0.2), sp = Buffer.alloc(SW * SH * 4)
for (let i = 0; i < SW * SH; i++) { for (let c = 0; c < 3; c++) sp[i * 4 + c] = Math.max(0, Math.min(255, Math.round(sea[i * 3 + c]))); const u = (i % SW + 0.5) * s.W / SW | 0, v = ((i / SW | 0) + 0.5) * s.H / SH | 0; sp[i * 4 + 3] = s.p[(v * s.W + u) * 4 + 3] }
writePng('roblox/look/menu_sea.png', { W: SW, H: SH, p: sp }); console.log('tile', INNER + 2 * M, h, 'inner', INNER, y1 - y0)
