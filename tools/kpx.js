// KPX archive reader, ported from angry-birds-go-rust/abgtool/src/kpx.rs.
// node kpx.js list <pak> | unpack <pak> <outdir> | scan <dir>
const fs = require('fs'), path = require('path'), zlib = require('zlib');
const cstr = (d, o) => { const e = d.indexOf(0, o); if (e < 0) throw Error('unterminated name'); return d.toString('utf8', o, e); };
// One layout for all versions (little endian):
//   +4 u32 folder count, +8 u32 file count, +12 u32 name bytes, (magic byte 2 only: +16 u32 compression, 2 = LZ4)
//   folder records, 32 bytes, root first: u64 name, u64 first file, u64 first subfolder, u32 files, u32 subfolders
//   file records, 32 bytes: u64 name, u32 size, u32 offset, u32 compressed, u32 mtime, u64 stored size
//   names (NUL terminated), then data
function parse(d) {
  const u = o => d.readUInt32LE(o), U = o => Number(d.readBigUInt64LE(o)), out = [];
  if (d.toString('latin1', 1, 4) !== 'KPX' || (d[0] !== 1 && d[0] !== 2)) throw Error('bad magic ' + d.subarray(0, 4).toString('hex'));
  const base = d[0] === 2 ? 0x14 : 0x10, nd = u(4), nf = u(8), ft = base + 32 * nd, ns = ft + 32 * nf, isLz4 = d[0] === 2 && u(0x10) === 2;
  const seenD = new Set(), seenF = new Set();
  const visit = (k, prefix) => {
    if (k >= nd || seenD.has(k)) throw Error('bad folder link ' + k); seenD.add(k);
    const r = base + 32 * k, first = U(r + 8), sub = U(r + 16), files = u(r + 24), subs = u(r + 28);
    for (let i = first; i < first + files; i++) {
      if (i >= nf || seenF.has(i)) throw Error('bad file link ' + i); seenF.add(i);
      const q = ft + 32 * i; out.push({ name: prefix + cstr(d, ns + U(q)), size: u(q + 8), offset: u(q + 12), z: u(q + 16) === 1, csize: U(q + 24), lz4: isLz4 });
    }
    for (let j = sub; j < sub + subs; j++) visit(j, prefix + cstr(d, ns + U(base + 32 * j)) + '/');
  };
  visit(0, '');
  if (seenD.size !== nd || seenF.size !== nf) throw Error(`tree covers ${seenD.size}/${nd} folders, ${seenF.size}/${nf} files`);
  if (new Set(out.map(e => e.name)).size !== nf) throw Error('duplicate names');
  return out;
}
function lz4(s, size) {
  const o = Buffer.alloc(size); let i = 0, p = 0;
  while (i < s.length) {
    const t = s[i++]; let l = t >> 4, b; if (l === 15) do { b = s[i++]; l += b; } while (b === 255);
    s.copy(o, p, i, i + l); i += l; p += l; if (i >= s.length) break;
    const off = s[i] | s[i + 1] << 8; i += 2; let m = t & 15; if (m === 15) do { b = s[i++]; m += b; } while (b === 255); m += 4;
    if (!off || off > p) throw Error('lz4: bad offset'); for (let k = 0; k < m; k++, p++) o[p] = o[p - off];
  }
  if (p !== size) throw Error(`lz4: got ${p} of ${size}`); return o;
}
function read(d, e) {
  const raw = d.subarray(e.offset, e.offset + (e.z ? e.csize : e.size));
  if (raw.length !== (e.z ? e.csize : e.size)) throw Error('data out of range');
  const b = !e.z ? raw : e.lz4 ? lz4(raw, e.size) : zlib.inflateSync(raw);
  if (b.length !== e.size) throw Error(`size ${b.length} != ${e.size}`); return b;
}
const walk = (r, o = []) => { for (const e of fs.readdirSync(r, { withFileTypes: true })) { const p = path.join(r, e.name); e.isDirectory() ? walk(p, o) : o.push(p); } return o; };
module.exports = { parse, read, walk };
if (require.main === module) {
  const [, , cmd, f, out] = process.argv;
  if (cmd === 'list') parse(fs.readFileSync(f)).forEach(e => console.log(String(e.size).padStart(10), e.z ? (e.lz4 ? 'lz4 ' : 'zlib') : 'raw ', e.name));
  if (cmd === 'unpack') { const d = fs.readFileSync(f); let n = 0; for (const e of parse(d)) { if (/(^|[\\/])\.\.([\\/]|$)|^[\\/]|:/.test(e.name)) throw Error('unsafe name ' + e.name); const t = path.join(out, e.name); fs.mkdirSync(path.dirname(t), { recursive: true }); fs.writeFileSync(t, read(d, e)); n++; } console.log(f, n, 'files'); }
  if (cmd === 'scan') { // every archive in a folder: does each entry decompress to its declared size?
    let paks = 0, files = 0, bad = 0;
    for (const p of walk(f)) {
      const fd = fs.openSync(p, 'r'), h = Buffer.alloc(4); fs.readSync(fd, h, 0, 4, 0); fs.closeSync(fd);
      const isK = h.toString('latin1', 1, 4) === 'KPX'; if (!isK && !/\.pak$|\.obb$/.test(p)) continue; paks++;
      const rel = path.relative(f, p);
      try {
        const d = fs.readFileSync(p), es = parse(d), ext = {}; let b = 0;
        for (const e of es) { const x = path.extname(e.name); ext[x] = (ext[x] || 0) + 1; try { read(d, e); files++; } catch (err) { b++; if (b < 4) console.log('   BAD', e.name, err.message); } }
        bad += b; console.log(rel, 'v' + d[0] + '/' + d.readUInt32LE(4).toString(16), es.length, 'entries', b ? b + ' BAD' : 'ok', JSON.stringify(ext));
      } catch (err) { bad++; console.log(rel, 'FAILED', err.message); }
    }
    console.log(`TOTAL archives ${paks}, readable entries ${files}, problems ${bad}`);
  }
}
