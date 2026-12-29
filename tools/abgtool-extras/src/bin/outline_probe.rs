//! How far the outline models of the karts stand off the kart, and which way their normals point. outline_probe <cargeom/kart folder> ...
use abgtool::xgm;
type V = [f32; 3];
fn m4(m: &[f32; 16], p: V, w: f32) -> V { [0, 1, 2].map(|i| m[i] * p[0] + m[4 + i] * p[1] + m[8 + i] * p[2] + w * m[12 + i]) }
fn sub(a: V, b: V) -> V { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
fn dot(a: V, b: V) -> f32 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
fn cross(a: V, b: V) -> V { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
fn close(p: V, a: V, b: V, c: V) -> V { // nearest point of a triangle
    let (ab, ac, ap) = (sub(b, a), sub(c, a), sub(p, a)); let (d1, d2) = (dot(ab, ap), dot(ac, ap)); if d1 <= 0.0 && d2 <= 0.0 { return a }
    let bp = sub(p, b); let (d3, d4) = (dot(ab, bp), dot(ac, bp)); if d3 >= 0.0 && d4 <= d3 { return b }
    let at = |s: f32, t: f32| [0, 1, 2].map(|i| a[i] + ab[i] * s + ac[i] * t);
    let vc = d1 * d4 - d3 * d2; if vc <= 0.0 && d1 >= 0.0 && d3 <= 0.0 { return at(d1 / (d1 - d3), 0.0) }
    let cp = sub(p, c); let (d5, d6) = (dot(ab, cp), dot(ac, cp)); if d6 >= 0.0 && d5 <= d6 { return c }
    let vb = d5 * d2 - d1 * d6; if vb <= 0.0 && d2 >= 0.0 && d6 <= 0.0 { return at(0.0, d2 / (d2 - d6)) }
    let va = d3 * d6 - d5 * d4; if va <= 0.0 && d4 - d3 >= 0.0 && d5 - d6 >= 0.0 { let w = (d4 - d3) / ((d4 - d3) + (d5 - d6)); return at(1.0 - w, w) }
    let q = 1.0 / (va + vb + vc); at(vb * q, vc * q)
}
fn main() {
    for dir in std::env::args().skip(1) {
        let read = |n: &str| std::fs::read(format!("{dir}/{n}_l02.xgm")).ok().and_then(|d| xgm::parse(&d).ok());
        let (Some(o), Some(b)) = (read("chassis_outline"), read("chassis_full").or(read("chassis"))) else { println!("{dir}: no outline"); continue };
        let mut tris: Vec<[V; 3]> = vec![];
        for m in &b.meshes { for t in m.indices.chunks_exact(3) { tris.push([0, 1, 2].map(|k| m.positions[t[k] as usize])); } }
        for m in &o.meshes {
            let a = m.anim_matrix.unwrap_or(m.matrix);
            let (mut off, mut out, mut n) = (vec![], 0, 0);
            for i in 0..m.positions.len() {
                let (p, nn) = (m4(&a, m.positions[i], 1.0), m4(&a, m.normals[i], 0.0));
                let q = tris.iter().map(|t| close(p, t[0], t[1], t[2])).min_by(|x, y| dot(sub(*x, p), sub(*x, p)).total_cmp(&dot(sub(*y, p), sub(*y, p)))).unwrap();
                let d = sub(p, q); let l = dot(d, d).sqrt(); off.push(l); if l > 1e-3 { n += 1; if dot(d, nn) > 0.0 { out += 1; } }
            }
            let mut agree = 0; for t in m.indices.chunks_exact(3) { let v = [0, 1, 2].map(|k| m.positions[t[k] as usize]); if dot(cross(sub(v[1], v[0]), sub(v[2], v[0])), m.normals[t[0] as usize]) > 0.0 { agree += 1; } }
            off.sort_by(f32::total_cmp); let z = |f: f32| off[((off.len() - 1) as f32 * f) as usize];
            println!("{}: {} points, {} triangles; stand off: 10% {:.4} half {:.4} 90% {:.4} max {:.4}; normals point away from the kart {}/{}; triangles agree with normals {}/{}", dir.rsplit(['/', '\\']).next().unwrap(), m.positions.len(), m.indices.len() / 3, z(0.1), z(0.5), z(0.9), z(1.0), out, n, agree, m.indices.len() / 3);
        }
        let mut agree = 0; let mut n = 0; for m in &b.meshes { for t in m.indices.chunks_exact(3) { let v = [0, 1, 2].map(|k| m.positions[t[k] as usize]); n += 1; if dot(cross(sub(v[1], v[0]), sub(v[2], v[0])), m.normals[t[0] as usize]) > 0.0 { agree += 1; } } } println!("    kart itself: triangles agree with normals {agree}/{n}");
    }
}
