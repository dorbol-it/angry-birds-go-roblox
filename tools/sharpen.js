// Enlarging painted skies: along smooth curves, then the edges are drawn clean (shock filter with smoothing along the edges). No new detail is invented.
// node tools/sharpen.js theme002 skydome.png -> roblox/look/sharp/theme002_skydome.bin: the mean of 1.8.7 and 2.9.2 (same picture, packed differently), four times larger
const cubic = t => [(1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t * t + 4) / 6, (-3 * t ** 3 + 3 * t * t + 3 * t + 1) / 6, t ** 3 / 6] // smooth, never beyond the colours that are there
function enlarge(src, w, h, W, H, wrapY) { // src: Float32Array rgb
  const mid = new Float32Array(W * h * 3), out = new Float32Array(W * H * 3)
  for (let x = 0; x < W; x++) { const u = (x + 0.5) * w / W - 0.5, x0 = Math.floor(u), k = cubic(u - x0); for (let y = 0; y < h; y++) for (let c = 0; c < 3; c++) { let s = 0; for (let i = 0; i < 4; i++) s += k[i] * src[(y * w + ((x0 + i - 1) % w + w) % w) * 3 + c]; mid[(y * W + x) * 3 + c] = s } }
  for (let y = 0; y < H; y++) { const v = (y + 0.5) * h / H - 0.5, y0 = Math.floor(v), k = cubic(v - y0); for (let x = 0; x < W; x++) for (let c = 0; c < 3; c++) { let s = 0; for (let i = 0; i < 4; i++) s += k[i] * mid[(Math.max(0, Math.min(h - 1, y0 + i - 1)) * W + x) * 3 + c]; out[(y * W + x) * 3 + c] = s } }
  return out
}
function clean(I, W, H, rounds, sharp, smooth, low = 5, span = 9) { // low, span: from which steepness on something is an edge
  const L = new Float32Array(W * H), G = new Float32Array(W * H), N = new Float32Array(I.length), g = [0.06, 0.24, 0.4, 0.24, 0.06]
  const X = x => (x + W) % W, Y = y => Math.max(0, Math.min(H - 1, y))
  for (let n = 0; n < rounds; n++) {
    for (let i = 0; i < W * H; i++) L[i] = I[i * 3] * 0.3 + I[i * 3 + 1] * 0.59 + I[i * 3 + 2] * 0.11
    for (let pass = 0; pass < 2; pass++) { // a little blurred: the direction of the edges must not follow single dots
      for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { let s = 0; for (let k = -2; k < 3; k++) s += g[k + 2] * L[y * W + X(x + k)]; G[y * W + x] = s }
      for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { let s = 0; for (let k = -2; k < 3; k++) s += g[k + 2] * G[Y(y + k) * W + x]; L[y * W + x] = s }
    }
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const i = y * W + x, r = y * W + X(x + 1), l = y * W + X(x - 1), u = Y(y - 1) * W + x, d = Y(y + 1) * W + x, ur = Y(y - 1) * W + X(x + 1), ul = Y(y - 1) * W + X(x - 1), dr = Y(y + 1) * W + X(x + 1), dl = Y(y + 1) * W + X(x - 1)
      const gx = (L[r] - L[l]) / 2, gy = (L[d] - L[u]) / 2, m = gx * gx + gy * gy, xx = L[r] - 2 * L[i] + L[l], yy = L[d] - 2 * L[i] + L[u], xy = (L[dr] - L[ur] - L[dl] + L[ul]) / 4
      const across = m > 1e-4 ? (gx * gx * xx + 2 * gx * gy * xy + gy * gy * yy) / m : 0, edge = Math.max(0, Math.min((Math.sqrt(m) - low) / span, 1)), s = Math.max(-1, Math.min(1, across / 0.6)) * edge * sharp
      for (let c = 0; c < 3; c++) {
        const v = I[i * 3 + c], R = I[r * 3 + c] - v, Q = v - I[l * 3 + c], D = I[d * 3 + c] - v, U = v - I[u * 3 + c], mm = (a, b) => a * b <= 0 ? 0 : Math.abs(a) < Math.abs(b) ? a : b
        const a = mm(R, Q), b = mm(D, U), grad = Math.sqrt(a * a + b * b)
        const cx = (I[r * 3 + c] - I[l * 3 + c]) / 2, cy = (I[d * 3 + c] - I[u * 3 + c]) / 2, cxy = (I[dr * 3 + c] - I[ur * 3 + c] - I[dl * 3 + c] + I[ul * 3 + c]) / 4
        const along = m > 1e-4 ? (gy * gy * (R - Q) - 2 * gx * gy * cxy + gx * gx * (D - U)) / m : (R - Q + D - U) / 2
        N[i * 3 + c] = v - s * grad + smooth * along
      }
    }
    I.set(N)
  }
  return I
}
module.exports = { enlarge, clean }
if (require.main === module) {
  const { readPng } = require('./png.js'), [, , th, file] = process.argv, P = v => `converted/${v}/tex/environments/${th}/textures/${file}`
  const a = readPng(P('187')), b = readPng(P('292')), src = new Float32Array(a.W * a.H * 3); let far = 0
  for (let i = 0; i < a.W * a.H; i++) for (let c = 0; c < 3; c++) far += Math.abs(a.p[i * 4 + c] - b.p[i * 4 + c]) / (a.W * a.H * 3)
  const same = a.W === b.W && a.H === b.H && far < 6 // otherwise 2.9.2 has another picture there
  for (let i = 0; i < a.W * a.H; i++) for (let c = 0; c < 3; c++) src[i * 3 + c] = same ? (a.p[i * 4 + c] + b.p[i * 4 + c]) / 2 : a.p[i * 4 + c]
  const W = a.W * 4, H = a.H * 4, big = clean(enlarge(src, a.W, a.H, W, H), W, H, 16, 0.5, 0.24, 1.2, 4), out = Buffer.alloc(W * H * 4)
  for (let i = 0; i < W * H; i++) { for (let c = 0; c < 3; c++) out[i * 4 + c] = Math.max(0, Math.min(255, Math.round(big[i * 3 + c]))); out[i * 4 + 3] = 255 }
  require('fs').mkdirSync('roblox/look/sharp', { recursive: true }); require('fs').writeFileSync(`roblox/look/sharp/${th}_${file.replace('.png', '')}.bin`, out)
  let holes = 0; for (let i = 3; i < a.p.length; i += 4) if (a.p[i] < 250) holes++
  console.log(th, file, 'differ by', far.toFixed(2), same ? 'mean of both' : '1.8.7 only', holes ? holes + ' see-through' : '')
}
