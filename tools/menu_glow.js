// Effect pictures with a black background, for the menus: their brightness becomes their opacity. node tools/menu_glow.js -> roblox/fx/*_g.png
const { readPng, writePng } = require('./png.js')
for (const n of ['vfx_explosionshockwave_flip', 'vfx_explosion_spike_v2_t1x1', 'ambient_shadow']) {
  const q = readPng(`roblox/fx/${n}.png`), p = Buffer.from(q.p)
  for (let i = 0; i < p.length; i += 4) { const m = Math.max(p[i], p[i + 1], p[i + 2]) * p[i + 3] / 255; p[i + 3] = Math.round(m); const b = Math.max(p[i], p[i + 1], p[i + 2]); for (let c = 0; c < 3; c++) p[i + c] = b > 0 ? Math.round(p[i + c] * 255 / b) : 255 }
  writePng(`roblox/fx/${n}_g.png`, { W: q.W, H: q.H, p }); console.log(n, q.W, q.H)
}
