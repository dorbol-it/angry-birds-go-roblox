//! clouds <track.stm> ...: far clouds (ABG_ENV1_Cloud): their piece of the exported track and the phase of their movement (vertex alpha)
use abgtool::stm;
fn main() {
    for f in std::env::args().skip(1) {
        let s = stm::parse(&std::fs::read(&f).unwrap()).unwrap();
        println!("== {f}");
        for m in &s.meshes_for_quality(2) {
            let n = &s.materials[m.material as usize].name;
            if !n.contains("_Cloud") { continue }
            let a: Vec<u8> = m.vertices.iter().map(|v| v.color[3]).collect();
            let (lo, hi) = (a.iter().min().unwrap(), a.iter().max().unwrap());
            println!("{}|{}|m{:03}|{}|{}|{}|{}", m.section_name, m.submesh, m.material, n, lo, hi, a.len());
        }
    }
}