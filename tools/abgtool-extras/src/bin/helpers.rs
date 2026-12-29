//! helpers <data root> <out.json>: the named points of every track (effects, animated scenery, signs): track -> list of [name, 16 numbers]
use abgtool::stm;
use std::{env, fs, path::Path};
fn main() {
    let a: Vec<String> = env::args().collect();
    let mut out = vec![];
    for theme in 2..=6 {
        for run in 0..=9 {
            let p = Path::new(&a[1]).join(format!("environments/theme{theme:03}/tracks/run{run:03}/track.stm"));
            let Ok(d) = fs::read(&p) else { continue };
            let t = stm::parse(&d).unwrap();
            let l: Vec<String> = t.pvs.helpers.iter().map(|h| format!("[{:?},{:?}]", h.name, h.matrix)).collect();
            out.push(format!("\"theme{theme:03}_run{run:03}\":[{}]", l.join(",\n")));
        }
    }
    fs::write(&a[2], format!("{{{}}}", out.join(",\n"))).unwrap();
}