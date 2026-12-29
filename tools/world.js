// The parts of the game that menus read (karts, prices, events, player), built by the original code from the original files. Used by layout.js.
const m = require('./armrun.js'), fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '../extracted/187'), files = new Map(), byName = new Map(), all = [];
(function walk(d) { for (const f of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, f.name); if (f.isDirectory()) walk(p); else if (/\.(xml|dat|bin|txt|csv)$/.test(f.name)) { all.push(p); files.set(path.relative(ROOT, p).replace(/\\/g, '/').toLowerCase(), p); const b = f.name.toLowerCase(); if (!byName.has(b)) byName.set(b, p); } } })(ROOT);
const wanted = []; const find = n => { n = n.replace(/\\/g, '/').replace(/^.*:/, '').replace(/^\.?\//, '').toLowerCase(); return files.get(n) || byName.get(path.basename(n)); };
const js = (name, fn) => { m.E['js ' + name] = fn; m.imports.push('js ' + name); return 0xF0000000 + (m.imports.length - 1) * 4; };
// a file object: [vtable, data, size, position]
const vt = m.alloc(0x80), other = n => js('file+' + n.toString(16), () => { m.log.unknown.set('file+' + n.toString(16), 1); return 0; }); for (let i = 0; i < 0x80; i += 4) m.w32(vt + i, other(i));
const info = m.alloc(64);
m.w32(vt + 8, js('read', (f, buf, lo) => { const pos = m.r32(f + 12), n = Math.min(lo, m.r32(f + 8) - pos); m.m8.copyWithin(buf, m.r32(f + 4) + pos, m.r32(f + 4) + pos + n); m.w32(f + 12, pos + n); return ['p', n, 0]; }));
m.w32(vt + 0x14, js('seek', (f, b, lo) => { m.w32(f + 12, lo); return ['p', lo, 0]; })); m.w32(vt + 0x18, js('info', f => { m.w32(info, m.r32(f + 8)); m.w32(info + 4, 0); return info; })); m.w32(vt + 0x20, js('valid', () => 1));
const open = name => { const p = find(name); if (!p) { wanted.push(name); return 0; } const d = fs.readFileSync(p), a = m.alloc(d.length + 8); m.m8.set(d, a); const f = m.alloc(16); m.w32(f, vt); m.w32(f + 4, a); m.w32(f + 8, d.length); m.w32(f + 12, 0); return f; };
// a file system per archive number; only the kart types are listed by number
const LIST = { 26: all.filter(p => /karttype/i.test(path.basename(p))).map(p => path.basename(p)) };
const fvt = m.alloc(0x80); for (let i = 0; i < 0x80; i += 4) m.w32(fvt + i, js('fs+' + i.toString(16), () => { m.log.unknown.set('fs+' + i.toString(16), 1); return 0; }));
m.w32(fvt + 0x10, js('open', (s, n) => open(m.str(n)))); m.w32(fvt + 0x48, js('exists', (s, n) => find(m.str(n)) ? 1 : 0));
const pak = {}; m.hook('_Z20UtilGetPakFilesystemi', i => { if (!pak[i]) { pak[i] = m.alloc(16); m.w32(pak[i], fvt); m.w32(pak[i] + 4, i); } return pak[i]; });
m.hook('_ZN18CXGSFileSystem_PAK11GetNumFilesEv', s => (LIST[m.r32(s + 4)] || []).length); m.hook('_ZN18CXGSFileSystem_PAK20GetFileNameFromIndexEi', (s, i) => m.mkstr(LIST[m.r32(s + 4)][i]));
m.hook('_ZN14CXGSFileSystem5fopenEPKcj13EXGSMemHeapID', n => open(m.str(n)));
m.hook('_Z13UtilPakOpenedi', () => 1); m.hook('_Z11UtilOpenPakiPKcbPc13EXGSMemHeapID', () => 1);
m.call('_Z27XGSXMLObfuscator_Initializev'); // the table the XML files are written with
const zero = n => { const p = m.alloc(n); m.m8.fill(0, p, p + n); return p; };
const app = zero(0x1000), game = zero(0x4000), G = {};
m.w32(m.syms.g_pApplication, app); m.w32(app + 0xc, game); m.w32(app + 0x20, zero(64));
const make = (cls, size, ...a) => { const p = zero(size); m.call(Object.keys(m.syms).find(n => n.startsWith('_ZN' + cls.length + cls + 'C1E')), p, ...a); return p; };
function build() {
  const put = (k, o, p) => { G[k] = p; m.w32(game + o, p); };
  put('chars', 0x34, make('CCharacterManager', 0x7258)); m.call('_ZN17CCharacterManager10InitialiseEv', G.chars);
  put('meta', 0x28, make('CMetagameManager', 0xde10)); put('events', 0x30, make('CEventDefinitionManager', 1424)); m.call('_ZN23CEventDefinitionManager32LoadEpisodeConfigurationDatabaseEv', G.events);
  put('player', 0x58, make('CPlayerInfo', 0xb820)); m.call('_ZN11CPlayerInfo11SetDefaultsEv', G.player);
  for (const k of ['RED1', 'PNK1']) m.call('_ZN11CPlayerInfo10UnlockKartE8UNameTag11ETypeOfGainPKcfS3_S3_S3_', G.player, tag(k), 1, 0, 0, 0, 0, 0);
  m.call('_ZN11CPlayerInfo14SetCurrentKartE8UNameTagb', G.player, tag('RED1'), 0);
  for (const o of [0x3f8, 0x3fc, 0x400, 0x42c, 0x430]) m.w32(game + o, 0); // Seedway, first track, first event
  { const ds = m.r32(G.events + 0x588), n = m.r32(G.events + 0x584); for (let e = 0; e < Math.min(n, 5); e++) { const t = m.r32(ds + 156 * e); for (let i = 0; i < m.r32(ds + 156 * e + 4); i++) for (let k = 0; k < m.r32(t + 20 * i + 8); k++) m.w32(m.r32(t + 20 * i + 16) + 352 * k + 0x40, [4, 6, 7, 5, 11, 8, 9, 14][k]); } } // the mode is read with the event itself
  return G;
}
const tag = t => m.call('_Z11MakeNameTagPKc', m.mkstr(t));
m.hook('_ZN13CDebugManager11GetDebugIntE17EDebugSetting_Int', i => i === 13 ? 5 : 'run'); // most cupcakes
module.exports = { tag, app, game, G, build, make, find, wanted, open, zero, LIST };
