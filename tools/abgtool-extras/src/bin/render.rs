//! Software renderer used only to check decoded data by eye.
//!   render track  <track.stm> <texture root> <out.png>        2x2 sheet: top view + three views along race_001
//!   render models <list.txt>  <texture root> <out.png> [cols] each line: label|file.xgm|file.xgm ... = one cell
use abgtool::{inflate, png, stm, xgm};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

type V3 = [f32; 3];
fn sub(a: V3, b: V3) -> V3 { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
fn dot(a: V3, b: V3) -> f32 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
fn cross(a: V3, b: V3) -> V3 { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
fn norm(a: V3) -> V3 { let l = dot(a, a).sqrt().max(1e-9); [a[0] / l, a[1] / l, a[2] / l] }

struct Tex { w: usize, h: usize, d: Vec<u8> }
/// Mip chain of a PNG written by `png::encode_rgba` (one IDAT, filter 0).
fn load_png(p: &Path) -> Option<Vec<Tex>> {
    let b = fs::read(p).ok()?;
    let be = |o: usize| u32::from_be_bytes([b[o], b[o + 1], b[o + 2], b[o + 3]]) as usize;
    let (w, h) = (be(16), be(20));
    let raw = inflate::zlib_decompress(&b[41..41 + be(33)], (w * 4 + 1) * h).ok()?;
    let d: Vec<u8> = raw.chunks_exact(w * 4 + 1).flat_map(|r| r[1..].iter().copied()).collect();
    let mut m = vec![Tex { w, h, d }];
    while m.last()?.w > 1 && m.last()?.h > 1 {
        let l = m.last()?;
        let (w, h) = (l.w / 2, l.h / 2);
        let mut d = vec![0u8; w * h * 4];
        for y in 0..h { for x in 0..w { for c in 0..4 {
            let g = |i: usize, j: usize| l.d[((y * 2 + j) * l.w + x * 2 + i) * 4 + c] as u32;
            d[(y * w + x) * 4 + c] = ((g(0, 0) + g(1, 0) + g(0, 1) + g(1, 1)) / 4) as u8;
        } } }
        m.push(Tex { w, h, d });
    }
    Some(m)
}
struct Lib { idx: HashMap<String, Vec<PathBuf>>, cache: Vec<Vec<Tex>>, by: HashMap<PathBuf, usize>, missing: std::collections::BTreeSet<String> }
impl Lib {
    fn new(root: &Path) -> Lib {
        let (mut idx, mut todo): (HashMap<String, Vec<PathBuf>>, _) = (HashMap::new(), vec![root.to_path_buf()]);
        while let Some(d) = todo.pop() { for e in fs::read_dir(d).unwrap().flatten() { let p = e.path(); if p.is_dir() { todo.push(p) } else if let Some(s) = p.file_stem() { idx.entry(s.to_string_lossy().to_lowercase()).or_default().push(p.clone()) } } }
        Lib { idx, cache: vec![], by: HashMap::new(), missing: Default::default() }
    }
    fn get(&mut self, stem: &str, near: &str) -> Option<usize> {
        let k = stem.to_lowercase();
        let Some(c) = self.idx.get(&k) else { self.missing.insert(k); return None };
        let p = c.iter().find(|p| p.to_string_lossy().contains(near)).unwrap_or(&c[0]).clone();
        if let Some(&i) = self.by.get(&p) { return Some(i) }
        let t = load_png(&p)?;
        self.cache.push(t);
        self.by.insert(p, self.cache.len() - 1);
        Some(self.cache.len() - 1)
    }
}
#[derive(Clone, Copy)]
struct Vx { p: V3, uv: [f32; 2], c: [f32; 3] }
struct Tri { v: [Vx; 3], tex: Option<usize>, cut: bool }
struct Img { w: usize, h: usize, px: Vec<u8> }
struct Cam { eye: V3, r: V3, u: V3, f: V3, focal: f32, ortho: Option<f32> }
impl Cam {
    fn look(eye: V3, at: V3, up: V3, focal: f32) -> Cam { let f = norm(sub(at, eye)); let r = norm(cross(f, up)); let u = cross(r, f); let r = [-r[0], -r[1], -r[2]]; Cam { eye, r, u, f, focal, ortho: None } /* game axes are left-handed */ }
}
fn draw(img: &mut Img, (ox, oy, w, h): (usize, usize, usize, usize), cam: &Cam, tris: &[Tri], tex: &[Vec<Tex>], bg: [u8; 3]) {
    for y in 0..h { for x in 0..w { let i = ((oy + y) * img.w + ox + x) * 4; img.px[i..i + 3].copy_from_slice(&bg); img.px[i + 3] = 255; } }
    let mut z = vec![0f32; w * h]; // 1/depth
    let (cx, cy, fl) = (w as f32 / 2.0, h as f32 / 2.0, cam.focal * h as f32 / 2.0);
    for t in tris {
        let q: Vec<(V3, Vx)> = t.v.iter().map(|v| { let d = sub(v.p, cam.eye); ([dot(d, cam.r), dot(d, cam.u), dot(d, cam.f)], *v) }).collect();
        // near clip
        let near = 0.3f32;
        let mut poly: Vec<(V3, Vx)> = Vec::with_capacity(4);
        for i in 0..3 {
            let (a, b) = (&q[i], &q[(i + 1) % 3]);
            let (ia, ib) = (a.0[2] > near, b.0[2] > near);
            if ia { poly.push(*a) }
            if ia != ib {
                let k = (near - a.0[2]) / (b.0[2] - a.0[2]);
                let m = |x: f32, y: f32| x + (y - x) * k;
                poly.push(([m(a.0[0], b.0[0]), m(a.0[1], b.0[1]), near], Vx { p: a.1.p, uv: [m(a.1.uv[0], b.1.uv[0]), m(a.1.uv[1], b.1.uv[1])], c: [m(a.1.c[0], b.1.c[0]), m(a.1.c[1], b.1.c[1]), m(a.1.c[2], b.1.c[2])] }));
            }
        }
        for k in 1..poly.len().max(2) - 1 {
            let tri = [poly[0], poly[k], poly[k + 1]];
            let s: Vec<[f32; 3]> = tri.iter().map(|(p, _)| match cam.ortho { Some(sc) => [cx + p[0] * sc, cy - p[1] * sc, 1.0 / p[2]], None => [cx + p[0] / p[2] * fl, cy - p[1] / p[2] * fl, 1.0 / p[2]] }).collect();
            let area = (s[1][0] - s[0][0]) * (s[2][1] - s[0][1]) - (s[1][1] - s[0][1]) * (s[2][0] - s[0][0]);
            if area.abs() < 1e-6 { continue }
            let lo = |c: usize| s.iter().map(|p| p[c]).fold(f32::MAX, f32::min).max(0.0) as usize;
            let hi = |c: usize, m: usize| (s.iter().map(|p| p[c]).fold(f32::MIN, f32::max) + 1.0).clamp(0.0, m as f32) as usize;
            // mip from texel area / pixel area of the whole triangle
            let mut mip = 0usize;
            if let Some(ti) = t.tex {
                let (u, m0) = ([tri[0].1.uv, tri[1].1.uv, tri[2].1.uv], &tex[ti][0]);
                let ta = ((u[1][0] - u[0][0]) * (u[2][1] - u[0][1]) - (u[1][1] - u[0][1]) * (u[2][0] - u[0][0])).abs() * (m0.w * m0.h) as f32;
                mip = ((ta / area.abs()).max(1.0).log2() / 2.0) as usize;
                mip = mip.min(tex[ti].len() - 1).min(if t.cut { 2 } else { 99 });
            }
            for y in lo(1)..hi(1, h) { for x in lo(0)..hi(0, w) {
                let (fx, fy) = (x as f32 + 0.5, y as f32 + 0.5);
                let e = |a: usize, b: usize| ((s[b][0] - s[a][0]) * (fy - s[a][1]) - (s[b][1] - s[a][1]) * (fx - s[a][0])) / area;
                let (a, b, c) = (e(1, 2), e(2, 0), e(0, 1));
                if a < 0.0 || b < 0.0 || c < 0.0 { continue }
                let iz = a * s[0][2] + b * s[1][2] + c * s[2][2];
                if iz <= z[y * w + x] { continue }
                let g = |f: &dyn Fn(&Vx) -> f32| (a * s[0][2] * f(&tri[0].1) + b * s[1][2] * f(&tri[1].1) + c * s[2][2] * f(&tri[2].1)) / iz;
                let mut col = [200.0, 0.0, 200.0]; // magenta = no texture found
                if let Some(ti) = t.tex {
                    let m = &tex[ti][mip];
                    let (u, v) = (g(&|p| p.uv[0]), g(&|p| p.uv[1]));
                    let tx = ((u.rem_euclid(1.0) * m.w as f32) as usize).min(m.w - 1);
                    let ty = ((v.rem_euclid(1.0) * m.h as f32) as usize).min(m.h - 1);
                    let q = &m.d[(ty * m.w + tx) * 4..];
                    if t.cut && q[3] < 110 { continue }
                    col = [q[0] as f32, q[1] as f32, q[2] as f32];
                }
                z[y * w + x] = iz;
                let i = ((oy + y) * img.w + ox + x) * 4;
                for k in 0..3 { img.px[i + k] = (col[k] * g(&|p| p.c[k])).clamp(0.0, 255.0) as u8; }
            } }
        }
    }
}
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let mut lib = Lib::new(Path::new(&a[3]));
    if a[1] == "track" {
        let s = stm::parse(&fs::read(&a[2]).unwrap()).unwrap();
        let theme = a[2].split(['/', '\\']).find(|p| p.starts_with("theme")).unwrap_or("").to_string();
        let tx: Vec<Option<usize>> = s.materials.iter().map(|m| m.textures.first().and_then(|t| lib.get(t.trim_end_matches(".tex"), &theme))).collect();
        let mut tris = vec![];
        for m in s.meshes_for_quality(2) {
            let cut = s.materials[m.material].name.to_lowercase().contains("alpha");
            let f = |i: u32| { let v = &m.vertices[i as usize]; Vx { p: v.pos, uv: v.uv, c: [v.color[0] as f32 / 255.0, v.color[1] as f32 / 255.0, v.color[2] as f32 / 255.0] } };
            for t in m.indices.chunks_exact(3) { tris.push(Tri { v: [f(t[0]), f(t[1]), f(t[2])], tex: tx[m.material], cut }) }
        }
        let (w, h) = (800usize, 450usize);
        let mut img = Img { w: w * 2, h: h * 2, px: vec![0; w * h * 16] };
        let sp = s.spline("race_001").or(s.pvs.splines.iter().find(|s| s.name.starts_with("race"))).expect("no race spline");
        let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
        for p in &sp.points { for k in 0..3 { lo[k] = lo[k].min(p[k]); hi[k] = hi[k].max(p[k]); } }
        let (dx, dz) = (hi[0] - lo[0] + 60.0, hi[2] - lo[2] + 60.0);
        let turn = dz > dx; // lay the long side along the picture
        let mut top = Cam::look([(lo[0] + hi[0]) / 2.0, hi[1] + 400.0, (lo[2] + hi[2]) / 2.0], [(lo[0] + hi[0]) / 2.0, lo[1], (lo[2] + hi[2]) / 2.0], if turn { [1.0, 0.0, 0.0] } else { [0.0, 0.0, -1.0] }, 1.0);
        let (sx, sy) = if turn { (dz, dx) } else { (dx, dz) };
        top.ortho = Some((w as f32 / sx).min(h as f32 / sy));
        let bg = [120, 200, 255];
        draw(&mut img, (0, 0, w, h), &top, &tris, &lib.cache, bg);
        for (k, fr) in [0.08f32, 0.45, 0.8].iter().enumerate() {
            let i = ((sp.points.len() - 1) as f32 * fr) as usize;
            let j = (i + 6).min(sp.points.len() - 1);
            let (p, q) = (sp.points[i], sp.points[j]);
            let d = norm(sub(q, p));
            let eye = [p[0] - d[0] * 5.0, p[1] - d[1] * 5.0 + 3.0, p[2] - d[2] * 5.0];
            let c = Cam::look(eye, [p[0] + d[0] * 15.0, p[1] + d[1] * 15.0, p[2] + d[2] * 15.0], [0.0, 1.0, 0.0], 1.4);
            draw(&mut img, ((k + 1) % 2 * w, (k + 1) / 2 * h, w, h), &c, &tris, &lib.cache, bg);
        }
        fs::write(&a[4], png::encode_rgba(img.w as u32, img.h as u32, &img.px)).unwrap();
    } else {
        let list = fs::read_to_string(&a[2]).unwrap();
        let rows: Vec<&str> = list.lines().map(|l| l.trim_start_matches('\u{feff}')).filter(|l| !l.trim().is_empty()).collect();
        let cols = a.get(5).and_then(|c| c.parse().ok()).unwrap_or(8usize);
        let n = a.get(6).and_then(|c| c.parse().ok()).unwrap_or(220usize);
        let mut img = Img { w: cols * n, h: rows.len().div_ceil(cols) * n, px: vec![] };
        img.px = vec![60; img.w * img.h * 4];
        for (k, row) in rows.iter().enumerate() {
            let mut tris = vec![];
            for file in row.split('|').skip(1) {
                let x = match fs::read(file).map_err(|e| e.to_string()).and_then(|d| xgm::parse(&d)) { Ok(x) => x, Err(e) => { println!("{file}: {e}"); continue } };
                let theme = file.split(['/', '\\']).find(|p| p.starts_with("theme")).unwrap_or("characters").to_string();
                for m in &x.meshes {
                    if m.uvs.is_empty() || m.name.to_lowercase().contains("outline") { continue }
                    let pos = m.transformed_positions();
                    let subs: Vec<(usize, usize, Option<usize>)> = if m.submeshes.is_empty() { vec![(0, m.indices.len(), Some(0))] } else { m.submeshes.iter().map(|s| (s.first_index as usize, 3 * s.tri_count as usize, s.material)).collect() };
                    for (first, count, mat) in subs {
                        let t = mat.and_then(|i| x.materials.get(i)).and_then(|mm| mm.textures.iter().find(|t| t.0 == 0)).map(|t| t.1.trim_end_matches(".tga").to_string());
                        let ti = t.and_then(|t| lib.get(&t, &theme));
                        for c in m.indices[first..first + count].chunks_exact(3) {
                            let f = |i: u16| { let i = i as usize; let l = 0.75 + 0.25 * m.normals.get(i).map_or(1.0, |n| n[1].abs()); Vx { p: pos[i], uv: m.uvs[i], c: [l; 3] } };
                            tris.push(Tri { v: [f(c[0]), f(c[1]), f(c[2])], tex: ti, cut: false });
                        }
                    }
                }
            }
            let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
            for t in &tris { for v in &t.v { for c in 0..3 { lo[c] = lo[c].min(v.p[c]); hi[c] = hi[c].max(v.p[c]); } } }
            if tris.is_empty() { println!("empty: {row}"); continue }
            let mid = [(lo[0] + hi[0]) / 2.0, (lo[1] + hi[1]) / 2.0, (lo[2] + hi[2]) / 2.0];
            let r = dot(sub(hi, lo), sub(hi, lo)).sqrt() / 2.0;
            let zup = row.contains("characters");
            let (dir, up) = if zup { (norm([0.6, 1.0, 0.35]), [0.0, 0.0, 1.0]) } else { (norm([0.8, 0.55, 1.0]), [0.0, 1.0, 0.0]) };
            let dist = r * 3.0 + 0.5;
            let cam = Cam::look([mid[0] + dir[0] * dist, mid[1] + dir[1] * dist, mid[2] + dir[2] * dist], mid, up, 2.8);
            draw(&mut img, (k % cols * n + 1, k / cols * n + 1, n - 2, n - 2), &cam, &tris, &lib.cache, [90, 110, 130]);
        }
        for p in img.px.chunks_exact_mut(4) { p[3] = 255 }
        fs::write(&a[4], png::encode_rgba(img.w as u32, img.h as u32, &img.px)).unwrap();
    }
    println!("{} missing textures: {:?}", a[4], lib.missing);
}
