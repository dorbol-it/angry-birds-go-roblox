// Are the constants the Rust port read from the 2.9.x library also in the 1.8.7 one? node lib_check.js
const fs = require('fs'), d = fs.readFileSync('source_187/lib/armeabi-v7a/libABK.so');
const f32 = a => { const b = Buffer.alloc(a.length * 4); a.forEach((v, i) => b.writeFloatLE(v, i * 4)); return b; }, u32 = a => { const b = Buffer.alloc(a.length * 4); a.forEach((v, i) => b.writeUInt32LE(v >>> 0, i * 4)); return b; };
const find = (n, b) => { const o = []; let p = -1; while ((p = d.indexOf(b, p + 1)) >= 0 && o.length < 5) o.push('0x' + p.toString(16)); console.log(n.padEnd(46), o.length ? 'FOUND ' + o.join(' ') : 'not found'); return o; };
find('pull curve, 8 pairs', f32([0.17, 0.13, 0.23, 0.18, 0.28, 0.24, 0.32, 0.30, 0.37, 0.40, 0.46, 0.50, 0.71, 0.70, 0.96, 1.0]));
find('slip curve start', f32([0, 0.25, 0.5, 0.75, 1, 1, 1, 1]));
const mats = { 1: [0, 0, 1.5, 12, 0.15, 0.03], 2: [0.6, 0.03, 1.45, 12, 0.15, 0.04], 3: [0.1, 0.05, 1.3, 14, 0.15, 0.15], 13: [0.04, 0.04, 1, 16, 0.18, 0.1], 15: [0.04, 0.02, 0.2, 16, 0.18, 0.1], 32: [0.6, 0.03, 1.45, 12, 0.15, 0.04] };
const hit = {}; for (const k in mats) hit[k] = find('surface material ' + k, f32(mats[k]));
if (hit[2].length) { // dump the table around material 2 (rows of 9 or 10 floats)
  const at = parseInt(hit[2][0]); for (const st of [36, 40, 44, 48]) { const r = at - st; if (Math.abs(d.readFloatLE(r + 8) - 1.5) < 1e-4 && Math.abs(d.readFloatLE(r + 12) - 12) < 1e-4) { console.log('row size', st); for (let i = 0; i < 38; i++) { const o = r + st * i; console.log(String(i + 1).padStart(3), Array.from({ length: st / 4 }, (_, k) => +d.readFloatLE(o + 4 * k).toFixed(4)).join(' ')); } break; } }
}
for (const [n, v] of [['launch 8.4 (as literal)', 8.4], ['-3000 pull force', -3000], ['36000 boost pad', 36000], ['0.27 launch threshold', 0.27]]) find(n, f32([v]));
const t = d.toString('latin1'); for (const s of ['_ZN4CCar9IntegrateEv', 'IntegrateSteering', 'GetLaunchVelocity', 'GetLaunchSpeedScale', 'UpdateSlingshotLaunch', 'SetRearCam', 'GetCamBehindMod', 'CopyWithMods', 'm_fBelowMinSpeedThrust', 'm_fMinDesiredSpeed', 'm_fSteerAdjRate', 'm_fAirborneSteerScale', 'm_fAirborneRotation', 'm_fMaxDesiredSpeed', 'BaseKartValueIndex', 'NumUpgradeLevels', 'top_speed', 'CModSpec']) { const p = t.indexOf(s); let nm = ''; if (p >= 0) { let a = p, b = p; while (d[a - 1] > 31 && d[a - 1] < 127) a--; while (d[b] > 31 && d[b] < 127) b++; nm = t.slice(a, Math.min(b, a + 120)); } console.log(s.padEnd(26), p < 0 ? 'no' : nm); }
