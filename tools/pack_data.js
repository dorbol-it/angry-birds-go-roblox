// Pack a track's .luau files into one binary Studio model (.rbxm): node pack_data.js <track folder> <name>
// Output: Folder "<name>_data" with one ModuleScript per file. (Roblox's Assets API does not take the XML form, .rbxmx.)
const fs = require('fs'), path = require('path'), [, , dir, name] = process.argv;
// a data file that is too long for one script: every line of the track (spline) moves into a module of its own
{ const f = path.join(dir, name + '_data.luau'); let t = fs.existsSync(f) ? fs.readFileSync(f, 'utf8') : ''; if (t.length > 199999) {
  for (const m of [...t.matchAll(/\n\t\["(\w+)"\] = (\{[^\n]*\n[\s\S]*?\n\t\}),/g)]) { fs.writeFileSync(path.join(dir, `${name}_spline_${m[1]}.luau`), 'return ' + m[2] + '\n'); t = t.replace(m[0], ''); }
  t = t.replace(/return T\s*$/, 'for _, m in script.Parent:GetChildren() do\n\tlocal n = string.match(m.Name, "^spline_(.+)$")\n\tif n then T.Splines[n] = require(m) end\nend\nreturn T\n'); fs.writeFileSync(f, t); } }
const mods = fs.readdirSync(dir).filter(f => f.startsWith(name + '_') && f.endsWith('.luau')).sort().map(f => { const src = fs.readFileSync(path.join(dir, f)); if (src.length > 199999) throw Error(f + ' is too long for a script: ' + src.length); return { name: f.slice(name.length + 1, -5), src }; });
const i32 = v => { const b = Buffer.alloc(4); b.writeInt32LE(v); return b; }, str = s => { const b = Buffer.from(s); return Buffer.concat([i32(b.length), b]); };
// referents: delta coded, zigzag, big endian, bytes interleaved
const refs = a => { const o = Buffer.alloc(a.length * 4); let p = 0; a.forEach((v, i) => { const d = v - p; p = v; const z = ((d << 1) ^ (d >> 31)) >>> 0; for (let k = 0; k < 4; k++) o[k * a.length + i] = z >>> (24 - 8 * k) & 255; }); return o; };
const chunk = (n, d) => Buffer.concat([Buffer.from(n.padEnd(4, '\0'), 'latin1'), i32(0), i32(d.length), i32(0), d]);
const inst = (t, cls, r) => chunk('INST', Buffer.concat([i32(t), str(cls), Buffer.from([0]), i32(r.length), refs(r)]));
const prop = (t, p, vals) => chunk('PROP', Buffer.concat([i32(t), str(p), Buffer.from([1]), ...vals.map(str)]));
const ids = mods.map((_, i) => i + 1), all = [0, ...ids];
const out = path.join(dir, name + '_data.rbxm');
fs.writeFileSync(out, Buffer.concat([Buffer.from('<roblox!\x89\xff\r\n\x1a\n\0\0', 'latin1'), i32(2), i32(all.length), Buffer.alloc(8),
  inst(0, 'Folder', [0]), inst(1, 'ModuleScript', ids), prop(0, 'Name', [name + '_data']), prop(1, 'Name', mods.map(m => m.name)), prop(1, 'Source', mods.map(m => m.src)),
  chunk('PRNT', Buffer.concat([Buffer.from([0]), i32(all.length), refs(all), refs(all.map(i => i ? 0 : -1))])), chunk('END', Buffer.from('</roblox>'))]));
console.log(out, fs.statSync(out).size, mods.map(m => m.name).join(' '));
