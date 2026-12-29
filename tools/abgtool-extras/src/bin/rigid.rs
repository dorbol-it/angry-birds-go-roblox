//! rigid <out.luau> <name>=<model.xgm>:<file.xga> ...: things of one stiff piece that move and are squashed (the pigs of Jenga), 15 places a second.
//! A record: the middle of the piece from the model's origin / Far, its turn against the exported model (x y z, w never negative), its size against the exported size / 4. Roblox axes, units.
use abgtool::{anim, skin, xgm};
use std::{env, fmt::Write, fs};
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
    let swap: M4 = [1., 0., 0., 0., 0., 0., 1., 0., 0., 1., 0., 0., 0., 0., 0., 1.];
    let mut lua = String::new();
    for arg in &a[2..] {
        let (name, what) = arg.split_once('=').unwrap();
        let (model, clip) = what.split_once(':').unwrap();
        let x = xgm::parse(&fs::read(model).unwrap()).unwrap();
        let an = anim::parse(&fs::read(clip).unwrap()).unwrap();
        let sets: Vec<_> = an.groups.iter().enumerate().filter(|g| g.1.track_set.is_some()).map(|g| g.0).collect();
        assert!(x.meshes.len() == 1 && sets.len() == 1);
        let m = &x.meshes[0];
        let m0 = m.anim_matrix.unwrap_or([1., 0., 0., 0., 0., 1., 0., 0., 0., 0., 1., 0., 0., 0., 0., 1.]);
        let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
        for p in &m.positions { let q = pt(&m0, *p); for k in 0..3 { lo[k] = lo[k].min(q[k]); hi[k] = hi[k].max(q[k]); } }
        let c = [0, 1, 2].map(|k| (lo[k] + hi[k]) / 2.0);
        let i0 = inv(&m0);
        let (time, count) = (an.duration(), (an.duration() * 15.0).round() as usize);
        let (mut far, mut out) = (0f32, vec![]);
        for f in 0..=count {
            let t = an.sample(sets[0], 0, time * f as f32 / count as f32).unwrap();
            let q = mul(&mul(&swap, &skin::trs_matrix(t.scale, t.rot, t.pos)), &i0);
            let at = pt(&q, c);
            for k in at { far = far.max(k.abs()); }
            let r = quat(&q);
            let s = [0, 1, 2].map(|k| (q[k * 4] * q[k * 4] + q[k * 4 + 1] * q[k * 4 + 1] + q[k * 4 + 2] * q[k * 4 + 2]).sqrt());
            out.push([at[0], at[1], -at[2], -r[0], -r[1], r[2], s[0] / 4.0, s[1] / 4.0, s[2] / 4.0]);
        }
        let mut data = vec![];
        for o in &out { for (k, z) in o.iter().enumerate() { let z = if k < 3 { z / far } else { *z }; data.extend(((z * 32767.0).round().clamp(-32767.0, 32767.0) as i16).to_le_bytes()); } }
        let f0 = out[0];
        println!("{name}: {time:.2} s, far {far:.2}, middle {c:.3?}, first {f0:.3?}");
        let _ = writeln!(lua, "\t{name} = {{Time = {time}, Count = {count}, Far = {far}, Data = \"{}\"}},", b64(&data));
    }
    fs::write(&a[1], format!("-- Generated by tools/abgtool rigid from the original 1.8.7 animations of theme002. Do not edit.\nreturn {{\n{lua}}}\n")).unwrap();
}