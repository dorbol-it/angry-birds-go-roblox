//! chars <data root> <xml root> <texture root> <out dir> <file name> <mesh name>=<character stem>=<animation xml stem> ...
//! Skinned models of the characters for Roblox (<file name>.glb) and their movements (birdanims_<mesh name>*.luau, for tools/pack_data.js).
//! Roblox bones cannot stretch, so every bone gets the turn of its original skin matrix and the place of the middle of the vertices it moves.
//! Bones lie flat below the model, unturned, each in the middle of its vertices. The movements are stored as `Bone.Transform` values (studs, 15 per second).
use abgtool::{anim, skin, xgm};
use std::{collections::BTreeMap, fmt::Write, fs, path::{Path, PathBuf}};
type M4 = skin::M4;
type V3 = [f32; 3];
const S: f32 = 3.0; // studs per game unit
const RATE: f32 = 15.0;
const ONE: M4 = [1., 0., 0., 0., 0., 1., 0., 0., 0., 0., 1., 0., 0., 0., 0., 1.];
fn mul(a: &M4, b: &M4) -> M4 { let mut r = [0.0; 16]; for c in 0..4 { for w in 0..4 { r[c * 4 + w] = (0..4).map(|k| a[k * 4 + w] * b[c * 4 + k]).sum(); } } r }
fn pt(m: &M4, p: V3) -> V3 { [0, 1, 2].map(|r| m[r] * p[0] + m[4 + r] * p[1] + m[8 + r] * p[2] + m[12 + r]) }
fn dir(m: &M4, p: V3) -> V3 { [0, 1, 2].map(|r| m[r] * p[0] + m[4 + r] * p[1] + m[8 + r] * p[2]) }
fn sub(a: V3, b: V3) -> V3 { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
fn cross(a: V3, b: V3) -> V3 { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
fn dot(a: V3, b: V3) -> f32 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
/// inverse of an affine matrix
fn inv(m: &M4) -> M4 {
    let c = [[m[0], m[1], m[2]], [m[4], m[5], m[6]], [m[8], m[9], m[10]]];
    let r = [cross(c[1], c[2]), cross(c[2], c[0]), cross(c[0], c[1])];
    let d = dot(c[0], r[0]);
    let mut o = ONE;
    for i in 0..3 { for k in 0..3 { o[k * 4 + i] = r[i][k] / d; } }
    let t = dir(&o, [m[12], m[13], m[14]]);
    for q in 0..3 { o[12 + q] = -t[q]; }
    o
}
/// the nearest pure turn (polar decomposition), as a quaternion x y z w with w >= 0
fn turn(m: &M4) -> [f32; 4] {
    let mut a = *m;
    for q in 12..15 { a[q] = 0.0; }
    for _ in 0..20 {
        let i = inv(&a);
        let mut n = ONE;
        for c in 0..3 { for r in 0..3 { n[c * 4 + r] = 0.5 * (a[c * 4 + r] + i[r * 4 + c]); } }
        a = n;
    }
    let e = |r: usize, c: usize| a[c * 4 + r];
    let t = e(0, 0) + e(1, 1) + e(2, 2);
    let q = if t > 0.0 {
        let s = (t + 1.0).sqrt() * 2.0;
        [(e(2, 1) - e(1, 2)) / s, (e(0, 2) - e(2, 0)) / s, (e(1, 0) - e(0, 1)) / s, s / 4.0]
    } else if e(0, 0) > e(1, 1) && e(0, 0) > e(2, 2) {
        let s = (1.0 + e(0, 0) - e(1, 1) - e(2, 2)).sqrt() * 2.0;
        [s / 4.0, (e(0, 1) + e(1, 0)) / s, (e(0, 2) + e(2, 0)) / s, (e(2, 1) - e(1, 2)) / s]
    } else if e(1, 1) > e(2, 2) {
        let s = (1.0 + e(1, 1) - e(0, 0) - e(2, 2)).sqrt() * 2.0;
        [(e(0, 1) + e(1, 0)) / s, s / 4.0, (e(1, 2) + e(2, 1)) / s, (e(0, 2) - e(2, 0)) / s]
    } else {
        let s = (1.0 + e(2, 2) - e(0, 0) - e(1, 1)).sqrt() * 2.0;
        [(e(0, 2) + e(2, 0)) / s, (e(1, 2) + e(2, 1)) / s, s / 4.0, (e(1, 0) - e(0, 1)) / s]
    };
    let l = q.iter().map(|x| x * x).sum::<f32>().sqrt() * if q[3] < 0.0 { -1.0 } else { 1.0 };
    q.map(|x| x / l)
}
fn find(root: &Path, stem: &str) -> Option<PathBuf> {
    let mut todo = vec![root.to_path_buf()];
    while let Some(d) = todo.pop() {
        for e in fs::read_dir(d).ok()?.flatten() {
            let p = e.path();
            if p.is_dir() { todo.push(p) } else if p.file_stem().is_some_and(|s| s.eq_ignore_ascii_case(stem)) { return Some(p) }
        }
    }
    None
}
fn b64(d: &[u8]) -> String {
    const T: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut o = String::new();
    for c in d.chunks(3) {
        let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32;
        for k in 0..4 { o.push(if k <= c.len() { T[(n >> (18 - 6 * k) & 63) as usize] as char } else { '=' }) }
    }
    o
}
fn attr<'a>(s: &'a str, k: &str) -> Option<&'a str> {
    let i = s.find(&format!("{k}=\""))? + k.len() + 2;
    Some(&s[i..i + s[i..].find('"')?])
}

type Pose = Vec<(V3, [f32; 4])>;
struct Clip { name: String, time: f32, frames: Vec<Pose>, sounds: Vec<String> }

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (root, xml, tex, out, name) = (Path::new(&a[1]), Path::new(&a[2]), Path::new(&a[3]), Path::new(&a[4]), &a[5]);
    fs::create_dir_all(out).unwrap();
    let (mut bin, mut views, mut acc, mut nodes, mut gm) = (Vec::<u8>::new(), vec![], vec![], vec![], vec![]);
    let (mut mats, mut images, mut skins, mut scene) = (vec![], vec![], vec![], vec![]);
    let mut put = |bin: &mut Vec<u8>, d: &[u8]| {
        while bin.len() % 4 != 0 { bin.push(0) }
        views.push(format!("{{\"buffer\":0,\"byteOffset\":{},\"byteLength\":{}}}", bin.len(), d.len()));
        bin.extend_from_slice(d);
        views.len() - 1
    };
    for arg in &a[6..] {
        let p: Vec<&str> = arg.split('=').collect();
        let (id, stem, set) = (p[0], p[1], p[2]);
        let model = xgm::parse(&fs::read(root.join(format!("characters/models/{stem}_l02.xgm"))).unwrap()).unwrap();
        let rig = skin::Rig::new(&model.skeletons[0]);
        let nb = rig.names.len();
        let seat = model.nodes.iter().find(|q| q.name.eq_ignore_ascii_case("attach_1")).map(|n| inv(&skin::trs_matrix(n.scale, n.rotation_engine, n.position))).unwrap_or(ONE);
        assert_eq!(model.meshes.len(), 1);
        let m = &model.meshes[0];
        // file space -> seat space in studs with Roblox axes: characters are stored Z up, and z is mirrored
        let swap: M4 = [1., 0., 0., 0., 0., 0., 1., 0., 0., 1., 0., 0., 0., 0., 0., 1.];
        let stud: M4 = [S, 0., 0., 0., 0., S, 0., 0., 0., 0., -S, 0., 0., 0., 0., 1.];
        let g = mul(&stud, &mul(&seat, &mul(&swap, m.anim_matrix.as_ref().unwrap_or(&ONE))));
        let gi = inv(&g);
        let n = m.positions.len();
        let pos: Vec<V3> = m.positions.iter().map(|p| pt(&g, *p)).collect();
        let nor: Vec<V3> = m.normals.iter().map(|p| { let q = dir(&g, *p); let l = dot(q, q).sqrt().max(1e-9); q.map(|x| x / l) }).collect();
        // the four strongest bones of every vertex
        let inf: Vec<[(usize, f32); 4]> = (0..n).map(|v| {
            let k = m.influences.get(v).copied().unwrap_or(0) as usize;
            let mut l: Vec<(usize, f32)> = (0..k).map(|q| (m.bone_indices[v][q] as usize, m.bone_weights[v][q])).collect();
            l.sort_by(|x, y| y.1.total_cmp(&x.1));
            l.truncate(4);
            if l.is_empty() { l.push((0, 1.0)) }
            let t: f32 = l.iter().map(|x| x.1).sum();
            l.resize(4, (0, 0.0));
            [0, 1, 2, 3].map(|q| (l[q].0, l[q].1 / t))
        }).collect();
        let mut sum = vec![([0f32; 3], 0f32); nb];
        for v in 0..n { for (b, w) in inf[v] { for q in 0..3 { sum[b].0[q] += pos[v][q] * w; } sum[b].1 += w; } }
        let mid: Vec<V3> = sum.iter().map(|(p, w)| if *w > 0.0 { p.map(|x| x / w) } else { [0.0; 3] }).collect();
        // ---- movements
        let text = fs::read_to_string(xml.join(format!("{set}.xml"))).unwrap();
        let (mut data, mut lua) = (Vec::<u8>::new(), String::new());
        let (mut worst, mut err, mut far) = (0f32, String::new(), 0f32);
        let mut clips: Vec<Clip> = vec![];
        for part in text.split("<AddFile ").skip(1) {
            let (file, clip) = (attr(part, "Name").unwrap(), attr(part, "AnimName").unwrap());
            let path = root.join("characters/animation").join(file.to_lowercase().replace(".xga.xga", ".xga")); // Bubbles has one name with the ending twice
            let Ok(raw) = fs::read(&path) else { println!("  {id}: no {}", path.display()); continue };
            let an = anim::parse(&raw).unwrap();
            let time = an.duration();
            let count = (time * RATE).round().max(1.0) as usize;
            let mut frames: Vec<Pose> = vec![];
            for f in 0..=count {
                let mats = rig.skin_matrices(&rig.world(&rig.pose(&an, time * f as f32 / count as f32)));
                let full: Vec<M4> = mats.iter().map(|x| mul(&g, &mul(x, &gi))).collect();
                let pose: Pose = (0..nb).map(|b| (sub(pt(&full[b], mid[b]), mid[b]), turn(&full[b]))).collect();
                if f % 5 == 0 { // how far off are the vertices without the stretching?
                    for v in (0..n).step_by(7) {
                        let (mut t, mut r) = ([0f32; 3], [0f32; 3]);
                        for (b, w) in inf[v] {
                            if w > 0.0 {
                                let e = pt(&full[b], pos[v]);
                                let c = pt(&skin::trs_matrix([1.0; 3], pose[b].1, [0.0; 3]), sub(pos[v], mid[b]));
                                for q in 0..3 { t[q] += w * e[q]; r[q] += w * (c[q] + mid[b][q] + pose[b].0[q]); }
                            }
                        }
                        let d = sub(t, r);
                        let d = dot(d, d).sqrt() / S;
                        if d > worst { worst = d; err = clip.into(); }
                    }
                }
                for (p, _) in &pose { for q in p { far = far.max(q.abs()); } }
                frames.push(pose);
            }
            let sounds = part.split("<AnimNotifySound ").skip(1).filter_map(|s| Some(format!("{{{}, \"{}\"}}", attr(s, "Time")?, attr(s, "Sound")?))).collect();
            clips.push(Clip { name: clip.into(), time, frames, sounds });
        }
        for c in &clips {
            let _ = writeln!(lua, "\t\t{} = {{Time = {}, Count = {}, At = {}, Sounds = {{{}}}}},", c.name, c.time, c.frames.len() - 1, data.len(), c.sounds.join(", "));
            // first which bones move at all (one byte each); then a record for every still bone; then frame by frame the moving ones.
            // A record: place / Far and the turn's x y z (w is never negative). The importer turns the bones themselves by 180 degrees, so these need no turning
            let f0 = &c.frames[0];
            let still: Vec<bool> = (0..nb).map(|b| c.frames.iter().all(|f| (0..3).all(|q| (f[b].0[q] - f0[b].0[q]).abs() < 0.003) && (0..4).all(|q| (f[b].1[q] - f0[b].1[q]).abs() < 0.002))).collect();
            data.extend(still.iter().map(|s| !*s as u8));
            if data.len() % 2 == 1 { data.push(0) }
            let mut rec = |r: &(V3, [f32; 4])| {
                for x in [r.0[0] / far, r.0[1] / far, r.0[2] / far, r.1[0], r.1[1], r.1[2]] { data.extend(((x * 32767.0).round().clamp(-32767.0, 32767.0) as i16).to_le_bytes()) }
            };
            for b in 0..nb { if still[b] { rec(&f0[b]) } }
            for f in &c.frames { for b in 0..nb { if !still[b] { rec(&f[b]) } } }
        }
        let code = b64(&data);
        let parts: Vec<&[u8]> = code.as_bytes().chunks(190000).collect();
        for (i, c) in parts.iter().enumerate() { fs::write(out.join(format!("birdanims_{id}_{i}.luau")), format!("return \"{}\"\n", std::str::from_utf8(c).unwrap())).unwrap(); }
        // ---- model
        let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
        for p in &pos { for q in 0..3 { lo[q] = lo[q].min(p[q]); hi[q] = hi[q].max(p[q]); } }
        let c = [0, 1, 2].map(|q| (lo[q] + hi[q]) / 2.0);
        fs::write(out.join(format!("birdanims_{id}.luau")), format!("-- Generated by tools/abgtool chars from the original 1.8.7 characters/{stem} and its animations. Do not edit.\nreturn {{\n\tCentre = {{{}, {}, {}}}, -- of the unmoved model, from the seat, studs\n\tParts = {}, Far = {far},\n\tBones = {{{}}},\n\tClips = {{\n{lua}\t}},\n}}\n", c[0], c[1], c[2], parts.len(), rig.names.iter().map(|x| format!("\"{x}\"")).collect::<Vec<_>>().join(", "))).unwrap();
        let w: f32 = m.indices.chunks_exact(3).map(|t| { let q = [0, 1, 2].map(|k| pos[t[k] as usize]); dot(cross(sub(q[1], q[0]), sub(q[2], q[0])), nor[t[0] as usize]).signum() }).sum();
        let idx: Vec<u32> = m.indices.chunks_exact(3).flat_map(|t| if w < 0.0 { [t[0], t[2], t[1]] } else { [t[0], t[1], t[2]] }).map(|i| i as u32).collect();
        let f = |it: Vec<f32>| it.iter().flat_map(|x| x.to_le_bytes()).collect::<Vec<u8>>();
        let col: Vec<u8> = (0..n).flat_map(|i| m.colors.get(i).copied().filter(|c| *c != [0; 4]).unwrap_or([255; 4])).collect();
        let b = acc.len();
        let mut add = |bin: &mut Vec<u8>, d: Vec<u8>, kind: u32, norm: bool, count: usize, ty: &str, extra: String| {
            let v = put(bin, &d);
            acc.push(format!("{{\"bufferView\":{v},\"componentType\":{kind},\"normalized\":{norm},\"count\":{count},\"type\":\"{ty}\"{extra}}}"));
        };
        add(&mut bin, f(pos.concat()), 5126, false, n, "VEC3", format!(",\"min\":{lo:?},\"max\":{hi:?}"));
        add(&mut bin, f(nor.concat()), 5126, false, n, "VEC3", String::new());
        add(&mut bin, f(m.uvs.concat()), 5126, false, n, "VEC2", String::new());
        add(&mut bin, col, 5121, true, n, "VEC4", String::new());
        add(&mut bin, inf.iter().flat_map(|i| i.map(|x| x.0 as u8)).collect(), 5121, false, n, "VEC4", String::new());
        add(&mut bin, f(inf.iter().flat_map(|i| i.map(|x| x.1)).collect()), 5126, false, n, "VEC4", String::new());
        add(&mut bin, idx.iter().flat_map(|i| i.to_le_bytes()).collect(), 5125, false, idx.len(), "SCALAR", String::new());
        add(&mut bin, f(mid.iter().flat_map(|c| [1., 0., 0., 0., 0., 1., 0., 0., 0., 0., 1., 0., -c[0], -c[1], -c[2], 1.]).collect()), 5126, false, nb, "MAT4", String::new());
        let texs: BTreeMap<String, ()> = m.submeshes.iter().filter_map(|s| s.material).chain([0]).filter_map(|i| model.materials.get(i)).filter_map(|q| q.textures.iter().find(|t| t.0 == 0)).map(|t| (t.1.trim_end_matches(".tga").to_lowercase(), ())).collect();
        let t = texs.keys().next().unwrap().clone();
        let img = put(&mut bin, &fs::read(find(tex, &t).unwrap_or_else(|| panic!("texture {t}"))).unwrap());
        images.push(format!("{{\"name\":\"{t}\",\"mimeType\":\"image/png\",\"bufferView\":{img}}}"));
        mats.push(format!("{{\"name\":\"{id}\",\"pbrMetallicRoughness\":{{\"baseColorTexture\":{{\"index\":{}}},\"metallicFactor\":0,\"roughnessFactor\":1}}}}", images.len() - 1));
        gm.push(format!("{{\"name\":\"{id}\",\"primitives\":[{{\"attributes\":{{\"POSITION\":{b},\"NORMAL\":{},\"TEXCOORD_0\":{},\"COLOR_0\":{},\"JOINTS_0\":{},\"WEIGHTS_0\":{}}},\"indices\":{},\"material\":{}}}]}}", b + 1, b + 2, b + 3, b + 4, b + 5, b + 6, mats.len() - 1));
        let j0 = nodes.len() + 1;
        let joints = (0..nb).map(|i| (j0 + i).to_string()).collect::<Vec<_>>().join(",");
        nodes.push(format!("{{\"name\":\"{id}_Rig\",\"children\":[{joints}]}}"));
        scene.push(j0 - 1);
        for (i, c) in mid.iter().enumerate() { nodes.push(format!("{{\"name\":\"{id}_{}\",\"translation\":{c:?}}}", rig.names[i])); }
        skins.push(format!("{{\"joints\":[{joints}],\"inverseBindMatrices\":{},\"skeleton\":{}}}", b + 7, j0 - 1));
        scene.push(nodes.len());
        nodes.push(format!("{{\"name\":\"{id}\",\"mesh\":{},\"skin\":{}}}", gm.len() - 1, skins.len() - 1));
        println!("{id}: {n} vertices, {} triangles, {nb} bones, textures {:?}, {} clips, {} KB of movement, far {far:.1}, worst without stretching {worst:.3} units ({err})", idx.len() / 3, texs.keys().collect::<Vec<_>>(), clips.len(), data.len() / 1024);
    }
    while bin.len() % 4 != 0 { bin.push(0) }
    let mut j = format!("{{\"asset\":{{\"version\":\"2.0\"}},\"scene\":0,\"scenes\":[{{\"nodes\":{scene:?}}}],\"nodes\":[{}],\"meshes\":[{}],\"skins\":[{}],\"materials\":[{}],\"textures\":[{}],\"images\":[{}],\"accessors\":[{}],\"bufferViews\":[{}],\"buffers\":[{{\"byteLength\":{}}}]}}", nodes.join(","), gm.join(","), skins.join(","), mats.join(","), (0..images.len()).map(|i| format!("{{\"source\":{i}}}")).collect::<Vec<_>>().join(","), images.join(","), acc.join(","), views.join(","), bin.len());
    while j.len() % 4 != 0 { j.push(' ') }
    let mut o = vec![];
    for x in [0x46546C67u32, 2, (28 + j.len() + bin.len()) as u32, j.len() as u32, 0x4E4F534A] { o.extend(x.to_le_bytes()) }
    o.extend(j.as_bytes());
    for x in [bin.len() as u32, 0x004E4942] { o.extend(x.to_le_bytes()) }
    o.extend(&bin);
    fs::write(out.join(format!("{name}.glb")), &o).unwrap();
    println!("{name}.glb {} KB", o.len() / 1024);
}
