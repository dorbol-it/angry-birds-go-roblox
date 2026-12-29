// Read an original sprite atlas (.atlas): node tools/atlas.js <file.atlas> <page png> [name regex]
// As a module: atlas(file, w, h) -> [{name, page, x, y, w, h}] in pixels of the page.
const fs = require('fs');
const pngSize = f => { const d = fs.readFileSync(f); return [d.readUInt32BE(16), d.readUInt32BE(20)]; };
function atlas(file, W, H) {
  const d = fs.readFileSync(file), n = d.readUInt32LE(12), out = []; let p = 0x34 + 40 * n; const len = d.readUInt32LE(p);
  const names = d.toString('latin1', p + 4, p + 4 + len).split('\0');
  for (let i = 0; i < n; i++) { const o = 0x34 + 40 * i, f = k => d.readFloatLE(o + 8 + 4 * k); out.push({ name: names[i], page: d.readUInt32LE(o + 4), x: Math.round(f(0) * W), y: Math.round(f(1) * H), w: Math.round(f(2) * W), h: Math.round(f(3) * H) }); }
  return out;
}
module.exports = { atlas, pngSize };
if (require.main === module) { const [W, H] = pngSize(process.argv[3]), re = new RegExp(process.argv[4] || '', 'i'); console.log(W, H); for (const s of atlas(process.argv[2], W, H)) if (re.test(s.name)) console.log(s.name, s.page, s.x, s.y, s.w, s.h); }
