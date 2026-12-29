// Mirror one or more "data" roots into an output folder, expanding every KPX archive into <dir>/<archive name>/.
// Later roots win when the same path occurs twice. usage: node unpackall.js <out> <root> [<root2> ...]
const fs = require('fs'), path = require('path'), { parse, read, walk } = require('./kpx.js');
const [, , out, ...roots] = process.argv; let files = 0, paks = 0, bytes = 0, over = 0; const made = new Set(), written = new Set();
const put = (rel, b) => {
  if (/(^|\/)\.\.(\/|$)|^\/|:/.test(rel)) throw Error('unsafe name ' + rel);
  const t = path.join(out, rel), dir = path.dirname(t); if (!made.has(dir)) { fs.mkdirSync(dir, { recursive: true }); made.add(dir); }
  if (written.has(rel.toLowerCase())) over++; written.add(rel.toLowerCase()); fs.writeFileSync(t, b); files++; bytes += b.length;
};
for (const r of roots) for (const p of walk(r)) {
  const d = fs.readFileSync(p), rel = path.relative(r, p).replace(/\\/g, '/');
  if (d.toString('latin1', 1, 4) === 'KPX' && (d[0] === 1 || d[0] === 2)) { paks++; const base = rel.replace(/\.pak$/, ''); for (const e of parse(d)) put(base + '/' + e.name, read(d, e)); } else put(rel, d);
}
console.log(`${out}: ${paks} archives, ${files} files, ${(bytes / 1048576).toFixed(0)} MB, ${over} overwritten`);
