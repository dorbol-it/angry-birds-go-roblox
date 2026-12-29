const d = require('fs').readFileSync(process.argv[2]), s = +(process.argv[3] || 0), n = +(process.argv[4] || 256);
for (let i = s; i < s + n; i += 16) { const b = d.subarray(i, i + 16); console.log(i.toString(16).padStart(6, '0'), b.toString('hex').replace(/(.{8})/g, '$1 '), b.toString('latin1').replace(/[^\x20-\x7e]/g, '.')); }
