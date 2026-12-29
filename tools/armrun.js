// Runs functions of the 1.8.7 libABK.so in a small ARM interpreter, to read results the game computes (screen layouts). Nothing outside this file is started.
// Memory that does not exist reads as 0 and calls to nothing return 0, so screens can be laid out without the rest of the game.
const fs = require('fs'), so = fs.readFileSync(__dirname + '/../source_187/lib/armeabi-v7a/libABK.so');
const B = 0x1000000, HEAP = 0x2000000, STACK = 0xBF00000, SIZE = 0xC000000, IMP = 0xF0000000, RET = 0xEFFFFFF0;
const ab = new ArrayBuffer(SIZE), m8 = new Uint8Array(ab), m16 = new Uint16Array(ab), m32 = new Uint32Array(ab), mf = new Float32Array(ab), dv = new DataView(ab);
const u = o => so.readUInt32LE(o), h = o => so.readUInt16LE(o);
// segments
for (let i = 0, p = u(28); i < h(44); i++, p += h(42)) if (u(p) === 1) m8.set(so.subarray(u(p + 4), u(p + 4) + u(p + 16)), B + u(p + 8));
const sh = u(32), sec = []; for (let i = 0; i < h(48); i++) { const o = sh + i * h(46); sec.push({ name: u(o), type: u(o + 4), addr: u(o + 12), off: u(o + 16), size: u(o + 20), link: u(o + 24) }); }
const dyn = sec.find(s => s.type === 11), dstr = sec[dyn.link], cstr = o => so.toString('latin1', o, so.indexOf(0, o));
const syms = {}, nameAt = new Map(), imports = [], impId = {};
for (let o = dyn.off; o < dyn.off + dyn.size; o += 16) { const v = u(o + 4), n = cstr(dstr.off + u(o)); if (v && h(o + 14)) { syms[n] = (v & ~1) + B; if (!nameAt.has((v & ~1) + B)) nameAt.set((v & ~1) + B, n); } }
{ const st = sec.find(s => s.type === 2); if (st) { const sr = sec[st.link]; for (let o = st.off; o < st.off + st.size; o += 16) { const v = u(o + 4), n = cstr(sr.off + u(o)); if (v && n && n[0] !== '$' && !(n in syms)) { syms[n] = (v & ~1) + B; if (!nameAt.has((v & ~1) + B)) nameAt.set((v & ~1) + B, n); } } } }
const imp = n => { if (!(n in impId)) { impId[n] = imports.length; imports.push(n); } return IMP + impId[n] * 4; };
for (const s of sec) if (s.type === 9) for (let o = s.off; o < s.off + s.size; o += 8) {
  const at = B + u(o), info = u(o + 4), ty = info & 255, si = info >>> 8;
  if (ty === 23) { dv.setUint32(at, dv.getUint32(at, true) + B, true); continue; }
  const e = dyn.off + 16 * si, n = cstr(dstr.off + u(e)), v = u(e + 4) && h(e + 14) ? u(e + 4) + B : (e, imp(n));
  if (ty === 2) dv.setUint32(at, dv.getUint32(at, true) + v, true); else if (ty === 21 || ty === 22) dv.setUint32(at, v, true);
}
let heap = HEAP; const free = new Map(), sizeOf = new Map();
const alloc = n => { if (n > 2e7) throw Error('alloc ' + n + ' from' + where(R[14])); const z = (n + 23) & ~15, l = free.get(z); if (l && l.length) return l.pop(); const p = heap; heap += z; sizeOf.set(p, z); if (heap > STACK - 0x800000) throw Error('heap full'); return p; };
const release = p => { const z = sizeOf.get(p); if (z) { if (!free.has(z)) free.set(z, []); const l = free.get(z); if (!l.includes(p)) l.push(p); } return 0; };
const r32 = a => { a >>>= 0; return a < 0x100000 || a > SIZE - 4 ? 0 : a & 3 ? dv.getUint32(a, true) : m32[a >> 2]; };
const w32 = (a, v) => { a >>>= 0; if (a < 0x100000 || a > SIZE - 4) return; if (a & 3) dv.setUint32(a, v, true); else m32[a >> 2] = v; };
const r8 = a => { a >>>= 0; return a < 0x100000 || a >= SIZE ? 0 : m8[a]; }, w8 = (a, v) => { a >>>= 0; if (a >= 0x100000 && a < SIZE) m8[a] = v; };
const r16 = a => r8(a) | r8(a + 1) << 8, w16 = (a, v) => { w8(a, v); w8(a + 1, v >> 8); };
const fb = new Float32Array(1), fu = new Uint32Array(fb.buffer), f2u = f => { fb[0] = f; return fu[0]; }, u2f = x => { fu[0] = x; return fb[0]; };
const str = a => { let s = ''; for (; r8(a); a++) s += String.fromCharCode(r8(a)); return s; }, wstr = a => { let s = ''; for (; a > 0x100000 && r32(a); a += 4) s += String.fromCodePoint(Math.min(r32(a), 0x10ffff)); return s; };
const mkstr = s => { const p = alloc(s.length + 1); for (let i = 0; i < s.length; i++) m8[p + i] = s.charCodeAt(i); m8[p + s.length] = 0; return p; }, mkw = s => { const c = [...s], p = alloc(4 * c.length + 4); c.forEach((x, i) => w32(p + 4 * i, x.codePointAt(0))); w32(p + 4 * c.length, 0); return p; };

const R = new Uint32Array(16), S = new Float32Array(64), SU = new Uint32Array(S.buffer), D = new Float64Array(S.buffer), SI = new Int32Array(S.buffer);
let N = 0, Z = 0, C = 0, V = 0, fN = 0, fZ = 0, fC = 0, fV = 0;
const hooks = {}, log = { calls: null, unknown: new Map() };
const hookAt = new Map();
const allNames = new Map(); for (const n in syms) { const a = syms[n]; if (!allNames.has(a)) allNames.set(a, []); allNames.get(a).push(n); }
// one piece of code can carry several names; a pattern only takes it when it fits all of them
const hook = (re, fn) => { if (typeof re === 'string') { if (!syms[re]) throw Error('no ' + re); hookAt.set(syms[re], fn); return; } for (const [a, l] of allNames) if (l.every(n => re.test(n)) && !(hookAt.has(a))) hookAt.set(a, fn); };
// a hook gets (args) = r0..r3 and arg(i) for more; returns a number, or undefined for 0
const arg = i => i < 4 ? R[i] : r32(R[13] + 4 * (i - 4));
const E = {
  malloc: a => alloc(a), calloc: (a, b) => { const p = alloc(a * b); m8.fill(0, p, p + a * b); return p; }, realloc: (p, n) => { const q = alloc(n); if (p) m8.copyWithin(q, p, p + n); return q; }, free: p => release(p), memalign: (a, n) => alloc(n + a),
  memset: (p, v, n) => { if (p > 0x100000) m8.fill(v, p, p + n); return p; }, memcpy: (p, q, n) => { if (p > 0x100000) { if (q > 0x100000) m8.copyWithin(p, q, q + n); else m8.fill(0, p, p + n); } return p; },
  strlen: a => str(a).length, strcmp: (a, b) => { const x = str(a), y = str(b); return x < y ? -1 : x > y ? 1 : 0; }, strncmp: (a, b, n) => { const x = str(a).slice(0, n), y = str(b).slice(0, n); return x < y ? -1 : x > y ? 1 : 0; }, strcasecmp: (a, b) => { const x = str(a).toLowerCase(), y = str(b).toLowerCase(); return x < y ? -1 : x > y ? 1 : 0; },
  memcmp: (a, b, n) => { for (let i = 0; i < n; i++) if (r8(a + i) !== r8(b + i)) return r8(a + i) - r8(b + i); return 0; },
  strcpy: (p, q) => { const s = str(q); for (let i = 0; i <= s.length; i++) w8(p + i, s.charCodeAt(i) || 0); return p; }, strncpy: (p, q, n) => { const s = str(q); for (let i = 0; i < n; i++) w8(p + i, i < s.length ? s.charCodeAt(i) : 0); return p; }, strcat: (p, q) => { E.strcpy(p + str(p).length, q); return p; },
  strchr: (a, c) => { for (; ; a++) { if (r8(a) === (c & 255)) return a; if (!r8(a)) return 0; } }, strrchr: (a, c) => { let k = 0; for (; ; a++) { if (r8(a) === (c & 255)) k = a; if (!r8(a)) return k; } }, strstr: (a, b) => { const i = str(a).indexOf(str(b)); return i < 0 ? 0 : a + i; },
  __cxa_guard_acquire: p => r8(p) ? 0 : 1, __cxa_guard_release: p => { w8(p, 1); }, __cxa_atexit: () => 0, __aeabi_atexit: () => 0, pthread_self: () => 1,
  time: () => 1436000000, clock: () => 0, atoi: a => parseInt(str(a)) || 0, atof: a => ['d', parseFloat(str(a)) || 0], abs: a => Math.abs(a | 0), lrand48: () => 0, rand: () => 0,
};
const num = (p, re, f) => { const g = str(p).match(re); return g ? [f(g[0]), p + g[0].length] : [0, p]; };
E.strtod = (p, e) => { const [v, q] = num(p, /^\s*[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?/, parseFloat); if (e) w32(e, q); return ['d', v]; };
E.strtol = E.strtoul = (p, e, b) => { const t = str(p), hex = b === 16 || (!b && /^\s*0x/i.test(t)); const [v, q] = num(p, hex ? /^\s*(0x)?[0-9a-f]+/i : /^\s*[-+]?\d+/, x => parseInt(x, hex ? 16 : 10)); if (e) w32(e, q); return v; };
E.strdup = a => mkstr(str(a)); E.strncat = (p, q, n) => { const s = str(q).slice(0, n), o = p + str(p).length; for (let i = 0; i <= s.length; i++) w8(o + i, s.charCodeAt(i) || 0); return p; }; E.strcat = (p, q) => E.strncat(p, q, 1e9);
let tok = 0; E.strtok = (p, d) => { if (p) tok = p; const D = str(d); while (r8(tok) && D.includes(String.fromCharCode(r8(tok)))) tok++; if (!r8(tok)) return 0; const a = tok; while (r8(tok) && !D.includes(String.fromCharCode(r8(tok)))) tok++; if (r8(tok)) w8(tok++, 0); return a; };
E.qsort = (b, n, z, f) => { const a = Array.from({ length: n }, (_, i) => m8.slice(b + i * z, b + i * z + z)), p = alloc(z), q = alloc(z); a.sort((x, y) => { m8.set(x, p); m8.set(y, q); return call(f & ~1, p, q) | 0; }); a.forEach((x, i) => m8.set(x, b + i * z)); };
E.sscanf = (p, f) => { let t = str(p), i = 2, n = 0; for (const g of str(f).matchAll(/%\*?(\d*)(hh|h|l)?([dufxsc])|(\s+)|(.)/g)) { if (g[4]) { t = t.trimStart(); continue; } if (g[5]) { if (t[0] !== g[5]) return n; t = t.slice(1); continue; } if (g[3] !== 'c') t = t.trimStart(); const x = t.match({ d: /^[-+]?\d+/, u: /^\d+/, f: /^[-+]?[\d.]+(e[-+]?\d+)?/i, x: /^(0x)?[0-9a-f]+/i, s: /^\S+/, c: /^./ }[g[3]]); if (!x) return n; let v = x[0]; if (+g[1]) v = v.slice(0, +g[1]); t = t.slice(v.length); if (!g[0].includes('*')) { const o = arg(i++); if (g[3] === 'f') w32(o, f2u(parseFloat(v))); else if (g[3] === 's') { for (let k = 0; k <= v.length; k++) w8(o + k, v.charCodeAt(k) || 0); } else if (g[3] === 'c') w8(o, v.charCodeAt(0)); else w32(o, parseInt(v, g[3] === 'x' ? 16 : 10)); n++; } } return n; };
E.memmove = E.__aeabi_memcpy = E.__aeabi_memmove = E.memcpy; E.memclr = (p, n) => E.memset(p, 0, n); E.__aeabi_memclr = E.memclr; E.__aeabi_memset = (p, n, v) => E.memset(p, v, n);
for (const n of ['sin', 'cos', 'tan', 'atan', 'asin', 'acos', 'sqrt', 'floor', 'ceil', 'log', 'log10', 'exp', 'fabs', 'round']) { const f = Math[n === 'fabs' ? 'abs' : n]; E[n] = () => ['d', f(rd(0))]; E[n + 'f'] = a => f2u(f(u2f(a))); }
const dtmp = new DataView(new ArrayBuffer(8)), rd = i => { dtmp.setUint32(0, R[i], true); dtmp.setUint32(4, R[i + 1], true); return dtmp.getFloat64(0, true); };
E.pow = () => ['d', Math.pow(rd(0), rd(2))]; E.powf = (a, b) => f2u(Math.pow(u2f(a), u2f(b))); E.atan2f = (a, b) => f2u(Math.atan2(u2f(a), u2f(b))); E.fmodf = (a, b) => f2u(u2f(a) % u2f(b)); E.fmod = () => ['d', rd(0) % rd(2)]; E.atan2 = () => ['d', Math.atan2(rd(0), rd(2))];
E.__aeabi_idiv = (a, b) => b ? ((a | 0) / (b | 0)) | 0 : 0; E.__aeabi_uidiv = (a, b) => b ? Math.floor(a / b) : 0; E.__divsi3 = E.__aeabi_idiv; E.__udivsi3 = E.__aeabi_uidiv; E.__aeabi_idivmod = (a, b) => ['p', E.__aeabi_idiv(a, b), b ? (a | 0) % (b | 0) : 0]; E.__aeabi_uidivmod = (a, b) => ['p', E.__aeabi_uidiv(a, b), b ? a % b : 0];
// printf family
function fmt(f, next) { return f.replace(/%([-0 +#]*)(\d*)(?:\.(\d+))?(?:l|ll|h)*([diufsSxXcp%])/g, (m, fl, w, pr, c) => { if (c === '%') return '%'; let s; if (c === 'f') s = next(1).toFixed(pr === undefined ? 6 : +pr); else { const v = next(0); s = c === 's' ? str(v) : c === 'S' ? wstr(v) : c === 'c' ? String.fromCharCode(v) : /x/i.test(c) ? v.toString(16) : c === 'u' ? '' + v : '' + (v | 0); if (pr !== undefined && c !== 's' && c !== 'S') s = s.padStart(+pr, '0'); } return s.padStart(+w || 0, fl.includes('0') ? '0' : ' '); }); }
const vargs = i => dbl => { if (dbl) { if (i & 1) i++; dtmp.setUint32(0, arg(i), true); dtmp.setUint32(4, arg(i + 1), true); i += 2; return dtmp.getFloat64(0, true); } return arg(i++); };
E.sprintf = p => { const s = fmt(str(R[1]), vargs(2)); for (let i = 0; i <= s.length; i++) w8(p + i, s.charCodeAt(i) || 0); return s.length; }; E.snprintf = (p, n) => { const s = fmt(str(R[2]), vargs(3)).slice(0, n - 1); for (let i = 0; i <= s.length; i++) w8(p + i, s.charCodeAt(i) || 0); return s.length; };
E.vsprintf = (p, f, l) => { const s = fmt(str(f), d => { if (d) { l = (l + 7) & ~7; const v = dv.getFloat64(l, true); l += 8; return v; } l += 4; return r32(l - 4); }); for (let i = 0; i <= s.length; i++) w8(p + i, s.charCodeAt(i) || 0); return s.length; }; E.vsnprintf = (p, n, f, l) => E.vsprintf(p, f, l);

function finish(v) { if (Array.isArray(v)) { if (v[0] === 'd') { dtmp.setFloat64(0, v[1], true); R[0] = dtmp.getUint32(0, true); R[1] = dtmp.getUint32(4, true); } else { R[0] = v[1]; R[1] = v[2]; } } else R[0] = v === undefined ? 0 : v; }
function cond(c) { switch (c) { case 14: return true; case 0: return Z; case 1: return !Z; case 2: return C; case 3: return !C; case 4: return N; case 5: return !N; case 6: return V; case 7: return !V; case 8: return C && !Z; case 9: return !C || Z; case 10: return N === V; case 11: return N !== V; case 12: return !Z && N === V; case 13: return Z || N !== V; } return true; }
let sc = 0; // shifter carry
function shift(v, ty, n, imm) {
  if (imm) { if (ty === 0 && n === 0) { sc = C; return v; } if (n === 0) n = ty === 3 ? 0 : 32; if (ty === 3 && n === 0) { sc = v & 1; return ((C ? 0x80000000 : 0) | v >>> 1) >>> 0; } } else if (n === 0) { sc = C; return v; }
  switch (ty) { case 0: if (n > 32) { sc = 0; return 0; } if (n === 32) { sc = v & 1; return 0; } sc = v >>> 32 - n & 1; return v << n >>> 0; case 1: if (n > 32) { sc = 0; return 0; } sc = v >>> n - 1 & 1; return n === 32 ? 0 : v >>> n; case 2: if (n >= 32) { sc = v >>> 31; return sc ? 0xffffffff : 0; } sc = v >>> n - 1 & 1; return v >> n >>> 0; default: n &= 31; if (!n) { sc = v >>> 31; return v; } sc = v >>> n - 1 & 1; return (v >>> n | v << 32 - n) >>> 0; }
}
const f16 = v => (v >> 7 ? -1 : 1) * (1 + (v & 15) / 16) * 2 ** (((v >> 4 & 7) ^ 4) - 3);
let steps = 0; const st = { trace: null, depth: 0 };
function run(entry, limit) {
  R[14] = RET; R[15] = entry; const end = steps + (limit || 2e8);
  for (; ;) {
    let pc = R[15];
    if (pc === RET) return R[0];
    if (++steps > end) throw Error('too many steps at ' + where(pc));
    if (pc >= IMP) { const n = imports[(pc - IMP) >> 2], f = E[n]; if (!f) log.unknown.set(n, (log.unknown.get(n) || 0) + 1); finish(f ? f(R[0], R[1], R[2], R[3]) : 0); R[15] = R[14] & ~1; continue; }
    if (pc < B || pc >= HEAP) { log.unknown.set('call ' + pc.toString(16), (log.unknown.get('call ' + pc.toString(16)) || 0) + 1); R[0] = 0; R[15] = R[14] & ~1; continue; }
    const hk = hookAt.get(pc);
    if (hk) { const v = hk(R[0], R[1], R[2], R[3]); if (v !== 'run') { finish(v); R[15] = R[14] & ~1; continue; } }
    const w = m32[pc >> 2]; R[15] = pc + 4;
    if (w >>> 28 === 15) { neon(w, pc); continue; }
    if (!cond(w >>> 28)) continue;
    const t = w >> 25 & 7, rn = w >> 16 & 15, rdx = w >> 12 & 15, rm = w & 15, g = i => i === 15 ? pc + 8 : R[i];
    if (t === 5) { if (w >> 24 & 1) R[14] = pc + 4; R[15] = pc + 8 + ((w & 0xffffff) << 8 >> 6); continue; }
    if (t === 4) { const L = w >> 20 & 1, U = w >> 23 & 1, P = w >> 24 & 1; let n = 0; for (let i = 0; i < 16; i++) n += w >> i & 1; let a = R[rn], end2 = U ? a + 4 * n : a - 4 * n; let x = U ? a + (P ? 4 : 0) : end2 + (P ? 0 : 4); const list = w & 65535; if (w >> 21 & 1 && !(L && list >> rn & 1)) { if (!L) for (let i = 0, y = x; i < 16; i++) { if (list >> i & 1) { w32(y, i === 15 ? pc + 8 : R[i]); y += 4; } } R[rn] = end2; if (!L) continue; } for (let i = 0; i < 16; i++) if (list >> i & 1) { if (L) { let v = r32(x); if (i === 15) v &= ~1; R[i] = v; } else w32(x, i === 15 ? pc + 8 : R[i]); x += 4; } continue; }
    const cp = w >> 8 & 15;
    if ((t === 6 || t === 7) && (cp === 10 || cp === 11)) { vfp(w, pc, t, rn, rdx, rm, cp === 11); continue; }
    if (t === 7) { if (w >> 24 & 1) continue; if ((w >> 20 & 0xf1) === 0xe1 && rdx !== 15) R[rdx] = 0; continue; }
    if (t === 6) continue;
    if (t === 2 || (t === 3 && !(w >> 4 & 1))) { const x = t === 2 ? w & 4095 : shift(R[rm], w >> 5 & 3, w >> 7 & 31, 1), P = w >> 24 & 1, b = g(rn), o = w >> 23 & 1 ? b + x : b - x, a = (P ? o : b) >>> 0; let v; if (w >> 20 & 1) { v = w >> 22 & 1 ? r8(a) : r32(a); if (!P || w >> 21 & 1) R[rn] = o; if (rdx === 15) v &= ~1; R[rdx] = v; } else { v = g(rdx); if (w >> 22 & 1) w8(a, v); else w32(a, v); if (!P || w >> 21 & 1) R[rn] = o; } continue; }
    if (t === 3) { const m = w >> 20 & 31, lsb = w >> 7 & 31; if ((m & 0x1e) === 0x1a) { const n = (w >> 16 & 31) + 1; R[rdx] = R[rm] << 32 - n - lsb >> 32 - n; continue; } if ((m & 0x1e) === 0x1e) { const n = (w >> 16 & 31) + 1; R[rdx] = R[rm] << 32 - n - lsb >>> 32 - n; continue; } if ((m & 0x1e) === 0x1c) { const msb = w >> 16 & 31, n = msb - lsb + 1, k = n === 32 ? 0xffffffff : ((1 << n) - 1) << lsb; R[rdx] = R[rdx] & ~k | (rm === 15 ? 0 : R[rm] << lsb & k); continue; }
      if ((w >> 4 & 15) === 7) { const v = shift(R[rm], 3, (w >> 10 & 3) * 8, 0), k = m & 15; let e = k === 10 ? v << 24 >> 24 : k === 11 ? v << 16 >> 16 : k === 14 ? v & 255 : k === 15 ? v & 65535 : null; if (e === null) throw Error('ext ' + k + where(pc)); R[rdx] = rn === 15 ? e : R[rn] + e; continue; }
      if (m === 0x11 || m === 0x13) { const a = m === 0x11 ? R[rm] | 0 : R[rm], b = m === 0x11 ? cpu(w) | 0 : cpu(w); R[rn] = b ? Math.trunc(a / b) : 0; continue; } throw Error('media ' + w.toString(16) + where(pc)); }
    if (t === 0 && (w & 0x90) === 0x90) {
      if ((w >> 5 & 3) === 0) { const m = w >> 21 & 15, a = R[rm], b = R[w >> 8 & 15]; if (m === 0) R[rn] = Math.imul(a, b); else if (m === 1) R[rn] = Math.imul(a, b) + R[rdx]; else if (m === 3) R[rn] = R[rdx] - Math.imul(a, b); else if (m >= 4 && m <= 7) { let p = m < 6 ? BigInt(a) * BigInt(b) : BigInt(a | 0) * BigInt(b | 0); if (m & 1) p += BigInt(R[rn]) << 32n | BigInt(R[rdx]); R[rdx] = Number(p & 0xffffffffn); R[rn] = Number(p >> 32n & 0xffffffffn); } else if (m >= 12) { if (w >> 20 & 1) { R[rdx] = r32(R[rn]); } else { w32(R[rn], R[rm]); R[rdx] = 0; } } else throw Error('mul' + m); if (w >> 20 & 1 && m < 8) { N = R[rn] >>> 31; Z = R[rn] ? 0 : 1; } continue; }
      const k = w >> 5 & 3, L = w >> 20 & 1, x = w >> 22 & 1 ? w >> 4 & 0xf0 | w & 15 : R[rm], P = w >> 24 & 1, b = g(rn), o = w >> 23 & 1 ? b + x : b - x, a = (P ? o : b) >>> 0;
      if (L) { const v = k === 1 ? r16(a) : k === 2 ? r8(a) << 24 >> 24 : r16(a) << 16 >> 16; if (!P || w >> 21 & 1) R[rn] = o; R[rdx] = v; } else if (k === 1) { w16(a, R[rdx]); if (!P || w >> 21 & 1) R[rn] = o; } else if (k === 2) { const p = r32(a), q = r32(a + 4); if (!P || w >> 21 & 1) R[rn] = o; R[rdx] = p; R[rdx + 1] = q; } else { w32(a, R[rdx]); w32(a + 4, R[rdx + 1]); if (!P || w >> 21 & 1) R[rn] = o; } continue;
    }
    const o = w >> 21 & 15, s = w >> 20 & 1;
    if (!s && o >= 8 && o <= 11) { if (t === 1) { const v = rn << 12 | w & 4095; if (o === 8) R[rdx] = v; else if (o === 10) R[rdx] = R[rdx] & 65535 | v << 16; continue; } const k = w >> 4 & 15; if (o === 9 && k === 1) { R[15] = R[rm] & ~1; continue; } if (o === 9 && k === 3) { const T = R[rm] & ~1; R[14] = pc + 4; R[15] = T; continue; } if (o === 11 && k === 1) { R[rdx] = Math.clz32(R[rm]); continue; } if (o === 9 && k === 1) continue; throw Error('misc ' + w.toString(16) + where(pc)); }
    let b; if (t === 1) { const r = (w >> 8 & 15) * 2, v = w & 255; b = (r ? v >>> r | v << 32 - r : v) >>> 0; sc = r ? b >>> 31 : C; } else if (w >> 4 & 1) b = shift(g(rm), w >> 5 & 3, R[w >> 8 & 15] & 255, 0); else b = shift(g(rm), w >> 5 & 3, w >> 7 & 31, 1);
    const a = g(rn); let v, add = null;
    switch (o) { case 0: case 8: v = a & b; break; case 1: case 9: v = a ^ b; break; case 2: case 10: add = [a, ~b >>> 0, 1]; break; case 3: add = [b, ~a >>> 0, 1]; break; case 4: case 11: add = [a, b, 0]; break; case 5: add = [a, b, C ? 1 : 0]; break; case 6: add = [a, ~b >>> 0, C ? 1 : 0]; break; case 7: add = [b, ~a >>> 0, C ? 1 : 0]; break; case 12: v = a | b; break; case 13: v = b; break; case 14: v = a & ~b; break; case 15: v = ~b; }
    if (add) { const q = add[0] + add[1] + add[2]; v = q >>> 0; if (s) { C = q > 0xffffffff ? 1 : 0; V = (~(add[0] ^ add[1]) & (add[0] ^ v)) >>> 31; } } else { v >>>= 0; if (s) C = sc; }
    if (s) { N = v >>> 31; Z = v ? 0 : 1; }
    if (o < 8 || o > 11) { if (rdx === 15) v &= ~3; R[rdx] = v; }
  }
}
const cpu = w => R[w >> 8 & 15];
function vfp(w, pc, t, rn, rdx, rm, dbl) {
  const bD = w >> 22 & 1, bN = w >> 7 & 1, bM = w >> 5 & 1, ix = (x, b) => dbl ? b << 4 | x : x << 1 | b, sd = ix(rdx, bD), sn = ix(rn, bN), sm = ix(rm, bM), F = dbl ? D : S;
  if (t === 6) {
    const n = (w & 255) * 4, up = w >> 23 & 1, L = w >> 20 & 1, P = w >> 24 & 1, W = w >> 21 & 1;
    if ((w >> 21 & 15) === 2 && !P && !up) { const q = dbl ? sm * 2 : sm; if (L) { R[rdx] = SU[q]; R[rn] = SU[q + 1]; } else { SU[q] = R[rdx]; SU[q + 1] = R[rn]; } return; }
    const b = rn === 15 ? pc + 8 : R[rn];
    if (P && !W) { const a = up ? b + n : b - n; if (dbl) { if (L) { SU[sd * 2] = r32(a); SU[sd * 2 + 1] = r32(a + 4); } else { w32(a, SU[sd * 2]); w32(a + 4, SU[sd * 2 + 1]); } } else if (L) SU[sd] = r32(a); else w32(a, SU[sd]); return; }
    let a = up ? b : b - n; if (W) R[rn] = up ? b + n : b - n; const s0 = dbl ? sd * 2 : sd; for (let i = 0; i < (dbl ? (w & 254) : w & 255); i++, a += 4) if (L) SU[s0 + i] = r32(a); else w32(a, SU[s0 + i]); return;
  }
  if (w >> 4 & 1) {
    if (!dbl && !(w >> 21 & 7)) { if (w >> 20 & 1) R[rdx] = SU[rn << 1 | bN]; else SU[rn << 1 | bN] = R[rdx]; return; }
    if ((w >> 20 & 15) === 15) { if (rdx === 15) { N = fN; Z = fZ; C = fC; V = fV; } else R[rdx] = (fN << 31 | fZ << 30 | fC << 29 | fV << 28) >>> 0; return; } if ((w >> 20 & 15) === 14) return;
    if (dbl && !(w >> 23 & 1) && !(w >> 22 & 1) && !(w >> 5 & 3)) { const q = (bN << 4 | rn) * 2 + (w >> 21 & 1); if (w >> 20 & 1) R[rdx] = SU[q]; else SU[q] = R[rdx]; return; }
    if (dbl && w >> 23 & 1 && !(w >> 20 & 1)) { const q = (bN << 4 | rn) * 2, k = w >> 21 & 1 ? 4 : 2; for (let i = 0; i < k; i++) SU[q + i] = R[rdx]; return; }
    throw Error('vmov? ' + w.toString(16) + where(pc));
  }
  const k = (w >> 23 & 1) << 2 | w >> 20 & 3, s = w >> 6 & 1, x = F[sn], y = F[sm];
  if (k === 0) F[sd] = s ? F[sd] - Math.fround(x * y) : F[sd] + (dbl ? x * y : Math.fround(x * y)); else if (k === 1) F[sd] = s ? -F[sd] - x * y : x * y - F[sd]; else if (k === 2) F[sd] = s ? -(x * y) : x * y; else if (k === 3) F[sd] = s ? x - y : x + y; else if (k === 4) F[sd] = x / y;
  else if (k === 7) {
    if (!s) { F[sd] = f16(rn << 4 | rm); return; }
    if (rn === 0) { if (bN) F[sd] = Math.abs(y); else if (dbl) { SU[sd * 2] = SU[sm * 2]; SU[sd * 2 + 1] = SU[sm * 2 + 1]; } else SU[sd] = SU[sm]; } else if (rn === 1) F[sd] = bN ? Math.sqrt(y) : -y;
    else if (rn === 4 || rn === 5) { const a = F[sd], b = rn === 5 ? 0 : y; if (a !== a || b !== b) { fN = 0; fZ = 0; fC = 1; fV = 1; } else { fN = a < b ? 1 : 0; fZ = a === b ? 1 : 0; fC = a >= b ? 1 : 0; fV = 0; } }
    else if (rn === 7) { if (dbl) S[rdx << 1 | bD] = y; else D[bD << 4 | rdx] = y; } else if (rn === 8) F[sd] = bN ? SI[rm << 1 | bM] : SU[rm << 1 | bM];
    else if (rn === 12 || rn === 13) { const q = rdx << 1 | bD; if (rn === 13) SI[q] = y !== y ? 0 : Math.max(-2147483648, Math.min(2147483647, bN ? Math.trunc(y) : Math.round(y))); else SU[q] = y > 0 ? Math.min(4294967295, Math.trunc(y)) : 0; }
    else if (rn === 10 || rn === 11 || rn >= 14) { const fr = 32 - (rm << 1 | bM); if (rn < 14) F[sd] = (rn & 1 ? SU[dbl ? sd * 2 : sd] : SI[dbl ? sd * 2 : sd]) / 2 ** fr; else SI[dbl ? sd * 2 : sd] = Math.trunc(F[sd] * 2 ** fr); }
    else throw Error('vfp k7 ' + rn + where(pc));
  } else throw Error('vfp ' + w.toString(16) + where(pc));
}
function neon(w, pc) {
  const d = (w >> 22 & 1) << 4 | w >> 12 & 15, n = (w >> 7 & 1) << 4 | w >> 16 & 15, m = (w >> 5 & 1) << 4 | w & 15, Q = w >> 6 & 1 ? 4 : 2;
  if ((w >>> 24) === 0xf4) { // vld / vst
    const L = w >> 21 & 1, rn = w >> 16 & 15, rm = w & 15; let a = R[rn], c = 0;
    if (!(w >> 23 & 1)) { const k = { 7: 1, 10: 2, 6: 3, 2: 4 }[w >> 8 & 15]; if (!k) throw Error('vldn ' + w.toString(16) + where(pc)); for (; c < 2 * k; c++, a += 4) if (L) SU[d * 2 + c] = r32(a); else w32(a, SU[d * 2 + c]); c *= 4; }
    else if ((w >> 10 & 3) === 3) { const v = r32(a); SU[d * 2] = SU[d * 2 + 1] = v; if (w >> 5 & 1) SU[d * 2 + 2] = SU[d * 2 + 3] = v; c = 4; } else { const i = d * 2 + (w >> 7 & 1); if ((w >> 10 & 3) !== 2) throw Error('vld lane ' + w.toString(16) + where(pc)); if (L) SU[i] = r32(a); else w32(a, SU[i]); c = 4; }
    if (rm === 13) R[rn] += c; else if (rm !== 15) R[rn] += R[rm]; return;
  }
  if ((w >>> 20 & 0xf7f) === 0xf57 || (w >>> 24) === 0xf5) return; // barriers, preload
  if ((w >>> 25) === 0x79) { // data processing
    const U = w >> 24 & 1, op = w >> 8 & 15, sz = w >> 20 & 3, o1 = w >> 4 & 1, f = fn => { const r = []; for (let i = 0; i < Q; i++) r[i] = fn(S[n * 2 + i], S[m * 2 + i], i); for (let i = 0; i < Q; i++) S[d * 2 + i] = r[i]; }, q = fn => { const r = []; for (let i = 0; i < Q; i++) r[i] = fn(SU[n * 2 + i], SU[m * 2 + i], i); for (let i = 0; i < Q; i++) SU[d * 2 + i] = r[i]; };
    if (!(w >> 23 & 1)) {
      if (op === 13 && !U && !o1) return f((a, b) => sz & 2 ? a - b : a + b); if (op === 13 && U && o1) return f((a, b) => a * b); if (op === 13 && !U && o1) return f((a, b, i) => sz & 2 ? S[d * 2 + i] - a * b : S[d * 2 + i] + a * b);
      if (op === 1 && o1) return q((a, b, i) => U ? [a ^ b, SU[d * 2 + i] & a | ~SU[d * 2 + i] & b, b & a | ~b & SU[d * 2 + i], b & SU[d * 2 + i] | ~b & a][sz] : [a & b, a & ~b, a | b, a | ~b][sz]); if (op === 8 && !o1 && sz === 2) return q((a, b) => U ? a - b : a + b); if (op === 15 && !U && !o1) return f((a, b) => sz & 2 ? Math.min(a, b) : Math.max(a, b));
      if (op === 13 && U && !o1 && !(sz & 2)) { const r = [S[n * 2] + S[n * 2 + 1], S[m * 2] + S[m * 2 + 1]]; S[d * 2] = r[0]; S[d * 2 + 1] = r[1]; return; }
    } else if ((w >> 4 & 0x01) && !(w >> 19 & 7)) { const v = U << 7 | (w >> 16 & 7) << 4 | w & 15, c = op, o = w >> 5 & 1; let x; if (c === 15) x = f2u(f16(v)); else if (c < 8) x = v << (c >> 1) * 8 >>> 0; else if (c >= 8 && c < 12) { x = v << (c & 2) * 4; x = (x << 16 | x) >>> 0; } else if (c === 14) x = v * 0x01010101 >>> 0; else throw Error('vimm ' + w.toString(16)); if (o && c !== 14) x = ~x >>> 0; for (let i = 0; i < Q; i++) SU[d * 2 + i] = x; return; }
    else if (o1 && (op === 0 || op === 5)) { // shift by a number
      const im = w >> 16 & 63, l = w >> 7 & 1;
      if (l) for (let i = 0; i < Q; i += 2) { let v = BigInt(SU[m * 2 + i + 1]) << 32n | BigInt(SU[m * 2 + i]); if (op === 5) v = v << BigInt(im); else v = (U ? v : BigInt.asIntN(64, v)) >> BigInt(64 - im); v = BigInt.asUintN(64, v); SU[d * 2 + i] = Number(v & 0xffffffffn); SU[d * 2 + i + 1] = Number(v >> 32n); }
      else if (im & 32) for (let i = 0; i < Q; i++) SU[d * 2 + i] = op === 5 ? SU[m * 2 + i] << im - 32 : U ? (64 - im > 31 ? 0 : SU[m * 2 + i] >>> 64 - im) : SI[m * 2 + i] >> Math.min(64 - im, 31);
      else throw Error('shift ' + w.toString(16) + where(pc)); return; }
    else if (U && sz === 3 && (op & 12) === 12 && !o1) { const i4 = w >> 16 & 15; if (i4 & 4) { const v = SU[m * 2 + (i4 >> 3)]; for (let i = 0; i < Q; i++) SU[d * 2 + i] = v; return; } }
    else if (!U && sz === 3 && !o1) { const all = [0, 1, 2, 3].map(i => i < Q ? SU[n * 2 + i] : SU[m * 2 + i - Q]).concat([4, 5, 6, 7].map(i => SU[m * 2 + i - Q])), k = op >> 2; if (!(op & 3)) { const r = []; for (let i = 0; i < Q; i++) r[i] = all[i + k]; for (let i = 0; i < Q; i++) SU[d * 2 + i] = r[i]; return; } }
    else if (sz !== 3 && !o1 && (op === 9 || op === 1 || op === 5)) { const v = S[(w & 15) * 2 + bM5(w)]; const r = []; for (let i = 0; i < (U ? 4 : 2); i++) { const a = S[n * 2 + i] * v; r[i] = op === 9 ? a : op === 1 ? S[d * 2 + i] + a : S[d * 2 + i] - a; } r.forEach((x, i) => { S[d * 2 + i] = x; }); return; }
    else if (U && sz === 3 && !o1 && !(op & 8)) { const k = w >> 16 & 3, o = w >> 7 & 15; if (k === 1 && (o & 7) === 7) return f((a, b) => o >> 3 ? -b : -b); if (k === 1 && (o & 7) === 6) return f((a, b) => Math.abs(b)); if (k === 3 && o >= 12) { const e = o & 3; if (e < 2) return f((a, b, i) => e ? SU[m * 2 + i] : SI[m * 2 + i]); return q((a, b, i) => Math.trunc(S[m * 2 + i])); } if (k === 2 && o === 0) { for (let i = 0; i < Q; i++) { const x = SU[d * 2 + i]; SU[d * 2 + i] = SU[m * 2 + i]; SU[m * 2 + i] = x; } return; } }
  }
  throw Error('neon ' + w.toString(16) + where(pc));
}
const bM5 = w => w >> 5 & 1;
var sorted = [...nameAt.keys()].sort((a, b) => a - b);
function where(a) { if (!sorted) return ''; let lo = 0, hi = sorted.length; while (lo < hi) { const c = lo + hi >> 1; if (sorted[c] <= a) lo = c + 1; else hi = c; } const k = sorted[lo - 1]; return ` <${nameAt.get(k)}+0x${(a - k).toString(16)}>`; }
// call(name or address, ...ints): numbers written as {f: 1.5} are floats
function call(fn, ...a) {
  const save = Uint32Array.from(R), addr = typeof fn === 'string' ? syms[fn] : fn; if (!addr) throw Error('no function ' + fn);
  const v = a.map(x => x && typeof x === 'object' ? f2u(x.f) : x); if (!R[13]) R[13] = STACK; let sp = R[13] - 0x100 & ~7; const extra = Math.max(v.length - 4, 0); sp -= extra * 4 + 7 & ~7; v.slice(4).forEach((x, i) => w32(sp + 4 * i, x)); R[13] = sp; for (let i = 0; i < 4; i++) R[i] = v[i] || 0;
  const r = run(addr); const r1 = R[1]; R.set(save); call.r1 = r1; return r;
}
hook(/^_Zn[wa]j/, n => { const p = alloc(n); m8.fill(0, p, p + n); return p; }); hook(/^_Zd[la]Pv/, p => release(p));
{ const s = sec.find(s => s.type === 14); let bad = 0; for (let i = 0; s && i < s.size; i += 4) { const f = r32(B + s.addr + i); if (f > B) try { R[13] = 0; call(f & ~1); } catch (e) { bad++; } } module.exports.bad = bad; } // static objects
// the standard library is partly inside the file itself
for (const [n, g] of [['_tolower_tab_', c => c >= 65 && c <= 90 ? c + 32 : c], ['_toupper_tab_', c => c >= 97 && c <= 122 ? c - 32 : c]]) { const t = alloc(520), p = alloc(4); for (let i = 0; i < 257; i++) w16(t + 2 * i, i ? g(i - 1) : 0xffff); w32(p, t); redirect(n, p); }
{ const t = alloc(264), p = alloc(4); for (let c = 0; c < 256; c++) w8(t + 1 + c, (c >= 65 && c <= 90 ? 1 : 0) | (c >= 97 && c <= 122 ? 2 : 0) | (c >= 48 && c <= 57 ? 4 : 0) | (c === 32 || c >= 9 && c <= 13 ? 8 : 0) | (c === 32 ? 128 : 0) | (/[a-fA-F]/.test(String.fromCharCode(c)) ? 64 : 0) | (/[!-\/:-@[-`{-~]/.test(String.fromCharCode(c)) ? 16 : 0)); w32(p, t); redirect('_ctype_', p); }
function redirect(n, p) { for (const s of sec) if (s.type === 9) for (let o = s.off; o < s.off + s.size; o += 8) if ((u(o + 4) & 255) !== 23 && cstr(dstr.off + u(dyn.off + 16 * (u(o + 4) >>> 8))) === n) w32(B + u(o), p); }
module.exports = { B, R, S, SU, m8, r32, w32, r8, w8, r16, u2f, f2u, str, wstr, mkstr, mkw, alloc, syms, nameAt, hook, hookAt, arg, call, E, log, where, imports, rf: a => u2f(r32(a)), wf: (a, v) => w32(a, f2u(v)), sec, steps: () => steps };
