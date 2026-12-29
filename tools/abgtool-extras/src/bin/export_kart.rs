//! Kart -> Roblox: export_kart <data root, e.g. extracted/187> <texture root> <theme> <kart> <character stem> <animation prefix> <out dir>
//! Writes <kart>.glb (studs, Roblox axes) and <kart>_model.luau (centres of every mesh, hubs, collision hull; game units and axes).
//! character stem "-": no driver, only the seat. Other uses: export_kart props <texture root> <name> <out dir> <mesh>=<file.xgm> ...
//! and export_kart drivers <data root> <texture root> <name> <out dir> <mesh>=<character stem>:<animation without .xga> ... (each driver relative to its seat point)
//! Meshes: Body<n> (the chassis, one per texture), BodyOutline, Part_<name><n> and Part_<name>Outline (parts that can break off, in kart space), WheelFront<n>, WheelFrontOutline, WheelRear<n>, WheelRearOutline, Driver<n>.
use abgtool::{anim, skin, xgm};
use std::collections::BTreeMap;
use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};

const S: f32 = 3.0;
type V3 = [f32; 3];
#[derive(Clone, Copy)]
struct Vx { p: V3, n: V3, uv: [f32; 2], c: [u8; 4] }
type M4 = [f32; 16]; // column vectors, column major
fn mul(a: &M4, b: &M4) -> M4 { let mut r = [0.0; 16]; for c in 0..4 { for w in 0..4 { r[c * 4 + w] = (0..4).map(|k| a[k * 4 + w] * b[c * 4 + k]).sum(); } } r }
fn pt(m: &M4, p: V3) -> V3 { [0, 1, 2].map(|i| m[i] * p[0] + m[4 + i] * p[1] + m[8 + i] * p[2] + m[12 + i]) }
fn dir(m: &M4, p: V3) -> V3 { [0, 1, 2].map(|i| m[i] * p[0] + m[4 + i] * p[1] + m[8 + i] * p[2]) }
fn node_m(n: &xgm::Node) -> M4 { skin::trs_matrix(n.scale, n.rotation_engine, n.position) }
/// inverse of T*R*S
fn node_inv(n: &xgm::Node) -> M4 {
    let q = n.rotation_engine; let r = skin::trs_matrix([1.0; 3], [-q[0], -q[1], -q[2], q[3]], [0.0; 3]);
    let s = skin::trs_matrix(n.scale.map(|x| 1.0 / x), [0.0, 0.0, 0.0, 1.0], [0.0; 3]);
    let t = skin::trs_matrix([1.0; 3], [0.0, 0.0, 0.0, 1.0], n.position.map(|x| -x));
    mul(&s, &mul(&r, &t))
}
fn cross(a: V3, b: V3) -> V3 { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
fn sub(a: V3, b: V3) -> V3 { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
fn dot(a: V3, b: V3) -> f32 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }

// A vertex colour of 0, 0, 0, 0 means "not set" (most of Stella): white, not black.
/// name -> texture -> triangles (game axes)
#[derive(Default)]
struct Out { m: BTreeMap<String, BTreeMap<String, Vec<[Vx; 3]>>> }
impl Out {
    /// `pose` gives the position and normal of a vertex in kart space
    fn add(&mut self, name: &str, x: &xgm::Xgm, vote: Option<bool>, pose: &dyn Fn(&xgm::Mesh, usize) -> (V3, V3)) -> bool {
        let mut flip = vote;
        for m in &x.meshes {
            let subs: Vec<(usize, usize, Option<usize>)> = if m.submeshes.is_empty() { vec![(0, m.indices.len(), Some(0))] } else { m.submeshes.iter().map(|s| (s.first_index as usize, 3 * s.tri_count as usize, s.material)).collect() };
            let v: Vec<(V3, V3)> = (0..m.positions.len()).map(|i| pose(m, i)).collect();
            if flip.is_none() { // which way round are the triangles? ask the stored normals (measured in the mirrored, right-handed space)
                let w: f32 = m.indices.chunks_exact(3).map(|t| { let z = |p: V3| [p[0], p[1], -p[2]]; let q = [0, 1, 2].map(|k| z(v[t[k] as usize].0)); dot(cross(sub(q[1], q[0]), sub(q[2], q[0])), z(v[t[0] as usize].1)).signum() }).sum();
                println!("  {name}: {:.0}% of triangles agree with their normals", 50.0 + 50.0 * w / (m.indices.len() / 3) as f32);
                flip = Some(w < 0.0);
            }
            for (first, count, mat) in subs {
                let tex = if m.uvs.is_empty() { String::new() } else { mat.and_then(|i| x.materials.get(i)).and_then(|q| q.textures.iter().find(|t| t.0 == 0)).map(|t| t.1.to_lowercase().trim_end_matches(".tga").trim_end_matches(".png").to_string()).unwrap_or_default() };
                let list = self.m.entry(name.into()).or_default().entry(tex).or_default();
                for t in m.indices[first..first + count].chunks_exact(3) {
                    let f = |i: u16| { let i = i as usize; Vx { p: v[i].0, n: v[i].1, uv: m.uvs.get(i).copied().unwrap_or([0.0; 2]), c: m.colors.get(i).copied().filter(|c| *c != [0; 4]).unwrap_or([255; 4]) } };
                    list.push(if flip.unwrap() { [f(t[0]), f(t[2]), f(t[1])] } else { [f(t[0]), f(t[1]), f(t[2])] });
                }
            }
        }
        flip.unwrap_or(false)
    }
}
fn find(root: &Path, stem: &str, near: &str) -> Option<PathBuf> {
    let (mut todo, mut best) = (vec![root.to_path_buf()], None);
    while let Some(d) = todo.pop() { for e in fs::read_dir(d).ok()?.flatten() { let p = e.path(); if p.is_dir() { todo.push(p) } else if p.file_stem().is_some_and(|s| s.eq_ignore_ascii_case(stem)) { if p.to_string_lossy().contains(near) { return Some(p) } best = Some(p) } } }
    best
}
fn load(p: &Path) -> xgm::Xgm { xgm::parse(&fs::read(p).unwrap_or_else(|e| panic!("{}: {e}", p.display()))).unwrap() }

fn write_glb(o: &Out, texroot: &Path, near: &str, out: &Path, name0: &str, lua: &mut String) {
    let (mut bin, mut views, mut acc, mut nodes, mut gm, mut mats_j, mut images, mut texs) = (Vec::<u8>::new(), vec![], vec![], vec![], vec![], vec![], vec![], vec![]);
    let mut put = |bin: &mut Vec<u8>, d: &[u8]| { while bin.len() % 4 != 0 { bin.push(0) } views.push(format!("{{\"buffer\":0,\"byteOffset\":{},\"byteLength\":{}}}", bin.len(), d.len())); bin.extend_from_slice(d); views.len() - 1 };
    let (mut spread, mut total) = (0.0f32, 0usize);
    for (name, by) in &o.m {
        for (k, (tex, tris)) in by.iter().enumerate() {
            let id = if name.ends_with("Outline") { name.clone() } else { format!("{name}{}", k + 1) };
            let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
            for v in tris.iter().flatten() { for q in 0..3 { lo[q] = lo[q].min(v.p[q]); hi[q] = hi[q].max(v.p[q]); } }
            let c = [0, 1, 2].map(|q| (lo[q] + hi[q]) / 2.0);
            let _ = writeln!(lua, "\t\t{id} = {{{}, {}, {}}},", c[0], c[1], c[2]);
            let mut map: BTreeMap<Vec<u32>, u32> = BTreeMap::new();
            let (mut vs, mut idx): (Vec<Vx>, Vec<u32>) = (vec![], vec![]);
            for v in tris.iter().flatten() { let key: Vec<u32> = v.p.iter().chain(&v.n).chain(&v.uv).map(|f| f.to_bits()).chain([u32::from_le_bytes(v.c)]).collect(); idx.push(*map.entry(key).or_insert_with(|| { vs.push(*v); vs.len() as u32 - 1 })); }
            let f = |it: Vec<f32>| it.iter().flat_map(|x| x.to_le_bytes()).collect::<Vec<u8>>();
            let stud = |p: V3| [(p[0] - c[0]) * S, (p[1] - c[1]) * S, -(p[2] - c[2]) * S];
            let h = [0, 1, 2].map(|q| (hi[q] - lo[q]) / 2.0 * S);
            let ids = [put(&mut bin, &f(vs.iter().flat_map(|v| stud(v.p)).collect())), put(&mut bin, &f(vs.iter().flat_map(|v| { let l = dot(v.n, v.n).sqrt().max(1e-9); [v.n[0] / l, v.n[1] / l, -v.n[2] / l] }).collect())), put(&mut bin, &f(vs.iter().flat_map(|v| v.uv).collect())), put(&mut bin, &vs.iter().flat_map(|v| v.c).collect::<Vec<u8>>()), put(&mut bin, &idx.iter().flat_map(|i| i.to_le_bytes()).collect::<Vec<u8>>())];
            let n = vs.len(); let b = acc.len();
            acc.push(format!("{{\"bufferView\":{},\"componentType\":5126,\"count\":{n},\"type\":\"VEC3\",\"min\":{:?},\"max\":{h:?}}}", ids[0], h.map(|x| -x)));
            acc.push(format!("{{\"bufferView\":{},\"componentType\":5126,\"count\":{n},\"type\":\"VEC3\"}}", ids[1]));
            acc.push(format!("{{\"bufferView\":{},\"componentType\":5126,\"count\":{n},\"type\":\"VEC2\"}}", ids[2]));
            acc.push(format!("{{\"bufferView\":{},\"componentType\":5121,\"normalized\":true,\"count\":{n},\"type\":\"VEC4\"}}", ids[3]));
            acc.push(format!("{{\"bufferView\":{},\"componentType\":5125,\"count\":{},\"type\":\"SCALAR\"}}", ids[4], idx.len()));
            let ti = (!tex.is_empty()).then(|| texs.iter().position(|t| t == tex).unwrap_or_else(|| {
                // in neither version of the game: the balloon of the champion Bubbles gets the red one of the same set
                let name = if tex == "bubbles_baloon" { "red_baloon_body" } else { tex.as_str() };
                let p = find(texroot, name, near).unwrap_or_else(|| panic!("texture {tex} not found"));
                let v = put(&mut bin, &fs::read(p).unwrap());
                images.push(format!("{{\"name\":\"{tex}\",\"mimeType\":\"image/png\",\"bufferView\":{v}}}")); texs.push(tex.clone()); texs.len() - 1
            }));
            mats_j.push(format!("{{\"name\":\"{id}\",\"pbrMetallicRoughness\":{{{}\"metallicFactor\":0,\"roughnessFactor\":1}}}}", ti.map_or(String::new(), |t| format!("\"baseColorTexture\":{{\"index\":{t}}},"))));
            gm.push(format!("{{\"name\":\"{id}\",\"primitives\":[{{\"attributes\":{{\"POSITION\":{b},\"NORMAL\":{},\"TEXCOORD_0\":{},\"COLOR_0\":{}}},\"indices\":{},\"material\":{}}}]}}", b + 1, b + 2, b + 3, b + 4, mats_j.len() - 1));
            // spread the pieces out so the importer cannot confuse them; the game places them from Centres
            nodes.push(format!("{{\"name\":\"{id}\",\"mesh\":{},\"translation\":[{spread},0,0]}}", gm.len() - 1));
            spread += 20.0; total += tris.len();
            println!("  {id}: {} triangles, texture {tex:?}, size {:?}", tris.len(), h.map(|x| (x * 2.0 / S * 100.0).round() / 100.0));
        }
    }
    lua.push_str("\t},\n");
    while bin.len() % 4 != 0 { bin.push(0) }
    let mut j = format!("{{\"asset\":{{\"version\":\"2.0\"}},\"scene\":0,\"scenes\":[{{\"nodes\":[{}]}}],\"nodes\":[{}],\"meshes\":[{}],\"materials\":[{}],\"textures\":[{}],\"images\":[{}],\"accessors\":[{}],\"bufferViews\":[{}],\"buffers\":[{{\"byteLength\":{}}}]}}", (0..nodes.len()).map(|i| i.to_string()).collect::<Vec<_>>().join(","), nodes.join(","), gm.join(","), mats_j.join(","), (0..texs.len()).map(|i| format!("{{\"source\":{i}}}")).collect::<Vec<_>>().join(","), images.join(","), acc.join(","), views.join(","), bin.len());
    while j.len() % 4 != 0 { j.push(' ') }
    let mut g = vec![];
    for x in [0x46546C67u32, 2, (28 + j.len() + bin.len()) as u32, j.len() as u32, 0x4E4F534A] { g.extend(x.to_le_bytes()) }
    g.extend(j.as_bytes()); for x in [bin.len() as u32, 0x004E4942] { g.extend(x.to_le_bytes()) } g.extend(&bin);
    fs::write(out.join(format!("{name0}.glb")), &g).unwrap();
    println!("{name0}.glb {} KB, {} meshes, {total} triangles, {} textures", g.len() / 1024, gm.len(), texs.len());
}

/// distance from a point to a triangle
fn to_tri(p: V3, t: &[Vx; 3]) -> f32 {
    let (a, b, c) = (t[0].p, t[1].p, t[2].p);
    let (ab, ac, ap) = (sub(b, a), sub(c, a), sub(p, a));
    let (d1, d2) = (dot(ab, ap), dot(ac, ap));
    let len = |q: V3| { let d = sub(p, q); dot(d, d).sqrt() };
    let along = |a: V3, d: V3, k: f32| [a[0] + d[0] * k, a[1] + d[1] * k, a[2] + d[2] * k];
    if d1 <= 0.0 && d2 <= 0.0 { return len(a) }
    let bp = sub(p, b); let (d3, d4) = (dot(ab, bp), dot(ac, bp));
    if d3 >= 0.0 && d4 <= d3 { return len(b) }
    let vc = d1 * d4 - d3 * d2; if vc <= 0.0 && d1 >= 0.0 && d3 <= 0.0 { return len(along(a, ab, d1 / (d1 - d3))) }
    let cp = sub(p, c); let (d5, d6) = (dot(ab, cp), dot(ac, cp));
    if d6 >= 0.0 && d5 <= d6 { return len(c) }
    let vb = d5 * d2 - d1 * d6; if vb <= 0.0 && d2 >= 0.0 && d6 <= 0.0 { return len(along(a, ac, d2 / (d2 - d6))) }
    let va = d3 * d6 - d5 * d4; if va <= 0.0 && d4 - d3 >= 0.0 && d5 - d6 >= 0.0 { return len(along(b, sub(c, b), (d4 - d3) / ((d4 - d3) + (d5 - d6)))) }
    let d = 1.0 / (va + vb + vc); len(along(along(a, ab, vb * d), ac, vc * d))
}

/// the driver in the first frame of the driving animation; positions relative to its own seat point, or seated when a seat is given
macro_rules! driver { ($o:expr, $name:expr, $model:expr, $clip:expr, $seat:expr) => {{
    let (model, seat): (&xgm::Xgm, Option<&M4>) = ($model, $seat);
    let rig = skin::Rig::new(&model.skeletons[0]);
    let mats = rig.skin_matrices(&rig.world(&rig.pose($clip, 0.0)));
    let own = model.nodes.iter().find(|q| q.name.eq_ignore_ascii_case("attach_1")).map(node_inv).unwrap_or([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0]);
    let l = seat.map_or(own, |s| mul(s, &own));
    $o.add($name, model, None, &|m, i| {
        let (p, n) = skin::skin_vertex(m, i, &mats);
        let (p, n) = match &m.anim_matrix { None => (p, n), Some(k) => (pt(k, p), dir(k, n)) };
        (pt(&l, [p[0], p[2], p[1]]), dir(&l, [n[0], n[2], n[1]])) // characters are stored Z up
    });
}}; }

fn main() {
    let a: Vec<String> = std::env::args().collect();
    if a[1] == "prop" { // export_kart prop <file.xgm> <texture root> <texture folder hint> <name> <out dir>: one plain model, centred the same way
        let mut o = Out::default();
        o.add("Mesh", &load(Path::new(&a[2])), None, &|m, i| (match &m.anim_matrix { None => m.positions[i], Some(k) => pt(k, m.positions[i]) }, match &m.anim_matrix { None => m.normals[i], Some(k) => dir(k, m.normals[i]) }));
        fs::create_dir_all(&a[6]).unwrap();
        let mut lua = format!("-- Generated by tools/abgtool export_kart from the original 1.8.7 {}. Do not edit.\nreturn {{\n\tCentres = {{\n", a[5]);
        write_glb(&o, Path::new(&a[3]), &a[4], Path::new(&a[6]), &a[5], &mut lua);
        lua.push_str("}\n");
        fs::write(Path::new(&a[6]).join(format!("{}_model.luau", a[5])), lua).unwrap();
        return;
    }
    if a[1] == "nodes" { // export_kart nodes <file.xgm> ...: the named points of a model (cameras, nests) and the size of its meshes
        for f in &a[2..] {
            let x = load(Path::new(f));
            for n in &x.nodes { let p = n.position; let q = n.rotation_engine; println!("{} {} {} {} {} {} {} {}", n.name, p[0], p[1], p[2], q[0], q[1], q[2], q[3]); }
            for m in &x.meshes { println!("mesh {:?} tris {} subs {} box {:?} {:?} anim {}", m.name, m.indices.len() / 3, m.submeshes.len(), m.bbox_min, m.bbox_max, m.anim_matrix.is_some()); }
        }
        return;
    }
    if a[1] == "parts" { // export_kart parts <texture root> <name> <out dir> <mesh>=<file.xgm> ...: every mesh of a model for itself, as <mesh>_<number>_
        let (tex, name, out) = (Path::new(&a[2]), &a[3], Path::new(&a[4]));
        fs::create_dir_all(out).unwrap();
        let mut o = Out::default();
        for arg in &a[5..] {
            let (mesh, what) = arg.split_once('=').unwrap();
            for i in 0..load(Path::new(what)).meshes.len() {
                let mut x = load(Path::new(what));
                x.meshes = vec![x.meshes.remove(i)];
                o.add(&format!("{mesh}_{}_", i + 1), &x, None, &|m, i| (match &m.anim_matrix { None => m.positions[i], Some(k) => pt(k, m.positions[i]) }, match &m.anim_matrix { None => m.normals[i], Some(k) => dir(k, m.normals[i]) }));
            }
        }
        let mut lua = format!("-- Generated by tools/abgtool export_kart parts from original 1.8.7 models. Do not edit.\nreturn {{\n\tCentres = {{\n");
        write_glb(&o, tex, "textures", out, name, &mut lua);
        lua.push_str("}\n");
        fs::write(out.join(format!("{name}_model.luau")), lua).unwrap();
        return;
    }
    if a[1] == "props" || a[1] == "drivers" {
        let d = (a[1] == "drivers") as usize;
        let (tex, name, out) = (Path::new(&a[2 + d]), &a[3 + d], Path::new(&a[4 + d]));
        fs::create_dir_all(out).unwrap();
        let mut o = Out::default();
        let mut extra = String::from("\tRadius = {\n");
        for arg in &a[5 + d..] {
            let (mesh, what) = arg.split_once('=').unwrap();
            if d == 0 {
                let x = load(Path::new(what));
                o.add(mesh, &x, None, &|m, i| (match &m.anim_matrix { None => m.positions[i], Some(k) => pt(k, m.positions[i]) }, match &m.anim_matrix { None => m.normals[i], Some(k) => dir(k, m.normals[i]) }));
                let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]); // half the diagonal of the box (CXGSModel::InitModel)
                for m in &x.meshes { for p in &m.positions { let p = match &m.anim_matrix { None => *p, Some(k) => pt(k, *p) }; for q in 0..3 { lo[q] = lo[q].min(p[q]); hi[q] = hi[q].max(p[q]); } } }
                let r = dot(sub(hi, lo), sub(hi, lo)).sqrt() / 2.0;
                let _ = writeln!(extra, "\t\t{mesh} = {r},");
            } else {
                let (stem, clip) = what.split_once(':').unwrap();
                let root = Path::new(&a[2]);
                let model = load(&root.join(format!("characters/models/{stem}_l02.xgm")));
                let clip = anim::parse(&fs::read(root.join(format!("characters/animation/{clip}.xga"))).unwrap()).unwrap();
                driver!(&mut o, mesh, &model, &clip, None);
            }
        }
        let mut lua = format!("-- Generated by tools/abgtool export_kart {} from original 1.8.7 models. Do not edit.\nreturn {{\n\tCentres = {{\n", a[1]);
        write_glb(&o, tex, "textures", out, name, &mut lua);
        if d == 0 { lua.push_str(&extra); lua.push_str("\t},\n"); }
        lua.push_str("}\n");
        fs::write(out.join(format!("{name}_model.luau")), lua).unwrap();
        return;
    }
    let (root, theme, kart, bird, prefix, out) = (Path::new(&a[1]), &a[3], &a[4], &a[5], &a[6], Path::new(&a[7]));
    fs::create_dir_all(out).unwrap();
    let dirp = root.join("cars").join(theme).join("cargeom").join(kart);
    let get = |n: &str| load(&dirp.join(format!("{n}_l02.xgm")));
    let has = |n: &str| dirp.join(format!("{n}_l02.xgm")).is_file();
    let chassis = get("chassis");
    let node = |x: &xgm::Xgm, n: &str| x.nodes.iter().find(|q| q.name.eq_ignore_ascii_case(n)).cloned();
    let mut o = Out::default();
    // outlines are black shells seen from the inside: their triangles go the other way round (!flip)
    let plain = |m: &xgm::Mesh, i: usize| (match &m.anim_matrix { None => m.positions[i], Some(k) => pt(k, m.positions[i]) }, match &m.anim_matrix { None => m.normals[i], Some(k) => dir(k, m.normals[i]) });
    let flip = o.add("Body", &chassis, None, &plain);
    if has("chassis_outline") { o.add("BodyOutline", &get("chassis_outline"), Some(!flip), &plain); }
    // body parts on their attach points
    let mut stems: Vec<String> = fs::read_dir(&dirp).unwrap().flatten().filter_map(|e| e.file_name().to_str()?.strip_suffix("_l02.xgm").map(String::from)).filter(|n| !n.ends_with("_outline") && !n.starts_with("chassis") && !n.starts_with("wheel")).collect();
    stems.sort();
    let mut parts = String::new();
    for s in &stems {
        let part = get(s);
        for k in 1..=4 {
            let (Some(at), Some(own)) = (node(&chassis, &format!("attach_{s}_{k}")), node(&part, &format!("attach_{k}")).or(node(&part, "attach_1"))) else { continue };
            let l = mul(&node_m(&at), &node_inv(&own));
            let on = |m: &xgm::Mesh, i: usize| { let (p, n) = plain(m, i); (pt(&l, p), dir(&l, n)) };
            o.add(&format!("Part_{s}_"), &part, Some(flip), &on);
            if has(&format!("{s}_outline")) { o.add(&format!("Part_{s}_Outline"), &get(&format!("{s}_outline")), Some(!flip), &on); }
            let _ = write!(parts, "\t\t{s} = {{");
            for j in 1..=4 { if let Some(q) = node(&chassis, &format!("attach_{s}_{j}")) { let _ = write!(parts, "{{{}, {}, {}}}, ", q.position[0], q.position[1], q.position[2]); } }
            parts.push_str("},\n");
            println!("  part {s} on attach_{s}_{k}");
            break; // _2, _3 ... are further fixing points of the same part, not more parts
        }
    }
    // some parts have no outline of their own: it is part of the outline of the chassis. Every triangle there goes to what it lies closest to.
    let bare: Vec<String> = stems.iter().filter(|s| !has(&format!("{s}_outline")) && o.m.contains_key(&format!("Part_{s}_"))).cloned().collect();
    if !bare.is_empty() && o.m.contains_key("BodyOutline") { // the pig rally kart has no outlines at all
        let near = |o: &Out, name: &str, p: V3| o.m[name].values().flatten().map(|t| to_tri(p, t)).fold(f32::MAX, f32::min);
        let shell = o.m.remove("BodyOutline").unwrap();
        for (tex, tris) in shell { for t in tris {
            let mid = [0, 1, 2].map(|q| (t[0].p[q] + t[1].p[q] + t[2].p[q]) / 3.0);
            let (mut best, mut to) = (near(&o, "Body", mid), String::from("BodyOutline"));
            for s in &bare { let d = near(&o, &format!("Part_{s}_"), mid); if d < best { best = d; to = format!("Part_{s}_Outline"); } }
            o.m.entry(to).or_default().entry(tex.clone()).or_default().push(t);
        } }
        println!("  outline shared out to {bare:?}");
    }
    for (w, n) in [("wheelfront", "WheelFront"), ("wheelrear", "WheelRear")] {
        o.add(n, &get(w), Some(flip), &plain);
        if has(&format!("{w}_outline")) { o.add(&format!("{n}Outline"), &get(&format!("{w}_outline")), Some(!flip), &plain); }
    }
    let seat = node(&chassis, "attach_pilot_1").expect("no seat");
    if bird != "-" {
        let model = load(&root.join(format!("characters/models/{bird}_l02.xgm")));
        let clip = anim::parse(&fs::read(root.join(format!("characters/animation/{prefix}/{prefix}_raceidle1.xga"))).unwrap()).unwrap();
        driver!(&mut o, "Driver", &model, &clip, Some(&node_m(&seat)));
    }

    // ---- write
    let mut lua = format!("-- Generated by tools/abgtool export_kart from the original 1.8.7 {kart} and {bird}. Do not edit.\n-- Game units and game axes: x = right, y = up, z = forward.\nreturn {{\n\tCentres = {{ -- middle of every mesh in kart space (wheels: in wheel space, unit diameter)\n");
    write_glb(&o, Path::new(&a[2]), theme, out, kart, &mut lua);
    for (n, k) in [("FrontHub", "front_left_wheel"), ("RearHub", "rear_left_wheel")] { let p = node(&chassis, k).expect("hub").position; let _ = writeln!(lua, "\t{n} = {{{}, {}, {}}}, -- the other wheel is mirrored in x", p[0], p[1], p[2]); }
    let m = node_m(&seat);
    let _ = writeln!(lua, "\tSeat = {{{{{}, {}, {}}}, {{{}, {}, {}}}, {{{}, {}, {}}}, {{{}, {}, {}}}}}, -- position, right, up, forward", m[12], m[13], m[14], m[0], m[1], m[2], m[4], m[5], m[6], m[8], m[9], m[10]);
    let _ = write!(lua, "\tParts = {{ -- where every body part is fixed to the chassis\n{parts}\t}},\n");
    // collision hull: chunk 0x2B holds the corners of every hull of the file in order, chunk 0x2A the corner count and first corner of each; some files have the hull for the shadow first
    let raw = fs::read(dirp.join("chassis_full_l02.xgm")).or_else(|_| fs::read(dirp.join("chassis_l02.xgm"))).unwrap(); // the pig rally kart has only the plain one
    let u = |o: usize| u32::from_le_bytes(raw[o..o + 4].try_into().unwrap());
    let (mut at, mut verts, mut first) = (u(4) as usize, vec![], None);
    while at + 8 <= raw.len() { let (id, sz) = (u(at) & 0xffff, u(at + 4) as usize); if id == 0x2B { for k in 0..(sz - 8) / 12 { verts.push([0, 1, 2].map(|q| f32::from_bits(u(at + 8 + 12 * k + 4 * q)))); } } if id == 0x2A { let name: String = raw[at + 0x38..at + 0x58].iter().take_while(|b| **b != 0).map(|b| *b as char).collect(); println!("  hull {name:?}: {} corners", u(at + 8) & 0xffff); if name == "collision" { first = Some(((u(at + 8) & 0xffff) as usize, u(at + 12) as usize)); } } if id == 0x16 || sz < 8 { break } at += sz; }
    let (n, from) = first.expect("no collision hull");
    lua.push_str("\tHull = { -- corners of the original convex collision hull\n");
    for v in &verts[from..from + n] { let _ = writeln!(lua, "\t\t{{{}, {}, {}}},", v[0], v[1], v[2]); }
    lua.push_str("\t},\n}\n");
    fs::write(out.join(format!("{kart}_model.luau")), lua).unwrap();
}
