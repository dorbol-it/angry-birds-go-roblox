// Read, write and shrink pictures. As a module: readPng(file) -> {W, H, p (RGBA)}, writePng(file, picture), cut(picture, {x, y, w, h}, scale)
const fs = require('fs'), zlib = require('zlib');
function readPng(f) {
  const d = fs.readFileSync(f); let o = 8, W, H, ch; const idat = [];
  while (o < d.length) { const n = d.readUInt32BE(o), t = d.toString('latin1', o + 4, o + 8), b = d.subarray(o + 8, o + 8 + n); if (t === 'IHDR') { W = b.readUInt32BE(0); H = b.readUInt32BE(4); ch = { 0: 1, 2: 3, 4: 2, 6: 4 }[b[9]]; if (b[8] !== 8 || b[12]) throw Error('png ' + f); } if (t === 'IDAT') idat.push(b); o += 12 + n; }
  const r = zlib.inflateSync(Buffer.concat(idat)), s = W * ch, p = Buffer.alloc(W * H * 4), line = Buffer.alloc(s), prev = Buffer.alloc(s);
  for (let y = 0; y < H; y++) {
    const ft = r[y * (s + 1)], src = y * (s + 1) + 1;
    for (let i = 0; i < s; i++) { const a = i >= ch ? line[i - ch] : 0, b = prev[i], c = i >= ch ? prev[i - ch] : 0; let v = r[src + i]; if (ft === 1) v += a; else if (ft === 2) v += b; else if (ft === 3) v += (a + b) >> 1; else if (ft === 4) { const q = a + b - c, pa = Math.abs(q - a), pb = Math.abs(q - b), pc = Math.abs(q - c); v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c; } line[i] = v & 255; }
    for (let x = 0; x < W; x++) for (let k = 0; k < 4; k++) p[(y * W + x) * 4 + k] = ch === 4 ? line[x * 4 + k] : k === 3 ? (ch === 2 ? line[x * 2 + 1] : 255) : line[x * ch + (ch >= 3 ? k : 0)];
    line.copy(prev);
  }
  return { W, H, p };
}
const crcT = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ n >>> 1 : n >>> 1; return n >>> 0; });
const crc = b => { let c = ~0; for (const x of b) c = crcT[(c ^ x) & 255] ^ c >>> 8; return ~c >>> 0; };
function writePng(f, { W, H, p }) {
  const raw = Buffer.alloc((W * 4 + 1) * H); for (let y = 0; y < H; y++) p.copy(raw, y * (W * 4 + 1) + 1, y * W * 4, (y + 1) * W * 4);
  const ck = (t, b) => { const h = Buffer.alloc(8), e = Buffer.alloc(4); h.writeUInt32BE(b.length); h.write(t, 4, 'latin1'); e.writeUInt32BE(crc(Buffer.concat([h.subarray(4), b]))); return Buffer.concat([h, b, e]); };
  const i = Buffer.alloc(13); i.writeUInt32BE(W); i.writeUInt32BE(H, 4); i[8] = 8; i[9] = 6;
  fs.writeFileSync(f, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), ck('IHDR', i), ck('IDAT', zlib.deflateSync(raw, { level: 9 })), ck('IEND', Buffer.alloc(0))]));
}
// area-average a rectangle down by k (alpha weighted)
function cut(im, r, k) {
  const w = Math.max(1, Math.round(r.w * k)), h = Math.max(1, Math.round(r.h * k)), p = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const x0 = r.x + Math.floor(x * r.w / w), x1 = Math.max(x0 + 1, r.x + Math.floor((x + 1) * r.w / w)), y0 = r.y + Math.floor(y * r.h / h), y1 = Math.max(y0 + 1, r.y + Math.floor((y + 1) * r.h / h));
    let a = 0, n = 0; const c = [0, 0, 0], u = [0, 0, 0];
    for (let yy = y0; yy < y1; yy++) for (let xx = x0; xx < x1; xx++) { const o = (yy * im.W + xx) * 4, q = im.p[o + 3]; a += q; n++; for (let i = 0; i < 3; i++) { c[i] += im.p[o + i] * q; u[i] += im.p[o + i]; } }
    const o = (y * w + x) * 4; for (let i = 0; i < 3; i++) p[o + i] = a ? c[i] / a : u[i] / n; p[o + 3] = a / n;
  }
  return { W: w, H: h, p };
}
module.exports = { readPng, writePng, cut };
