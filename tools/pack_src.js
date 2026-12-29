// Pack a source folder into one binary Studio model (.rbxm): node tools/pack_src.js <folder> <out.rbxm>
// Folders become Folders, X.luau a ModuleScript, X.client.luau a LocalScript, X.server.luau a Script.
const fs = require('fs'), path = require('path'), [, , dir, out] = process.argv;
const nodes = []; // {cls, name, parent, src}
(function walk(d, parent) {
  const me = nodes.push({ cls: 'Folder', name: path.basename(d), parent }) - 1;
  for (const e of fs.readdirSync(d, { withFileTypes: true }).sort((a, b) => a.name < b.name ? -1 : 1)) {
    const p = path.join(d, e.name);
    if (e.isDirectory()) { walk(p, me); continue; }
    const m = e.name.match(/^(.+?)(\.client|\.server)?\.luau$/); if (!m) continue;
    const src = fs.readFileSync(p); if (src.length > 199999) throw Error(p + ' is too long for a script');
    nodes.push({ cls: m[2] === '.client' ? 'LocalScript' : m[2] === '.server' ? 'Script' : 'ModuleScript', name: m[1], parent: me, src });
  }
})(path.resolve(dir), -1);
const i32 = v => { const b = Buffer.alloc(4); b.writeInt32LE(v); return b; }, str = s => { const b = Buffer.from(s); return Buffer.concat([i32(b.length), b]); };
const refs = a => { const o = Buffer.alloc(a.length * 4); let p = 0; a.forEach((v, i) => { const d = v - p; p = v; const z = ((d << 1) ^ (d >> 31)) >>> 0; for (let k = 0; k < 4; k++) o[k * a.length + i] = z >>> (24 - 8 * k) & 255; }); return o; };
const chunk = (n, d) => Buffer.concat([Buffer.from(n.padEnd(4, '\0'), 'latin1'), i32(0), i32(d.length), i32(0), d]);
const classes = [...new Set(nodes.map(n => n.cls))], ins = [], props = [];
classes.forEach((c, t) => {
  const ids = nodes.map((n, i) => n.cls === c ? i : -1).filter(i => i >= 0);
  ins.push(chunk('INST', Buffer.concat([i32(t), str(c), Buffer.from([0]), i32(ids.length), refs(ids)])));
  const prop = (p, v) => props.push(chunk('PROP', Buffer.concat([i32(t), str(p), Buffer.from([1]), ...v.map(str)])));
  prop('Name', ids.map(i => nodes[i].name)); if (c !== 'Folder') prop('Source', ids.map(i => nodes[i].src));
});
const all = nodes.map((_, i) => i);
fs.writeFileSync(out, Buffer.concat([Buffer.from('<roblox!\x89\xff\r\n\x1a\n\0\0', 'latin1'), i32(classes.length), i32(nodes.length), Buffer.alloc(8), ...ins, ...props,
  chunk('PRNT', Buffer.concat([Buffer.from([0]), i32(all.length), refs(all), refs(nodes.map(n => n.parent))])), chunk('END', Buffer.from('</roblox>'))]));
console.log(out, fs.statSync(out).size, nodes.map(n => n.name).join(' '));
