//! moving <track.stm>...: which pieces of the moving materials have one shake phase (vertex alpha) and which a gradient
use abgtool::stm;
use std::collections::HashMap;
fn root(p: &mut Vec<usize>, i: usize) -> usize { let mut i = i; while p[i] != i { p[i] = p[p[i]]; i = p[i]; } i }
fn main() {
    for f in std::env::args().skip(1) {
        let s = stm::parse(&std::fs::read(&f).unwrap()).unwrap();
        println!("== {f}");
        if std::env::var("MATS").is_ok() { for (i, m) in s.materials.iter().enumerate() { if ["TerrainSea~", "WaterFall", "TerrainWater", "CloudSurface", "TerrainScroll", "NorthernLights", "Icefall", "Wave"].iter().any(|k| m.name.contains(k)) { println!("  m{i:03} {}", m.name) } } continue }
        let mut all: HashMap<String, Vec<(f32, f32, [f32; 3], [f32; 3], usize)>> = HashMap::new();
        for m in &s.meshes_for_quality(2) {
            let name = s.materials[m.material as usize].name.clone();
            if !["CrowdAnim", "RimAnim", "FogAnim", "Wave", "TerrainSea", "WaterFall", "TerrainWater", "Scroll", "CloudSurface", "Icefall"].iter().any(|k| name.contains(k)) { continue }
            let mut ids: HashMap<[u32; 3], usize> = HashMap::new();
            let idx: Vec<usize> = m.vertices.iter().map(|v| { let n = ids.len(); *ids.entry(v.pos.map(f32::to_bits)).or_insert(n) }).collect();
            let mut p: Vec<usize> = (0..ids.len()).collect();
            for t in m.indices.chunks_exact(3) { let (a, b, c) = (root(&mut p, idx[t[0] as usize]), root(&mut p, idx[t[1] as usize]), root(&mut p, idx[t[2] as usize])); p[a] = b; let b = root(&mut p, b); p[b] = c; }
            let mut g: HashMap<usize, (f32, f32, [f32; 3], [f32; 3], usize)> = HashMap::new();
            for (i, v) in m.vertices.iter().enumerate() { let r = root(&mut p, idx[i]); let e = g.entry(r).or_insert((9.0, -1.0, [f32::MAX; 3], [f32::MIN; 3], 0)); let w = v.color[3] as f32 / 255.0; e.0 = e.0.min(w); e.1 = e.1.max(w); e.4 += 1; for k in 0..3 { e.2[k] = e.2[k].min(v.pos[k]); e.3[k] = e.3[k].max(v.pos[k]); } }
            all.entry(name).or_default().extend(g.into_values());
        }
        for (n, l) in all {
            let one = l.iter().filter(|c| c.1 - c.0 < 0.01).count();
            let mut w: Vec<i32> = l.iter().filter(|c| c.1 - c.0 < 0.01).map(|c| (c.0 * 255.0).round() as i32).collect(); w.sort(); w.dedup();
            let big = l.iter().max_by_key(|c| c.4).unwrap();
            println!("{n}: {} pieces, {one} with one phase ({} phases {:?}), {} verts, biggest alpha {:.2}..{:.2} size {:?}", l.len(), w.len(), &w[..w.len().min(12)], l.iter().map(|c| c.4).sum::<usize>(), big.0, big.1, [0, 1, 2].map(|k| (big.3[k] - big.2[k]).round()));
        }
    }
}