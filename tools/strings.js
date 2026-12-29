// The texts of 1.8.7 by name: node tools/strings.js [regex]. As a module: {NAME: text}. (converted/187/strings_en.txt drifts because some texts have line breaks.)
const d = require('fs').readFileSync(__dirname + '/../extracted/187/localisation/locdb.xlc'), n = d.readUInt32LE(0x10), langs = d.readUInt32LE(0xc);
const list = []; for (let i = 0; i < langs; i++) list.push([d.readUInt32LE(0x18 + 8 * i), d.readUInt32LE(0x1c + 8 * i)]); // size, language
const read = p => { const out = []; for (let i = 0; i < n; i++) { let q = p; while (d.readUInt16LE(q)) q += 2; out.push(d.toString('utf16le', p, q)); p = q + 2; } return [out, p]; };
let [names, p] = read(0x18 + 8 * langs);
const start = d.length - list.reduce((s, l) => s + l[0], 0); let at = start, en;
for (const [size, id] of list) { if (id === 0) en = at; at += size; }
const texts = read(en)[0], map = {}; names.forEach((k, i) => { map[k] = texts[i]; });
module.exports = { map, names, texts };
if (require.main === module) { if (process.argv[2]) { const r = new RegExp(process.argv[2], 'i'); for (const k of names) if (r.test(k) || r.test(map[k])) console.log(k, '=', JSON.stringify(map[k])); } else console.log(p, start, en, names.length); }
