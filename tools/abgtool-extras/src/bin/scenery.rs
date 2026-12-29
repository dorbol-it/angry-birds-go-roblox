//! scenery <data root> <helpers json> <out dir>: the paths of the moving scenery (animgeo_*.xga; rigid parts, one track per mesh) as Data/Scenery<n>.luau.
//! A record: move of the part's middle from the model's origin / Far and its turn against the exported model (x y z, w never negative), Roblox axes, units.
use abgtool::{anim, skin, xgm};
use std::{env, fmt::Write, fs, path::Path};
type M4 = skin::M4;
type V3 = [f32; 3];
fn mul(a: &M4, b: &M4) -> M4 { let mut r = [0.0; 16]; for c in 0..4 { for w in 0..4 { r[c * 4 + w] = (0..4).map(|k| a[k * 4 + w] * b[c * 4 + k]).sum(); } } r }
fn pt(m: &M4, p: V3) -> V3 { [0, 1, 2].map(|r| m[r] * p[0] + m[4 + r] * p[1] + m[8 + r] * p[2] + m[12 + r]) }
fn cross(a: V3, b: V3) -> V3 { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
fn dot(a: V3, b: V3) -> f32 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
fn inv(m: &M4) -> M4 {
    let c = [[m[0], m[1], m[2]], [m[4], m[5], m[6]], [m[8], m[9], m[10]]];
    let r = [cross(c[1], c[2]), cross(c[2], c[0]), cross(c[0], c[1])];
    let d = dot(c[0], r[0]);
    let mut o = [0.0; 16];
    for i in 0..3 { for k in 0..3 { o[k * 4 + i] = r[i][k] / d; } }
    for q in 0..3 { o[12 + q] = -(o[q] * m[12] + o[4 + q] * m[13] + o[8 + q] * m[14]); }
    o[15] = 1.0;
    o
}
fn quat(m: &M4) -> [f32; 4] {
    let l = [0, 1, 2].map(|c| (m[c * 4] * m[c * 4] + m[c * 4 + 1] * m[c * 4 + 1] + m[c * 4 + 2] * m[c * 4 + 2]).sqrt());
    let e = |r: usize, c: usize| m[c * 4 + r] / l[c];
    let q = [(1.0 + e(0, 0) - e(1, 1) - e(2, 2)).max(0.0).sqrt() / 2.0, (1.0 - e(0, 0) + e(1, 1) - e(2, 2)).max(0.0).sqrt() / 2.0, (1.0 - e(0, 0) - e(1, 1) + e(2, 2)).max(0.0).sqrt() / 2.0, (1.0 + e(0, 0) + e(1, 1) + e(2, 2)).max(0.0).sqrt() / 2.0];
    let big = (0..4).max_by(|a, b| q[*a].total_cmp(&q[*b])).unwrap();
    let (x, y, z, w) = match big {
        0 => (q[0], (e(0, 1) + e(1, 0)) / (4.0 * q[0]), (e(0, 2) + e(2, 0)) / (4.0 * q[0]), (e(2, 1) - e(1, 2)) / (4.0 * q[0])),
        1 => ((e(0, 1) + e(1, 0)) / (4.0 * q[1]), q[1], (e(1, 2) + e(2, 1)) / (4.0 * q[1]), (e(0, 2) - e(2, 0)) / (4.0 * q[1])),
        2 => ((e(0, 2) + e(2, 0)) / (4.0 * q[2]), (e(1, 2) + e(2, 1)) / (4.0 * q[2]), q[2], (e(1, 0) - e(0, 1)) / (4.0 * q[2])),
        _ => ((e(2, 1) - e(1, 2)) / (4.0 * q[3]), (e(0, 2) - e(2, 0)) / (4.0 * q[3]), (e(1, 0) - e(0, 1)) / (4.0 * q[3]), q[3]),
    };
    if w < 0.0 { [-x, -y, -z, -w] } else { [x, y, z, w] }
}
fn b64(d: &[u8]) -> String {
    const T: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut o = String::new();
    for c in d.chunks(3) { let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32; for k in 0..4 { o.push(if k <= c.len() { T[(n >> (18 - 6 * k) & 63) as usize] as char } else { '=' }) } }
    o
}
fn main() {
    let a: Vec<String> = env::args().collect();
    let d = Path::new(&a[1]).join("environments/theme006/models");
    let swap: M4 = [1., 0., 0., 0., 0., 0., 1., 0., 0., 1., 0., 0., 0., 0., 0., 1.];
    let help = fs::read_to_string(&a[2]).unwrap();
    let mut lua = String::new();
    let (mut files, mut size) = (0, 0);
    let mut l: Vec<_> = fs::read_dir(d.join("animations")).unwrap().flatten().map(|e| e.path()).collect();
    l.sort();
    let model = |n: &str| -> &str { for m in ["cablecar", "ferriswheel", "helicoptor", "merrygoround", "train"] { if n.contains(m) { return m } } panic!() };
    let file = |m: &str| match m { "cablecar" => "cablecar01t006r001", "ferriswheel" => "ferriswheelt006r002", "helicoptor" => "helicoptort006r003", "merrygoround" => "merrygoroundt006r002", _ => "traint006r002" };
    for p in l {
        let n = p.file_stem().unwrap().to_string_lossy().to_string();
        if !help.to_lowercase().contains(&format!("\"{n}\"")) { println!("{n}: no place on any track"); continue }
        let x = xgm::parse(&fs::read(d.join(format!("animgeo_{}.xgm", file(model(&n))))).unwrap()).unwrap();
        let an = anim::parse(&fs::read(&p).unwrap()).unwrap();
        let sets: Vec<_> = an.groups.iter().enumerate().filter(|g| g.1.track_set.is_some()).map(|g| g.0).collect();
        assert_eq!(sets.len(), x.meshes.len());
        let (time, count) = (an.duration(), (an.duration() * 15.0).round() as usize);
        let mut poses: Vec<Vec<(V3, [f32; 4])>> = vec![];
        let (mut far, mut off) = (0f32, 0f32);
        for (i, m) in x.meshes.iter().enumerate() {
            let m0 = m.anim_matrix.unwrap_or([1., 0., 0., 0., 0., 1., 0., 0., 0., 0., 1., 0., 0., 0., 0., 1.]);
            let v: Vec<V3> = m.positions.iter().map(|q| pt(&m0, *q)).collect();
            let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
            for q in &v { for k in 0..3 { lo[k] = lo[k].min(q[k]); hi[k] = hi[k].max(q[k]); } }
            let c = [0, 1, 2].map(|k| (lo[k] + hi[k]) / 2.0);
            let i0 = inv(&m0);
            let mut out = vec![];
            for f in 0..=count {
                let t = an.sample(sets[i], 0, time * f as f32 / count as f32).unwrap();
                let q = mul(&mul(&swap, &skin::trs_matrix(t.scale, t.rot, t.pos)), &i0); // from the exported model to now
                let at = pt(&q, c);
                if f == 0 && n.contains("merrygoround") { let e = [0, 1, 2].map(|k| at[k] - c[k]); off = off.max(dot(e, e).sqrt()); }
                for k in at { far = far.max(k.abs()); }
                let r = quat(&q);
                out.push(([at[0], at[1], -at[2]], [-r[0], -r[1], r[2], r[3]])); // z mirrored
            }
            poses.push(out);
        }
        let mut data = vec![];
        for f in 0..=count { for q in &poses { for z in [q[f].0[0] / far, q[f].0[1] / far, q[f].0[2] / far, q[f].1[0], q[f].1[1], q[f].1[2]] { data.extend(((z * 32767.0).round().clamp(-32767.0, 32767.0) as i16).to_le_bytes()); } } }
        let s = b64(&data);
        println!("{n}: {} parts, {time:.1} s, far {far:.0}, {} KB{}", x.meshes.len(), s.len() / 1024, if off > 0.0 { format!(", first frame off by {off:.3}") } else { String::new() });
        if size + s.len() > 185000 { files += 1; fs::write(Path::new(&a[3]).join(format!("Scenery{files}.luau")), format!("-- Generated by tools/abgtool scenery from the animgeo files of 1.8.7. Do not edit.\nreturn {{\n{lua}}}\n")).unwrap(); lua.clear(); size = 0; }
        size += s.len();
        let _ = writeln!(lua, "\t{n} = {{Model = \"{}\", Parts = {}, Time = {time}, Count = {count}, Far = {far}, Data = \"{s}\"}},", model(&n), x.meshes.len());
    }
    files += 1;
    fs::write(Path::new(&a[3]).join(format!("Scenery{files}.luau")), format!("-- Generated by tools/abgtool scenery from the animgeo files of 1.8.7. Do not edit.\nreturn {{\n{lua}}}\n")).unwrap();
}
