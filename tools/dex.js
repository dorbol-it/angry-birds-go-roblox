// Minimal DEX reader. usage:
//   node dex.js diff A.dex B.dex            strings / classes / method-code only in B or changed
//   node dex.js dis X.dex <regex>           disassemble methods whose "Class->name" matches
const fs = require('fs');
function load(f) {
  const d = fs.readFileSync(f), u32 = o => d.readUInt32LE(o), u16 = o => d.readUInt16LE(o);
  const uleb = p => { let r = 0, s = 0, b; do { b = d[p.o++]; r |= (b & 127) << s; s += 7; } while (b & 128); return r >>> 0; };
  const S = [], T = [], P = [], F = [], M = [], C = [];
  for (let i = 0, n = u32(56), b = u32(60); i < n; i++) { const p = { o: u32(b + 4 * i) }; uleb(p); const e = d.indexOf(0, p.o); S.push(d.toString('utf8', p.o, e)); }
  for (let i = 0, n = u32(64), b = u32(68); i < n; i++) T.push(S[u32(b + 4 * i)]);
  for (let i = 0, n = u32(72), b = u32(76); i < n; i++) { const o = u32(b + 12 * i + 8), a = []; if (o) for (let k = 0; k < u32(o); k++) a.push(T[u16(o + 4 + 2 * k)]); P.push('(' + a.join('') + ')' + T[u32(b + 12 * i + 4)]); }
  for (let i = 0, n = u32(80), b = u32(84); i < n; i++) F.push(T[u16(b + 8 * i)] + '->' + S[u32(b + 8 * i + 4)] + ':' + T[u16(b + 8 * i + 2)]);
  for (let i = 0, n = u32(88), b = u32(92); i < n; i++) M.push(T[u16(b + 8 * i)] + '->' + S[u32(b + 8 * i + 4)] + P[u16(b + 8 * i + 2)]);
  for (let i = 0, n = u32(96), b = u32(100); i < n; i++) {
    const c = { name: T[u32(b + 32 * i)], sup: T[u32(b + 32 * i + 8)], methods: [] }; C.push(c);
    const o = u32(b + 32 * i + 24); if (!o) continue;
    const p = { o }, sf = uleb(p), jf = uleb(p), dm = uleb(p), vm = uleb(p);
    for (let k = 0; k < sf + jf; k++) { uleb(p); uleb(p); }
    for (const n of [dm, vm]) { let id = 0; for (let k = 0; k < n; k++) { id += uleb(p); uleb(p); c.methods.push({ sig: M[id], code: uleb(p) }); } }
  }
  return { d, S, T, F, M, C, u16, u32 };
}
// opcode -> [name, format]
const op = {};
const def = (a, names, fmt) => names.split(' ').forEach((n, i) => op[a + i] = [n, fmt]);
def(0x00, 'nop', '10x'); def(0x01, 'move', '12x'); def(0x02, 'move/from16', '22x'); def(0x03, 'move/16', '32x'); def(0x04, 'move-wide', '12x'); def(0x05, 'move-wide/from16', '22x'); def(0x06, 'move-wide/16', '32x'); def(0x07, 'move-object', '12x'); def(0x08, 'move-object/from16', '22x'); def(0x09, 'move-object/16', '32x');
def(0x0a, 'move-result move-result-wide move-result-object move-exception', '11x'); def(0x0e, 'return-void', '10x'); def(0x0f, 'return return-wide return-object', '11x');
def(0x12, 'const/4', '11n'); def(0x13, 'const/16', '21s'); def(0x14, 'const', '31i'); def(0x15, 'const/high16', '21h'); def(0x16, 'const-wide/16', '21s'); def(0x17, 'const-wide/32', '31i'); def(0x18, 'const-wide', '51l'); def(0x19, 'const-wide/high16', '21h');
def(0x1a, 'const-string', '21S'); def(0x1b, 'const-string/jumbo', '31S'); def(0x1c, 'const-class', '21T'); def(0x1d, 'monitor-enter monitor-exit', '11x'); def(0x1f, 'check-cast', '21T'); def(0x20, 'instance-of', '22T'); def(0x21, 'array-length', '12x'); def(0x22, 'new-instance', '21T'); def(0x23, 'new-array', '22T'); def(0x24, 'filled-new-array', '35T'); def(0x25, 'filled-new-array/range', '3rT'); def(0x26, 'fill-array-data', '31t'); def(0x27, 'throw', '11x'); def(0x28, 'goto', '10t'); def(0x29, 'goto/16', '20t'); def(0x2a, 'goto/32', '30t'); def(0x2b, 'packed-switch sparse-switch', '31t');
def(0x2d, 'cmpl-float cmpg-float cmpl-double cmpg-double cmp-long', '23x'); def(0x32, 'if-eq if-ne if-lt if-ge if-gt if-le', '22t'); def(0x38, 'if-eqz if-nez if-ltz if-gez if-gtz if-lez', '21t');
def(0x44, 'aget aget-wide aget-object aget-boolean aget-byte aget-char aget-short aput aput-wide aput-object aput-boolean aput-byte aput-char aput-short', '23x');
def(0x52, 'iget iget-wide iget-object iget-boolean iget-byte iget-char iget-short iput iput-wide iput-object iput-boolean iput-byte iput-char iput-short', '22F');
def(0x60, 'sget sget-wide sget-object sget-boolean sget-byte sget-char sget-short sput sput-wide sput-object sput-boolean sput-byte sput-char sput-short', '21F');
def(0x6e, 'invoke-virtual invoke-super invoke-direct invoke-static invoke-interface', '35M'); def(0x74, 'invoke-virtual/range invoke-super/range invoke-direct/range invoke-static/range invoke-interface/range', '3rM');
def(0x7b, 'neg-int not-int neg-long not-long neg-float neg-double int-to-long int-to-float int-to-double long-to-int long-to-float long-to-double float-to-int float-to-long float-to-double double-to-int double-to-long double-to-float int-to-byte int-to-char int-to-short', '12x');
const ar = 'add-int sub-int mul-int div-int rem-int and-int or-int xor-int shl-int shr-int ushr-int add-long sub-long mul-long div-long rem-long and-long or-long xor-long shl-long shr-long ushr-long add-float sub-float mul-float div-float rem-float add-double sub-double mul-double div-double rem-double';
def(0x90, ar, '23x'); def(0xb0, ar.split(' ').map(x => x + '/2addr').join(' '), '12x');
def(0xd0, 'add-int/lit16 rsub-int mul-int/lit16 div-int/lit16 rem-int/lit16 and-int/lit16 or-int/lit16 xor-int/lit16', '22s'); def(0xd8, 'add-int/lit8 rsub-int/lit8 mul-int/lit8 div-int/lit8 rem-int/lit8 and-int/lit8 or-int/lit8 xor-int/lit8 shl-int/lit8 shr-int/lit8 ushr-int/lit8', '22b');
function dis(x, code) {
  if (!code) return ['(no code)'];
  const { d, S, T, F, M, u16, u32 } = x, out = [`registers=${u16(code)} ins=${u16(code + 2)} tries=${u16(code + 6)}`];
  const n = u32(code + 12), base = code + 16; let i = 0;
  const w = k => u16(base + 2 * (i + k)), s16 = v => v << 16 >> 16, s8 = v => v << 24 >> 24, L = t => ':' + (i + t).toString(16);
  while (i < n) {
    const a = w(0), o = a & 255, A = a >> 8, lo = A & 15, hi = A >> 4;
    if (o === 0 && A) { // payload
      let len, txt;
      if (A === 3) { const ew = w(1), cnt = u32(base + 2 * (i + 2)); len = 4 + ((ew * cnt + 1) >> 1); txt = `array-data width=${ew} n=${cnt} ` + d.subarray(base + 2 * (i + 4), base + 2 * (i + 4) + Math.min(ew * cnt, 512)).toString('hex'); }
      else { const c = w(1); len = A === 1 ? 4 + 2 * c : 2 + 4 * c; txt = 'switch-data n=' + c; }
      out.push(`${i.toString(16).padStart(4, '0')}: ${txt}`); i += len; continue;
    }
    const e = op[o]; if (!e) { out.push(`${i.toString(16)}: ??? ${o.toString(16)}`); i++; continue; }
    const f = e[1]; let l = +f[0], t;
    const ref = k => f[2] === 'S' ? JSON.stringify(S[k]) : f[2] === 'T' ? T[k] : f[2] === 'F' ? F[k] : M[k];
    const i32 = () => d.readInt32LE(base + 2 * (i + 1));
    switch (f) {
      case '10x': t = ''; break; case '12x': t = `v${lo}, v${hi}`; break; case '11n': t = `v${lo}, ${hi << 28 >> 28}`; break; case '11x': t = `v${A}`; break;
      case '10t': t = L(s8(A)); break; case '20t': t = L(s16(w(1))); break; case '30t': t = L(i32()); break; case '22x': t = `v${A}, v${w(1)}`; break; case '32x': t = `v${w(1)}, v${w(2)}`; break;
      case '21t': t = `v${A}, ${L(s16(w(1)))}`; break; case '21s': t = `v${A}, ${s16(w(1))}`; break; case '21h': t = `v${A}, 0x${w(1).toString(16)}<<high`; break;
      case '21S': case '21T': case '21F': t = `v${A}, ${ref(w(1))}`; break;
      case '23x': t = `v${A}, v${w(1) & 255}, v${w(1) >> 8}`; break; case '22b': t = `v${A}, v${w(1) & 255}, ${s8(w(1) >> 8)}`; break;
      case '22t': t = `v${lo}, v${hi}, ${L(s16(w(1)))}`; break; case '22s': t = `v${lo}, v${hi}, ${s16(w(1))}`; break; case '22T': case '22F': t = `v${lo}, v${hi}, ${ref(w(1))}`; break;
      case '31i': t = `v${A}, ${i32()}`; break; case '31t': t = `v${A}, ${L(i32())}`; break; case '31S': t = `v${A}, ${JSON.stringify(S[u32(base + 2 * (i + 1))])}`; break;
      case '51l': t = `v${A}, ${d.readBigInt64LE(base + 2 * (i + 1))}`; break;
      case '35T': case '35M': { const r = [w(2) & 15, w(2) >> 4 & 15, w(2) >> 8 & 15, w(2) >> 12, lo].slice(0, hi); t = `{${r.map(v => 'v' + v)}}, ${ref(w(1))}`; break; }
      default: t = `{v${w(2)}..v${w(2) + A - 1}}, ${ref(w(1))}`;
    }
    out.push(`${i.toString(16).padStart(4, '0')}: ${e[0]} ${t}`); i += l;
  }
  return out;
}
module.exports = { load, dis };
if (require.main === module) {
  const [, , cmd, f, g] = process.argv;
  if (cmd === 'dis') { const x = load(f), re = new RegExp(g); for (const c of x.C) for (const m of c.methods) if (re.test(m.sig)) { console.log('\n### ' + m.sig + '   (super ' + c.sup + ')'); dis(x, m.code).forEach(l => console.log('  ' + l)); } }
  if (cmd === 'diff') {
    const a = load(f), b = load(g), sa = new Set(a.S), sb = new Set(b.S);
    console.log('strings only in B:'); b.S.filter(s => !sa.has(s)).forEach(s => console.log('   ', JSON.stringify(s)));
    console.log('strings only in A:'); a.S.filter(s => !sb.has(s)).forEach(s => console.log('   ', JSON.stringify(s)));
    const ma = new Map(); a.C.forEach(c => c.methods.forEach(m => ma.set(m.sig, dis(a, m.code).join('\n'))));
    const ca = new Set(a.C.map(c => c.name)); console.log('classes', a.C.length, b.C.length, 'new:', b.C.filter(c => !ca.has(c.name)).map(c => c.name).join(' '));
    console.log('methods new or changed in B:'); b.C.forEach(c => c.methods.forEach(m => { const t = ma.get(m.sig); if (t === undefined) console.log('    NEW', m.sig); else if (t !== dis(b, m.code).join('\n')) console.log('    CHG', m.sig); }));
  }
}
