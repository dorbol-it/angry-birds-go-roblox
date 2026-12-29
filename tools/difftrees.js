// Compare two folders by relative path and SHA-1. usage: node difftrees.js A B
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const walk = (r, d = r, o = {}) => { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) walk(r, p, o); else o[path.relative(r, p).replace(/\\/g, '/')] = p; } return o; };
const h = p => crypto.createHash('sha1').update(fs.readFileSync(p)).digest('hex');
const [a, b] = [walk(process.argv[2]), walk(process.argv[3])];
const show = (t, l) => { console.log(t, l.length); l.slice(0, 60).forEach(x => console.log('   ', x)); };
show('only in A', Object.keys(a).filter(k => !b[k]));
show('only in B', Object.keys(b).filter(k => !a[k]));
const common = Object.keys(a).filter(k => b[k]);
show('different', common.filter(k => h(a[k]) !== h(b[k])));
console.log('common', common.length);
