// Joins the short sounds of 1.8.7 into a few long ones (Roblox gives an unverified account 100 free sound uploads a month): node tools/sound_sheets.js
// Same rate and channels per sheet, nothing is changed in the samples, 0.25 s of silence between two sounds. Writes roblox/sound/sheet<n>.wav, copies the music (mp3)
// and writes roblox/sound/places.json: file -> [sheet, start, end] in seconds.
const fs = require('fs'), path = require('path'), ROOT = path.join(__dirname, '..'), A = ROOT + '/extracted/187/audio', OUT = ROOT + '/roblox/sound';
fs.mkdirSync(OUT, { recursive: true });
const all = []; (function walk(d) { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = d + '/' + e.name; e.isDirectory() ? walk(p) : all.push(p); } })(A);
const key = p => p.slice(A.length + 1).toLowerCase().replace(/\.\w+$/, ''), G = {}, wavs = new Set();
for (const p of all.filter(p => /\.wav$/i.test(p)).sort()) {
	const b = fs.readFileSync(p); let o = 12, f, data;
	while (o + 8 <= b.length) { const id = b.toString('latin1', o, o + 4), n = b.readUInt32LE(o + 4); if (id === 'fmt ') f = [b.readUInt32LE(o + 12), b.readUInt16LE(o + 10)]; if (id === 'data') data = b.subarray(o + 8, Math.min(o + 8 + n, b.length)); o += 8 + n + (n & 1); }
	wavs.add(key(p)); (G[f.join('/')] = G[f.join('/')] || []).push([key(p), data.subarray(0, data.length - data.length % (2 * f[1]))]);
}
const places = {}; let n = 0;
for (const g in G) {
	const [rate, ch] = g.split('/').map(Number), bps = rate * ch * 2; let cur = [], len = 0;
	const flush = () => { if (!cur.length) return; n++; const h = Buffer.alloc(44); h.write('RIFF', 0); h.writeUInt32LE(36 + len, 4); h.write('WAVEfmt ', 8); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(ch, 22); h.writeUInt32LE(rate, 24); h.writeUInt32LE(bps, 28); h.writeUInt16LE(ch * 2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(len, 40); fs.writeFileSync(`${OUT}/sheet${n}.wav`, Buffer.concat([h, ...cur])); console.log(`sheet${n}.wav`, g, (len / bps).toFixed(1) + ' s', (len / 1048576).toFixed(1) + ' MB'); cur = []; len = 0; };
	for (const [k, d] of G[g]) { const gap = Buffer.alloc(Math.round(rate * 0.25) * ch * 2); if (len + d.length + gap.length > 18.5 * 1048576 || (len + d.length) / bps > 400) flush(); places[k] = [`sheet${n + 1}`, +(len / bps).toFixed(5), +((len + d.length) / bps).toFixed(5)]; cur.push(d, gap); len += d.length + gap.length; }
	flush();
}
for (const p of all.filter(p => /\.mp3$/i.test(p) && !wavs.has(key(p)))) { const b = path.basename(p).toLowerCase(); fs.copyFileSync(p, OUT + '/' + b); places[key(p)] = [b.replace('.mp3', '')]; }
fs.writeFileSync(OUT + '/places.json', JSON.stringify(places)); console.log(Object.keys(places).length, 'sounds');
