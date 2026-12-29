// Several dumps in one file ("=== name" before each), drawn side by side: node tools/guishots.js <dump.txt> <out.png> [columns] [scale] [only these names, comma separated]
const fs = require('fs'), { execFile } = require('child_process'), { readPng, writePng } = require('./png.js'), os = require('os');
const parts = fs.readFileSync(process.argv[2], 'utf8').replace(/\r/g, '').split(/^=== /m).slice(1).map(p => { const i = p.indexOf('\n'); return [p.slice(0, i).trim(), p.slice(i + 1)]; }).filter(p => !process.argv[6] || process.argv[6].split(',').includes(p[0]));
const cols = +process.argv[4] || 2, k = +process.argv[5] || 1, T = os.tmpdir() + '/abg_shot_';
Promise.all(parts.map(([n, t], i) => new Promise(r => { fs.writeFileSync(T + i + '.txt', t); execFile('node', [__dirname + '/guishot.js', T + i + '.txt', T + i + '.png'], (e, o, x) => { if (e) console.log(n, x.split('\n')[4]); r(); }); }))).then(() => {
  const im = parts.map((_, i) => { try { return readPng(T + i + '.png'); } catch (e) { return null; } }), a = im.find(x => x), w = Math.round(a.W * k), h = Math.round(a.H * k), rows = Math.ceil(parts.length / cols), W = cols * (w + 4), H = rows * (h + 4), p = Buffer.alloc(W * H * 4, 255);
  im.forEach((m, i) => { if (!m) return; const ox = i % cols * (w + 4), oy = Math.floor(i / cols) * (h + 4); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) for (let c = 0; c < 3; c++) p[((oy + y) * W + ox + x) * 4 + c] = m.p[(Math.floor(y / k) * m.W + Math.floor(x / k)) * 4 + c]; });
  writePng(process.argv[3], { W, H, p }); console.log(parts.map(q => q[0]).join(', '), W, H, fs.readFileSync(process.argv[2], 'utf8').split('\n').filter(l => /^ERR/.test(l)).join('\n'));
});
