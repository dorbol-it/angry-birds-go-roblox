// The blue Party button of 1.8.7 without its words "Early Bird" (the game writes "Multiplayer" there): node tools/multiplayer_button.js -> roblox/ui/menu_multiplayer.png
const { readPng, writePng, cut } = require('./png.js')
const sheet = readPng('roblox/ui/menu15.png'), b = cut(sheet, { x: 393, y: 1, w: 390, h: 322 }, 1), { W, H, p } = b
// the letters: bright pixels in the strip above the masks, and a little around them
const strip = (x, y) => x > 52 && x < 325 && y > 36.5 + (x - 60) * 0.022 && y < 94, hot = new Uint8Array(W * H)
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const i = (y * W + x) * 4; if (strip(x, y) && p[i] > 60 && y < 91) hot[y * W + x] = 1 }
const mask = new Uint8Array(W * H), R = 4
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (hot[y * W + x]) for (let v = -R; v <= R; v++) for (let u = -R; u <= R; u++) if (u * u + v * v <= R * R + 1 && strip(x + u, y + v)) mask[(y + v) * W + x + u] = 1
// filled from the paper around them (the mean of the neighbours, over and over)
const f = Float32Array.from(p), at = []
for (let i = 0; i < W * H; i++) if (mask[i]) at.push(i)
for (const i of at) { f[i * 4] = 6; f[i * 4 + 1] = 72; f[i * 4 + 2] = 140 }
for (let n = 0; n < 1500; n++) for (const i of at) for (let c = 0; c < 3; c++) f[i * 4 + c] = (f[(i - 1) * 4 + c] + f[(i + 1) * 4 + c] + f[(i - W) * 4 + c] + f[(i + W) * 4 + c]) / 4
for (const i of at) for (let c = 0; c < 3; c++) p[i * 4 + c] = Math.round(f[i * 4 + c])
const O = 1, w = 392, h = 324, out = Buffer.alloc(w * h * 4)
for (let y = 0; y < H; y++) p.copy(out, ((y + O) * w + O) * 4, y * W * 4, (y + 1) * W * 4)
writePng('roblox/ui/menu_multiplayer.png', { W: w, H: h, p: out }); console.log('masked', at.length)
