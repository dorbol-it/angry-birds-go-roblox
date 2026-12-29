//! Track -> Roblox: export <track.stm> <texture root> <out dir> <name>
//! Writes <name>.glb (visual meshes, in studs, ready for Roblox axes) and <name>_data.luau (splines, helpers, collision, in GAME units).
//! Game axes are left-handed, Roblox and glTF are right-handed, so z is negated for everything that is placed in the world:
//!   stud = ((x - cx) * S, (y - cy) * S, -(z - cz) * S)
use abgtool::stm;
use std::collections::BTreeMap;
use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};

const S: f32 = 3.0; // studs per game unit
const MAX_STUDS: f32 = 1900.0; // Roblox parts stop at 2048
const MAX_TRIS: usize = 18000; // Roblox meshes stop at 20000

#[derive(Clone, Copy)]
struct Vx { p: [f32; 3], n: [f32; 3], uv: [f32; 2], c: [f32; 4] }
type Tri = [Vx; 3];

fn cross(a: [f32; 3], b: [f32; 3]) -> [f32; 3] { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
fn sub(a: [f32; 3], b: [f32; 3]) -> [f32; 3] { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
fn mix(a: &Vx, b: &Vx, k: f32) -> Vx {
    let mut o = *a;
    for i in 0..3 { o.p[i] += (b.p[i] - a.p[i]) * k; o.n[i] += (b.n[i] - a.n[i]) * k; }
    for i in 0..2 { o.uv[i] += (b.uv[i] - a.uv[i]) * k; }
    for i in 0..4 { o.c[i] += (b.c[i] - a.c[i]) * k; }
    o
}
fn bounds(t: &[Tri]) -> ([f32; 3], [f32; 3]) {
    let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
    for v in t.iter().flatten() { for k in 0..3 { lo[k] = lo[k].min(v.p[k]); hi[k] = hi[k].max(v.p[k]); } }
    (lo, hi)
}
/// Keep the part of each triangle on one side of the plane axis = at.
fn clip(t: &[Tri], ax: usize, at: f32, below: bool) -> Vec<Tri> {
    let mut out = vec![];
    let inside = |v: &Vx| if below { v.p[ax] <= at } else { v.p[ax] >= at };
    for tri in t {
        let mut poly: Vec<Vx> = Vec::with_capacity(4);
        for i in 0..3 {
            let (a, b) = (&tri[i], &tri[(i + 1) % 3]);
            if inside(a) { poly.push(*a) }
            if inside(a) != inside(b) && a.p[ax] != at && b.p[ax] != at { let mut m = mix(a, b, (at - a.p[ax]) / (b.p[ax] - a.p[ax])); m.p[ax] = at; poly.push(m) }
        }
        for k in 1..poly.len().max(2) - 1 {
            let n = cross(sub(poly[k].p, poly[0].p), sub(poly[k + 1].p, poly[0].p));
            if n[0] * n[0] + n[1] * n[1] + n[2] * n[2] > 1e-12 { out.push([poly[0], poly[k], poly[k + 1]]) }
        }
    }
    out
}
fn split(t: Vec<Tri>, out: &mut Vec<Vec<Tri>>) {
    if t.is_empty() { return }
    let (lo, hi) = bounds(&t);
    let ax = (0..3).max_by(|&a, &b| (hi[a] - lo[a]).total_cmp(&(hi[b] - lo[b]))).unwrap();
    let mid = (lo[ax] + hi[ax]) / 2.0;
    if hi[ax] - lo[ax] > MAX_STUDS { split(clip(&t, ax, mid, true), out); split(clip(&t, ax, mid, false), out); return }
    if t.len() > MAX_TRIS {
        // only too many triangles: share them out whole
        let (a, b): (Vec<Tri>, Vec<Tri>) = t.into_iter().partition(|t| t.iter().map(|v| v.p[ax]).sum::<f32>() / 3.0 < mid);
        if a.is_empty() || b.is_empty() { let mut a = a; a.extend(b); let k = a.len() / 2; let c = a.split_off(k); split(a, out); split(c, out) } else { split(a, out); split(b, out) }
        return;
    }
    out.push(t);
}
fn area(t: &[Tri]) -> f64 { t.iter().map(|t| { let n = cross(sub(t[1].p, t[0].p), sub(t[2].p, t[0].p)); ((n[0] * n[0] + n[1] * n[1] + n[2] * n[2]) as f64).sqrt() / 2.0 }).sum() }
fn b64(d: &[u8]) -> String {
    const A: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut s = String::with_capacity(d.len() * 4 / 3 + 4);
    for c in d.chunks(3) {
        let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32;
        for k in 0..4 { s.push(if k <= c.len() { A[(n >> (18 - 6 * k) & 63) as usize] as char } else { '=' }) }
    }
    s
}
fn find(root: &Path, stem: &str, near: &str) -> Option<PathBuf> {
    let (mut todo, mut best) = (vec![root.to_path_buf()], None);
    while let Some(d) = todo.pop() { for e in fs::read_dir(d).ok()?.flatten() { let p = e.path(); if p.is_dir() { todo.push(p) } else if p.file_stem().is_some_and(|s| s.eq_ignore_ascii_case(stem)) { if p.to_string_lossy().contains(near) { return Some(p) } best = Some(p) } } }
    best
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let s = stm::parse(&fs::read(&a[1]).unwrap()).unwrap();
    let theme = a[1].split(['/', '\\']).find(|p| p.starts_with("theme")).unwrap().to_string();
    let (out, name) = (Path::new(&a[3]), &a[4]);
    fs::create_dir_all(out).unwrap();
    // origin: middle of the collision surface, rounded so it is easy to read
    let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
    let col = s.collision_triangles();
    for t in &col { for p in t.v { for k in 0..3 { lo[k] = lo[k].min(p[k]); hi[k] = hi[k].max(p[k]); } } }
    let c = [((lo[0] + hi[0]) / 2.0).round(), ((lo[1] + hi[1]) / 2.0).round(), ((lo[2] + hi[2]) / 2.0).round()];
    let to = |p: [f32; 3]| [(p[0] - c[0]) * S, (p[1] - c[1]) * S, -(p[2] - c[2]) * S];
    // which way round are front faces? the road must face up
    let (mut up, mut down) = (0usize, 0usize);
    let meshes = s.meshes_for_quality(2);
    for m in &meshes { if s.materials[m.material].name.starts_with("ABG_ENV1_Track~") { for t in m.indices.chunks_exact(3) { let v = |i: usize| m.vertices[t[i] as usize].pos; let n = cross(sub(v(1), v(0)), sub(v(2), v(0))); if n[1] > 0.0 { up += 1 } else { down += 1 } } } }
    let swap = up > down; // negating z turns every triangle over, so faces that pointed up must be swapped back
    println!("road triangles in file order: up {up}, down {down}; swap winding {swap}");

    let (mut bin, mut views, mut acc, mut nodes, mut gm) = (Vec::<u8>::new(), String::new(), String::new(), String::new(), String::new());
    let (mut nview, mut nacc, mut nmesh) = (0usize, 0usize, 0usize);
    let mut texs: BTreeMap<String, usize> = BTreeMap::new();
    let (mut images, mut mats) = (String::new(), String::new());
    let mut view = |bin: &mut Vec<u8>, d: &[u8], target: u32| -> usize { while bin.len() % 4 != 0 { bin.push(0) } let _ = write!(views, "{}{{\"buffer\":0,\"byteOffset\":{},\"byteLength\":{}{}}}", if nview > 0 { "," } else { "" }, bin.len(), d.len(), if target > 0 { format!(",\"target\":{target}") } else { String::new() }); bin.extend_from_slice(d); nview += 1; nview - 1 };
    for (i, m) in s.materials.iter().enumerate() {
        let tex = m.textures.first().map(|t| t.trim_end_matches(".tex").to_lowercase());
        let ti = tex.as_ref().map(|t| *texs.entry(t.clone()).or_insert_with(|| {
            let p = find(Path::new(&a[2]), t, &theme).or_else(|| find(Path::new(&a[2].replace("187", "292")), t, &theme)).unwrap_or_else(|| panic!("texture {t} not found"));
            if !p.to_string_lossy().contains("187") { println!("V29 texture used: {t}") }
            let v = view(&mut bin, &fs::read(&p).unwrap(), 0);
            let n = images.matches("bufferView").count();
            let _ = write!(images, "{}{{\"name\":\"{t}\",\"mimeType\":\"image/png\",\"bufferView\":{v}}}", if n > 0 { "," } else { "" });
            n
        }));
        let low = m.name.to_lowercase();
        let mode = if low.contains("alpha") || low.contains("flag") { ",\"alphaMode\":\"MASK\",\"alphaCutoff\":0.5,\"doubleSided\":true" } else { "" };
        let _ = write!(mats, "{}{{\"name\":\"m{i:03}_{}\",\"pbrMetallicRoughness\":{{{}\"metallicFactor\":0,\"roughnessFactor\":1}}{mode}}}", if i > 0 { "," } else { "" }, m.name.replace(['~', '"', ' '], "_"), ti.map_or(String::new(), |t| format!("\"baseColorTexture\":{{\"index\":{t}}},")));
    }
    // "moving": only the scenery that the shaders move as a whole (crowd, signs, airships), one mesh per section, material and shake phase (vertex alpha);
    // <name>_moving.luau: middle in studs, kind, phase; ropes of tethered airships (alpha runs along them): alpha at the lower and upper end
    let moving = a.get(5).is_some_and(|x| x == "moving");
    let kind = |n: &str| -> Option<&'static str> { if n.contains("CrowdAnim") { Some("Crowd") } else if n.contains("AnimAirshipTethered") { Some("Tethered") } else if n.contains("AnimAirship") { Some("Airship") } else if n.contains("RimAnim") || n.contains("FogAnim") { Some("Sign") } else { None } };
    let mut list_out = String::new();
    let (mut total, mut a0, mut a1, mut verts, mut biggest) = (0usize, 0f64, 0f64, 0usize, 0f32);
    for m in &meshes {
        let k = kind(&s.materials[m.material].name);
        if moving && k.is_none() { continue }
        // smooth normals from the faces when the material stores none
        let mut nn = vec![[0f32; 3]; m.vertices.len()];
        let order = if swap { [0usize, 2, 1] } else { [0, 1, 2] };
        for t in m.indices.chunks_exact(3) { let i = order.map(|k| t[k] as usize); let p = i.map(|k| to(m.vertices[k].pos)); let n = cross(sub(p[1], p[0]), sub(p[2], p[0])); for k in i { for q in 0..3 { nn[k][q] += n[q] } } }
        let vx = |i: usize| { let v = &m.vertices[i]; Vx { p: to(v.pos), n: nn[i], uv: v.uv, c: v.color.map(|c| c as f32) } };
        let tris: Vec<Tri> = m.indices.chunks_exact(3).map(|t| order.map(|k| vx(t[k] as usize))).collect();
        a0 += area(&tris);
        let mut parts = vec![];
        let mut tags: Vec<String> = vec![];
        if moving {
            let mut groups: BTreeMap<i32, Vec<Tri>> = BTreeMap::new();
            for t in tris { let w = t.map(|v| v.c[3].round() as i32); groups.entry(if w.iter().max().unwrap() - w.iter().min().unwrap() > 2 { 999 } else { w[0] }).or_default().push(t); }
            for (w, t) in groups { let n = parts.len(); split(t, &mut parts); for _ in n..parts.len() { tags.push(format!("_w{w:03}")) } }
        } else { split(tris, &mut parts); }
        for (pi, part) in parts.iter().enumerate() {
            a1 += area(part);
            let mut map: BTreeMap<Vec<u32>, u32> = BTreeMap::new();
            let (mut vs, mut idx): (Vec<Vx>, Vec<u32>) = (vec![], vec![]);
            for v in part.iter().flatten() {
                let key: Vec<u32> = v.p.iter().chain(&v.uv).chain(&v.c).chain(&v.n).map(|f| f.to_bits()).collect();
                idx.push(*map.entry(key).or_insert_with(|| { vs.push(*v); vs.len() as u32 - 1 }));
            }
            let f = |it: &mut dyn Iterator<Item = f32>| it.flat_map(|x| x.to_le_bytes()).collect::<Vec<u8>>();
            let (l, h) = bounds(part);
            biggest = biggest.max((0..3).map(|k| h[k] - l[k]).fold(0.0, f32::max));
            // each mesh is stored around its own middle, the node carries the position
            let o = [(l[0] + h[0]) / 2.0, (l[1] + h[1]) / 2.0, (l[2] + h[2]) / 2.0];
            let vp = view(&mut bin, &f(&mut vs.iter().flat_map(|v| sub(v.p, o))), 34962);
            let vn = view(&mut bin, &f(&mut vs.iter().flat_map(|v| { let l = v.n.iter().map(|x| x * x).sum::<f32>().sqrt(); if l > 1e-9 { v.n.map(|x| x / l) } else { [0.0, 1.0, 0.0] } })), 34962);
            let vt = view(&mut bin, &f(&mut vs.iter().flat_map(|v| v.uv)), 34962);
            let vc = view(&mut bin, &vs.iter().flat_map(|v| v.c.map(|c| c.round() as u8)).collect::<Vec<u8>>(), 34962);
            let vi = view(&mut bin, &idx.iter().flat_map(|i| i.to_le_bytes()).collect::<Vec<u8>>(), 34963);
            let r = sub(l, o); let q = sub(h, o);
            let sep = if nacc > 0 { "," } else { "" };
            let n = vs.len();
            let _ = write!(acc, "{sep}{{\"bufferView\":{vp},\"componentType\":5126,\"count\":{n},\"type\":\"VEC3\",\"min\":{r:?},\"max\":{q:?}}},{{\"bufferView\":{vn},\"componentType\":5126,\"count\":{n},\"type\":\"VEC3\"}},{{\"bufferView\":{vt},\"componentType\":5126,\"count\":{n},\"type\":\"VEC2\"}},{{\"bufferView\":{vc},\"componentType\":5121,\"normalized\":true,\"count\":{n},\"type\":\"VEC4\"}},{{\"bufferView\":{vi},\"componentType\":5125,\"count\":{},\"type\":\"SCALAR\"}}", idx.len());
            let tag = tags.get(pi).cloned().unwrap_or_default();
            let id = format!("{}_s{}_m{:03}{tag}_p{pi}", m.section_name.replace(['.', ' ', '"'], "_"), m.submesh, m.material);
            if moving {
                let w = tag[2..].parse::<i32>().unwrap();
                // least squares of the alpha over the height
                let (mut n, mut sy, mut sw, mut syy, mut syw) = (0f32, 0f32, 0f32, 0f32, 0f32);
                for v in &vs { let (y, w) = (v.p[1] - o[1], v.c[3] / 255.0); n += 1.0; sy += y; sw += w; syy += y * y; syw += y * w; }
                let b = if w == 999 && syy * n - sy * sy > 1e-3 { (n * syw - sy * sw) / (n * syy - sy * sy) } else { 0.0 };
                let e = (sw - b * sy) / n;
                let h = (h[1] - l[1]) / 2.0;
                let _ = writeln!(list_out, "\t[\"{id}\"] = {{{:.3}, {:.3}, {:.3}, \"{}\", {:.4}{}}},", o[0], o[1], o[2], k.unwrap(), if w == 999 { (e - b * h).clamp(0.0, 1.0) } else { w as f32 / 255.0 }, if w == 999 { format!(", {:.4}", (e + b * h).clamp(0.0, 1.0)) } else { String::new() });
            }
            let sep = if nmesh > 0 { "," } else { "" };
            let _ = write!(gm, "{sep}{{\"name\":\"{id}\",\"primitives\":[{{\"attributes\":{{\"POSITION\":{nacc},\"NORMAL\":{},\"TEXCOORD_0\":{},\"COLOR_0\":{}}},\"indices\":{},\"material\":{}}}]}}", nacc + 1, nacc + 2, nacc + 3, nacc + 4, m.material);
            let _ = write!(nodes, "{sep}{{\"name\":\"{id}\",\"mesh\":{nmesh},\"translation\":{o:?}}}");
            nacc += 5; nmesh += 1; total += part.len(); verts += n;
        }
    }
    while bin.len() % 4 != 0 { bin.push(0) }
    let ntex = texs.len();
    let list = |f: &dyn Fn(usize) -> String, n: usize| (0..n).map(f).collect::<Vec<_>>().join(",");
    let mut json = format!("{{\"asset\":{{\"version\":\"2.0\",\"generator\":\"abg export\"}},\"scene\":0,\"scenes\":[{{\"nodes\":[{}]}}],\"nodes\":[{nodes}],\"meshes\":[{gm}],\"materials\":[{mats}],\"textures\":[{}],\"images\":[{images}],\"accessors\":[{acc}],\"bufferViews\":[{views}],\"buffers\":[{{\"byteLength\":{}}}]}}", list(&|i| i.to_string(), nmesh), list(&|i| format!("{{\"source\":{i}}}"), ntex), bin.len());
    while json.len() % 4 != 0 { json.push(' ') }
    let mut g = Vec::with_capacity(bin.len() + json.len() + 28);
    for x in [0x46546C67u32, 2, (28 + json.len() + bin.len()) as u32, json.len() as u32, 0x4E4F534A] { g.extend_from_slice(&x.to_le_bytes()) }
    g.extend_from_slice(json.as_bytes());
    for x in [bin.len() as u32, 0x004E4942] { g.extend_from_slice(&x.to_le_bytes()) }
    g.extend_from_slice(&bin);
    fs::write(out.join(format!("{name}.glb")), &g).unwrap();
    println!("{name}.glb {:.1} MB: {nmesh} meshes from {}, {total} triangles, {verts} vertices, {ntex} textures, biggest side {biggest:.0} studs, area kept {:.5}", g.len() as f64 / 1e6, meshes.len(), a1 / a0);

    if moving { println!("{} moving parts", list_out.lines().count()); fs::write(out.join(format!("{name}_moving.luau")), list_out).unwrap(); return }
    // data in game units
    let mut l = format!("-- Generated by tools/abgtool export from the original 1.8.7 {}. Do not edit.\n-- Everything is in game units and game axes. To place in the world: ((x-cx)*S, (y-cy)*S, -(z-cz)*S)\nlocal T = {{}}\nT.StudsPerUnit = {S}\nT.Origin = {{{}, {}, {}}}\nT.Splines = {{\n", a[1].replace('\\', "/"), c[0], c[1], c[2]);
    for sp in &s.pvs.splines {
        let _ = writeln!(l, "\t[\"{}\"] = {{ -- x, y, z, up x, up y, up z, [3], half width left, half width right, [6]", sp.name);
        for (i, p) in sp.points.iter().enumerate() { let e = sp.extra.get(i).copied().unwrap_or_default(); let _ = writeln!(l, "\t\t{{{}, {}, {}, {}, {}, {}, {}, {}, {}, {}}},", p[0], p[1], p[2], e[0], e[1], e[2], e[3], e[4], e[5], e[6].to_bits() as i32); }
        l.push_str("\t},\n");
    }
    l.push_str("}\nT.Helpers = { -- name, 4x4 matrix (rows, translation last)\n");
    for h in &s.pvs.helpers { let _ = writeln!(l, "\t{{\"{}\", {}}},", h.name, h.matrix.iter().map(|x| x.to_string()).collect::<Vec<_>>().join(", ")); }
    l.push_str("}\nreturn T\n");
    fs::write(out.join(format!("{name}_data.luau")), &l).unwrap();
    // collision: base64 of f32 positions, u16 indices, u8 surface ids
    let mut map: BTreeMap<[u32; 3], u16> = BTreeMap::new();
    let (mut pos, mut idx, mut sur) = (vec![], vec![], vec![]);
    for t in &col { for p in t.v { let k = p.map(f32::to_bits); let n = map.len(); let i = *map.entry(k).or_insert_with(|| { pos.extend(p.iter().flat_map(|x| x.to_le_bytes())); u16::try_from(n).expect("too many collision vertices") }); idx.extend(i.to_le_bytes()); } sur.push(t.material as u8); }
    let chunks = |s: String| s.as_bytes().chunks(190_000).map(|c| String::from_utf8_lossy(c).into_owned()).collect::<Vec<_>>();
    for (k, d) in [("positions", b64(&pos)), ("indices", b64(&idx)), ("surfaces", b64(&sur))] {
        for (i, c) in chunks(d).iter().enumerate() { fs::write(out.join(format!("{name}_col_{k}_{i}.luau")), format!("return \"{c}\"\n")).unwrap(); }
    }
    println!("collision: {} vertices, {} triangles; origin {c:?}; {} splines, {} helpers", map.len(), col.len(), s.pvs.splines.len(), s.pvs.helpers.len());
}
