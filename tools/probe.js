// Quick look at an unknown file: header, entropy per region, known magics, repeated 16-byte blocks.
const fs = require('fs');
const f = process.argv[2];
const d = fs.readFileSync(f);
const hex = (o, n) => {
  for (let i = o; i < Math.min(o + n, d.length); i += 16) {
    const b = d.subarray(i, Math.min(i + 16, d.length));
    console.log(i.toString(16).padStart(9, '0'), b.toString('hex').replace(/(..)/g, '$1 ').padEnd(48), [...b].map(c => c > 31 && c < 127 ? String.fromCharCode(c) : '.').join(''));
  }
};
const ent = b => {
  const c = new Uint32Array(256); for (const x of b) c[x]++;
  let e = 0; for (const x of c) if (x) { const p = x / b.length; e -= p * Math.log2(p); } return e;
};
console.log('size', d.length, 'mod16', d.length % 16, 'mod512', d.length % 512);
console.log('--- head'); hex(0, 256);
console.log('--- 0x200'); hex(512, 64);
console.log('--- tail'); hex(Math.max(0, d.length - 128), 128);
const N = 24, step = Math.floor(d.length / N);
console.log('--- entropy of 64K at', N, 'points');
console.log(Array.from({ length: N }, (_, i) => ent(d.subarray(i * step, i * step + 65536)).toFixed(3)).join(' '));
console.log('--- magics (count, first offsets)');
const m = { KPX1: Buffer.from('014b5058', 'hex'), KPX2: Buffer.from('024b5058', 'hex'), STME: Buffer.from('STME'), XGST: Buffer.from('XGST'), XGSM: Buffer.from('XGSM'), XOX: Buffer.from('XOX'), PK: Buffer.from('504b0304', 'hex'), ustar: Buffer.from('ustar'), gzip: Buffer.from('1f8b08', 'hex'), sqlite: Buffer.from('SQLite format'), ANDROID: Buffer.from('ANDROID BACKUP'), pak: Buffer.from('.pak'), stm: Buffer.from('.stm'), files: Buffer.from('files/'), rovio: Buffer.from('com.rovio') };
for (const [k, b] of Object.entries(m)) {
  let n = 0, at = -1; const o = [];
  while ((at = d.indexOf(b, at + 1)) >= 0) { n++; if (o.length < 6) o.push('0x' + at.toString(16)); }
  console.log(k.padEnd(8), n, o.join(' '));
}
const seen = new Map(); let rep = 0;
for (let i = 0; i + 16 <= Math.min(d.length, 32 << 20); i += 16) { const k = d.toString('latin1', i, i + 16); const v = (seen.get(k) || 0) + 1; seen.set(k, v); if (v > 1) rep++; }
console.log('repeated aligned 16-byte blocks in first 32MB:', rep);
console.log([...seen].filter(x => x[1] > 3).sort((a, b) => b[1] - a[1]).slice(0, 6).map(([k, v]) => v + 'x ' + Buffer.from(k, 'latin1').toString('hex')).join('\n'));
