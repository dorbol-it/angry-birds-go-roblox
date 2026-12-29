//! Are all triangles of a kart read? xgm_gaps <file.xgm> ...
use abgtool::xgm;
fn main() { for p in std::env::args().skip(1) {
    let Ok(d) = std::fs::read(&p) else { continue }; let x = xgm::parse(&d).unwrap();
    for m in &x.meshes {
        let mut used = vec![false; m.positions.len()]; for i in &m.indices { if (*i as usize) < used.len() { used[*i as usize] = true } }
        let mut sub = vec![false; m.positions.len()]; let mut cover = 0;
        for s in &m.submeshes { cover += 3 * s.tri_count as usize; for i in &m.indices[s.first_index as usize..(s.first_index as usize + 3 * s.tri_count as usize).min(m.indices.len())] { sub[*i as usize] = true } }
        println!("{}: mesh {:?} points {} indices {} in submeshes {} unused points {} / {}  submeshes {:?}", p.rsplit(['/', '\\']).next().unwrap(), m.name, m.positions.len(), m.indices.len(), cover, used.iter().filter(|u| !**u).count(), sub.iter().filter(|u| !**u).count(), m.submeshes.iter().map(|s| (s.first_index, s.tri_count, s.material.map(|i| x.materials.get(i).map(|q| q.name.clone())))).collect::<Vec<_>>());
    }
} }
