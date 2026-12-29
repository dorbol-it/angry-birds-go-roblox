// Does the 2.9.2 OBB hold anything the APK does not? Compares every OBB file with assets/ by content.
const fs = require('fs'), path = require('path'), { parse, read } = require('./kpx.js'), root = __dirname + '/../source_292_xapk/';
const d = fs.readFileSync(root + 'Android/obb/com.rovio.angrybirdsgo/main.29200.com.rovio.angrybirdsgo.obb'); let same = 0;
for (const e of parse(d)) { const p = path.join(root, 'apk/assets', e.name); if (!fs.existsSync(p)) console.log('only in OBB', e.name); else if (!fs.readFileSync(p).equals(read(d, e))) console.log('differs', e.name); else same++; }
console.log('identical', same);
