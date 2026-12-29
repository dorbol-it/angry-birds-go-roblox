// Runs the layout code of a 1.8.7 screen and lists every picture and text it draws: node tools/layout.js <case> [width] [height]   (cases: tools/layout_cases.js)
const m = require('./armrun.js'), fs = require('fs'), path = require('path'), { atlas } = require('./atlas.js'), { map } = require('./strings.js');
const png = f => { const d = fs.readFileSync(f); return [d.readUInt32BE(16), d.readUInt32BE(20)]; };
// ---- pictures: sizes from the original sheets
const pics = {}, SC = __dirname + '/../extracted/187/screens/', TX = __dirname + '/../converted/187/tex/screens/';
for (const f of fs.readdirSync(SC).filter(f => /\.atlas$/.test(f))) { const pages = fs.readdirSync(TX).filter(x => x.startsWith(f.slice(0, -6) + '_1_of')); if (!pages.length) continue; const [W, H] = png(TX + pages[0]); for (const s of atlas(SC + f, W, H)) { const k = s.name.toLowerCase(); if (!pics[k]) pics[k] = { w: s.w, h: s.h, file: f }; } }
const ids = [], idOf = {}; const missing = new Set();
const tex = p => { const n = m.str(p).toLowerCase(); if (!(n in idOf)) { idOf[n] = ids.length; ids.push(n); if (!pics[n]) missing.add(n); } return idOf[n]; };
m.hook('_ZN20CTextureAtlasManager25GetTextureDescriptorIndexEPKc', (a, n) => tex(n));
m.hook('_ZNK20CTextureAtlasManager8GetWidthEj', (a, i) => m.f2u((pics[ids[i]] || { w: 100 }).w)); m.hook('_ZNK20CTextureAtlasManager9GetHeightEj', (a, i) => m.f2u((pics[ids[i]] || { h: 100 }).h));
m.hook('_ZNK20CTextureAtlasManager8GetAtlasEj', () => 0); m.hook('_ZN20CTextureAtlasManager34GetTextureDescriptorIndexForRenderEj', (a, i) => i);
// ---- text
const wstr = a => { let s = ''; for (; a > 0x100000 && m.r16(a); a += 2) s += String.fromCharCode(m.r16(a)); return s; };
const wcopy = (p, s) => { for (let i = 0; i <= s.length; i++) { const c = s.charCodeAt(i) || 0; m.w8(p + 2 * i, c); m.w8(p + 2 * i + 1, c >> 8); } return p; }, mkw = s => wcopy(m.alloc(2 * s.length + 2), s);
const T = k => mkw(k in map ? map[k] : '?' + k), byText = {}; for (const k in map) byText[map[k]] ||= k;
const names = Object.keys(map);
m.hook('_ZN4CLoc6StringEPKc', p => T(m.str(p))); m.hook('_ZN4CLoc8StringIDEPKc', p => { const i = names.indexOf(m.str(p)); return i; }); m.hook('_ZN4CLoc10StringByIDEi', i => names[i] ? T(names[i]) : 0);
m.hook('_ZN4CLoc21StringWithExpressionsEPKcPwjPKwz', (n, out) => { let s = map[m.str(n)] ?? '?' + m.str(n); for (let i = 3; m.arg(i); i += 2) s = s.split(wstr(m.arg(i))).join(wstr(m.arg(i + 1))); wcopy(out, s); return out; });
m.hook('_ZN4CLoc11FormatScoreEiPwi', (v, out) => { wcopy(out, String(v | 0).replace(/\B(?=(\d{3})+$)/g, ',')); }); m.hook('_ZN4CLoc11GetLanguageEv', () => 0);
m.hook('_Z7xstrlenPKw', p => wstr(p).length); m.hook('_Z7xstrcpyPwPKw', (p, q) => wcopy(p, wstr(q))); m.hook('_Z8xstrlcpyPwPKwj', (p, q, n) => { wcopy(p, wstr(q).slice(0, n - 1)); return 0; });
m.hook('_Z8xsprintfPwPKwz', p => { const s = fmtw(wstr(m.R[1]), 2); wcopy(p, s); return s.length; }); m.hook('_Z9xsnprintfPwjPKwz', p => { const s = fmtw(wstr(m.R[2]), 3); wcopy(p, s); return s.length; });
function fmtw(f, i) { return f.replace(/%([0-9.]*)l*([dusSxcf%])/g, (x, w, c) => c === '%' ? '%' : c === 'd' ? String(m.arg(i++) | 0).padStart(+w.replace('.', '') || 0, w[0] === '0' || w[0] === '.' ? '0' : ' ') : c === 'u' ? String(m.arg(i++)) : c === 'c' ? String.fromCharCode(m.arg(i++)) : c === 'f' ? (i += i & 1, i += 2, '0') : wstr(m.arg(i++))); }
const FN = ['bold_ab', 'regular_ab', 'opensans_regular'].map(n => { const f = fs.readFileSync(__dirname + '/../extracted/187/localisation/' + n + '_sdf_32.fnt'), g = {}; let line = 0; for (let i = 0; i < f.readUInt32LE(8); i++) { const o = 0x14 + 16 * i; g[f.readUInt16LE(o + 2)] = f.readUInt16LE(o + 8); line = Math.max(line, f.readUInt16LE(o + 10)); } return { g, line }; });
const FILE = [0, 1, 1, 0, 1, 2, 2, 2, 1]; let font = 0, scale = 1;
const width = (s, f) => [...s].reduce((a, c) => a + (f.g[c.charCodeAt(0)] ?? 20) + 1, 0);
function dims(s, wrap) { const f = FN[FILE[font] || 0], L = []; for (const para of s.split('\n')) { if (wrap > 0) { let cur = ''; for (const w of para.split(' ')) { const t = cur ? cur + ' ' + w : w; if (cur && width(t, f) * scale > wrap) { L.push(cur); cur = w; } else cur = t; } L.push(cur); } else L.push(para); } return [Math.max(0, ...L.map(x => width(x, f))) * scale, L.length * f.line * scale, L]; }
const put2 = (o, d) => { m.wf(o, d[0]); m.wf(o + 4, d[1]); return o; };
m.hook('_ZN12CFontManager14SetFont_StaticEt', f => { font = f; }); m.hook('_ZN12CFontManager15SetScale_StaticEff', a => { scale = m.u2f(a); }); m.hook('_ZN12CFontManager7SetFontEt', (t, f) => { font = f; }); m.hook('_ZN12CFontManager8SetScaleEff', (t, a) => { scale = m.u2f(a); }); m.hook('_ZN12CFontManager14GetFont_StaticEv', () => font);
m.hook('_ZN12CFontManager15GetScale_StaticEPf', p => { m.wf(p, scale); m.wf(p + 4, scale); });
m.hook('_Z32XGSFont_GetUnicodeTextDimensionsPKw', (o, s) => put2(o, dims(wstr(s), 0))); m.hook('_Z36XGSFont_GetUnicodeTextDimensionsWrap13EFontWrapTypefPKw', (o, t, w, s) => put2(o, dims(wstr(s), m.u2f(w))));
m.hook('_ZN12CFontManager18CalcTextDimensionsEPKwNS_5EFontEfbi13EFontWrapType', (o, s, f, k) => { font = f; scale = m.u2f(k); return put2(o, dims(s ? wstr(s) : '', m.arg(4) ? m.arg(5) | 0 : 0)); });
m.hook('_ZN12CFontManager17GetCharacterWidthEw', (t, c) => m.f2u(((FN[FILE[font] || 0].g[c]) ?? 20) * scale)); m.hook('_ZN12CFontManager24GetCharacterWidth_StaticEw', c => m.f2u(((FN[FILE[font] || 0].g[c]) ?? 20) * scale));
m.hook('_ZNK12CFontManager25GetTexelHeightFudgeFactorEv', () => m.f2u(1)); m.hook(/^_Z1[5-9]XGSFont_|^_Z2\dXGSFont_|^_Z3[01]XGSFont_/, () => 0);
// ---- what is not needed
m.hook(/^_Z(19MakeMatrix32Inverse|18XGS2D_GetMatLibMtl|\d+XGS2D_|\d+XGSGraphics)/, () => 0); m.hook(/XGSMutex|CXGSModelManager|CXGSParticleEffectManager|^_ZN?K?\d+CXGS(Texture|Sound|Model|Job|Analytics)|CSoundController|CAnalytics|CXGSMatLib|CXGSJob|CXGSScheduler|CKartManager14Load|CXGSCamera|CNebula|CXGSAnalytics/, () => 0);
m.hook('_ZNK4CApp14GetAppRunLevelEv', () => 10); m.hook(/IsEnvironmentModelLoadedEv$|IsAtlasLoaded|IsScreenAtlasListLoadedEv$/, () => 1);
// ---- the display
function display(W, H) { m.call('_ZN14CLayoutManager10InitialiseEv'); const cm = 6.2; m.call('_ZN14CLayoutManager10SetDisplayEPKciiff', m.mkstr('x'), W, H, { f: cm * W / H }, { f: cm }); }
// ---- drawing
const out = []; // every element that asked to be drawn; larger z lies behind, a higher layer in front
const rf = (p, o) => m.rf(p + o), vf = (p, slot, ...a) => { const fn = m.r32(m.r32(p) + slot); return fn > 0x1000000 ? m.call(fn, p, ...a) : 0; }, v2 = (p, slot) => { const o = m.alloc(16), fn = m.r32(m.r32(p) + slot); if (fn > 0x1000000) m.call(fn, o, p); return [m.rf(o), m.rf(o + 4)]; }, vF = (p, slot, ...a) => m.u2f(vf(p, slot, ...a));
const cls = p => { const n = m.nameAt.get(m.r32(p) - 8) || ''; return n.replace(/^_ZTV\d+/, ''); };
function show(p) {
  const e = { p, cls: cls(p), type: m.r32(p + 4) }; [e.x, e.y] = v2(p, 0x70); e.base = v2(p, 0x6c); const l = vF(p, 0x88, 0), r = vF(p, 0x8c, 0), t = vF(p, 0x80, 0), q = vF(p, 0x84, 0);
  Object.assign(e, { w: Math.abs(r - l), h: Math.abs(q - t), z: vF(p, 0x9c), a: vF(p, 0x98), rot: vF(p, 0x7c) });
  if (m.r8(p + 0x4c)) e.clip = [0xc4, 0xc8, 0xcc, 0xd0].map(o => vF(p, o));
  if (e.cls === 'CSprite') {
    if (e.type === 1) e.pic = ids[m.r32(p + 0x60)]; if (e.type === 2 || e.type === 3) { e.text = wstr(m.r32(p + 0x148)); e.font = m.r32(p + 0x108); e.align = m.r32(p + 0x10c); e.scale = rf(p, 0x3c) * rf(p, 0x40) * (e.type === 3 ? rf(p, 0x12c) * rf(p, 0x134) : 1); if (e.type === 3) { e.w = rf(p, 0x120); e.h = rf(p, 0x124); } else if (m.r8(p + 0x111)) e.wrap = m.r32(p + 0x114); }
    e.sx = rf(p, 0x88) * (m.r8(p + 0xc1) ? -1 : 1); e.sy = rf(p, 0x8c) * (m.r8(p + 0xc0) ? -1 : 1); /* c1: mirrored left to right */ e.colour = m.r32(p + 0x7c).toString(16);
  } else {
    e.colour = m.r32(p + 0x60).toString(16); if (e.cls === 'CABKUISprite' && e.type === 9) { e.pic = ids[m.r32(p + 0x5c)]; e.sx = m.r8(p + 0x6d) ? -1 : 1; e.sy = m.r8(p + 0x6c) ? -1 : 1; }
    if (e.cls === 'CABKUITextBox') { e.text = wstr(m.r32(p + 0x90)); e.font = m.r32(p + 0x6c); e.align = m.r32(p + 0x70); e.valign = m.r32(p + 0x8c); e.scale = rf(p, 0x3c) * rf(p, 0x40) * rf(p, 0x84) * rf(p, 0x88); e.colour = m.r32(p + 0x5c).toString(16); }
  }
  return e;
}
m.hook('_ZN13CABKUIElement6RenderE10EFEDisplayi', (p, d, layer) => { if (!vf(p, 0x64, d) && !module.exports.hidden) return 0; const e = show(p); e.layer = (layer | 0) + (m.r32(p + 0x50) | 0); out.push(e); return 0; });
// every element that was ever made (ALL=1): for screens that do not draw everything at once
const made = new Set(); for (const k of ['_ZN7CSpriteC1Ev', '_ZN12CABKUISpriteC1Ev', '_ZN13CABKUIElement5ResetEv', '_ZN13CABKUITextBox5ResetEv', '_ZN12CABKUISprite5ResetEv', '_ZN7CSprite5ResetEv']) m.hook(k, p => { made.add(p); return 'run'; });
const everything = () => [...made].filter(p => m.r32(p + 4) && /CSprite|ABKUI/.test(cls(p))).map(p => { const e = show(p); e.layer = m.r32(p + 0x50) | 0; e.off = !m.r8(p + 8) || !m.r8(p + 9); return e; }).filter(e => e.pic || e.text || e.cls === 'CABKUIQuad');
const sorted = () => out.map((e, i) => [e, i]).sort((a, b) => a[0].layer - b[0].layer || b[0].z - a[0].z || a[1] - b[1]).map(x => x[0]);
const N1 = x => (Math.round(x * 10) / 10).toString();
const fmtE = e => `${e.base && (Math.abs(e.base[0] - e.x) > 0.5 || Math.abs(e.base[1] - e.y) > 0.5) ? '{' + e.base.map(N1) + '} ' : ''}${e.layer}/${(e.z || 0).toFixed(3)} ${N1(e.x)},${N1(e.y)} ${N1(e.w)}x${N1(e.h)} ${e.pic ? path.basename(e.pic, '.png') + (/common|hud/.test(e.pic) ? '' : '  [' + path.dirname(e.pic) + ']') : e.text !== undefined ? JSON.stringify(byText[e.text] ? byText[e.text] + ': ' + e.text : e.text) + (e.font !== undefined ? ` font ${e.font} k ${e.scale.toFixed(3)} al ${e.align}${e.wrap ? ' wrap ' + e.wrap : ''}` : '') : e.cls + ' type ' + e.type}${e.a !== 1 ? ' a ' + (e.a || 0).toFixed(2) : ''}${e.rot ? ' rot ' + e.rot.toFixed(3) : ''}${e.sx !== undefined && (e.sx !== 1 || e.sy !== 1) ? ` sc ${(+e.sx).toFixed(2)},${(+e.sy).toFixed(2)}` : ''}${e.colour && !/^f{8}$/.test(e.colour) && e.cls !== 'CABKUIQuad' && e.type !== 4 ? ' #' + e.colour : ''}${e.clip && e.clip.some(x => x) ? ' clip ' + e.clip.map(N1) : ''}`;
module.exports = { hidden: false, sorted, made, everything, m, display, out, show, pics, ids, missing, mkw, T, fmtE, rf, wstr, map };
if (require.main === module) {
  const C = require('./layout_cases.js'); if (process.env.EXTRA) require(process.env.EXTRA); const W = +process.argv[3] || 1920, H = +process.argv[4] || 1080; display(W, H); module.exports.W = require('./world.js'); module.exports.G = module.exports.W.build();
  try { C[process.argv[2]](module.exports); } catch (e) { console.log(String(e.stack).split('\n').slice(0, 3).join('\n')); }
  for (const e of process.env.ALL ? everything() : sorted()) console.log((e.off ? '- ' : '') + fmtE(e) + (process.env.ALL ? ' @' + e.p.toString(16) : '')); if (missing.size) console.log('no such picture:', [...missing].join(' '));
  if (process.env.V) console.log([...m.log.unknown].map(x => x.join(' ')).join(', '), m.steps());
}
