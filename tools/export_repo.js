// The public copy of this project: only our own code and documentation, nothing of the original game. node tools/export_repo.js [name of the owner]
// Reads docs/public (README, licence, guides) and docs/studio (helpers of the place), writes github/. What goes in is listed here; the check at the end
// stops at anything that looks like game data or personal data.
const fs = require('fs'), path = require('path'), { spawnSync } = require('child_process')
const ROOT = path.join(__dirname, '..').replace(/\\/g, '/') + '/', OUT = ROOT + 'github/'
const read = f => fs.readFileSync(ROOT + f, 'utf8').replace(/^\uFEFF/, '').replace(/\r\n/g, '\n')
const put = (f, t) => { fs.mkdirSync(path.dirname(OUT + f), { recursive: true }); fs.writeFileSync(OUT + f, t) }
const must = (t, a, b) => { if (t.split(a).length !== 2) throw Error(`"${a.slice(0, 60)}" is not there exactly once`); return t.replace(a, () => b) }
const noIds = t => t.replace(/\b\d{11,16}\b/g, '0') // numbers of uploaded pictures and places
const plain = t => t.replace(/(the |at the )?user's wish\b/g, (m, a) => (a && a.startsWith('at') ? 'by ' : '') + 'our choice').replace(/\bThe user's\b/g, 'Our').replace(/\bthe user's\b/g, 'our').replace(/\bthe user (did|wants|asked)\b/g, (m, v) => 'we ' + (v === 'wants' ? 'want' : v)).replace(/\bby the user\b/g, 'by us').replace('see DISCONNECTED.md', 'see PORT_STATUS.md')
const walk = d => fs.readdirSync(ROOT + d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(d + '/' + e.name) : [d + '/' + e.name])

if (fs.existsSync(OUT)) for (const n of fs.readdirSync(OUT)) if (n !== '.git') fs.rmSync(OUT + n, { recursive: true })

// ---- plain values (weights, prices, limits, volumes). Everything designed or written stays out: texts, stories, what stands where on a track, effects, animations, shapes, layouts
const VALUES = ['Bodywork', 'Bosses', 'Challenges', 'Clouds', 'Karts', 'Look', 'Progression', 'Scoring', 'Shadows', 'Shaking', 'Sounds', 'Surfaces', 'Tweakables']
for (const n of VALUES) {
  let t = read(`roblox/src/ABG/Data/${n}.luau`)
  if (n === 'Challenges') t = '-- The sentences of the game are left out here (text = ""); tools/gen_challenges.js writes them from your own copy.\n' + t.replace(/\btext = "(?:[^"\\]|\\.)*"/g, 'text = ""')
  if (n === 'Sounds') t = t.replace(/S\.Ids = \{[^}]*\}/, m => m.replace(/= \d{9,}/g, '= 0'))
  put(`roblox/src/ABG/Data/${n}.luau`, t)
}
// ---- the game: everything else but Data and Models, which are made from the original files
for (const f of walk('roblox/src')) {
  if (/\/(Data|Models)\//.test(f)) continue
  let t = noIds(read(f))
  if (f.endsWith('ProgressServer.server.luau')) {
    t = must(t, "-- the user's wish: the maker's purse is never empty and all birds are theirs.", '-- Test aid: a purse that is never empty and all birds, for the players in this list ([UserId] = true).')
    t = t.replace(/local ENDLESS, FULL = \{\[\d+\] = true\}/, 'local ENDLESS, FULL = {} :: {[number]: boolean}')
  }
  put(f, plain(t))
}
// ---- templates: the lists of uploaded pictures and places, with 0 instead of our numbers
for (const n of ['Images', 'FxTextures', 'LookTextures', 'Places', 'Store']) {
  const t = noIds(read(`roblox/src/ABG/Data/${n}.luau`)).replace(/\b\d{10}\b/g, '0').split('\n').filter(l => !/^--/.test(l)).join('\n')
  put(`roblox/templates/${n}.luau`, `-- Template: put your own numbers here and save it as roblox/src/ABG/Data/${n}.luau\n` + t)
}
// ---- tools. Left out: what belongs to one particular download
const SKIP = /^(decrypt_datasave|dex|dex_fold|obb_compare|cams)\.js$/
for (const n of fs.readdirSync(ROOT + 'tools')) {
  if (!/\.(js|ps1|luau|json)$/.test(n) || SKIP.test(n)) continue
  let t = read('tools/' + n)
  if (n !== 'export_repo.js') t = noIds(t).replace("process.chdir('C:/projects/angryb');", '').replace("require('C:/projects/angryb/tools/png.js')", "require('./png.js')")
    .replace("'C:/projects/angryb/roblox/karts/'", "'roblox/karts/'").replace('$root="C:\\projects\\angryb"', '$root=(Split-Path $PSScriptRoot -Parent)')
  put('tools/' + n, n === 'export_repo.js' ? t : plain(t))
}
// ---- abgtool is not ours: only our additions, and our changes as a patch
for (const f of walk('tools/abgtool/src/bin')) put(f.replace('tools/abgtool/', 'tools/abgtool-extras/'), read(f))
let patch = ''
for (const n of ['kpx.rs', 'stm.rs', 'xgm.rs', 'xgt.rs', 'xox.rs']) {
  const tmp = d => { const p = `${require('os').tmpdir()}/abgpatch/${d}/abgtool/src/`; fs.mkdirSync(p, { recursive: true }); return p }
  fs.writeFileSync(tmp('a') + n, read(`angry-birds-go-rust/abgtool/src/${n}`)); fs.writeFileSync(tmp('b') + n, read(`tools/abgtool/src/${n}`))
  const r = spawnSync('git', ['-c', 'core.autocrlf=false', 'diff', '--no-index', '--no-prefix', '-U2', `a/abgtool/src/${n}`, `b/abgtool/src/${n}`], { cwd: require('os').tmpdir() + '/abgpatch', encoding: 'utf8' })
  if (r.status !== 1) throw Error('git diff ' + n + ': ' + (r.error || r.stderr))
  patch += r.stdout
}
put('tools/abgtool-extras/abgtool-187.patch', patch)
// ---- helpers that live in the place, and the documentation
for (const f of walk('docs/studio')) put('roblox/studio/' + path.basename(f), read(f))
for (const f of walk('docs/public')) put(f.slice('docs/public/'.length), read(f).replace('@OWNER@', process.argv[2] || 'the authors of angry-birds-go-roblox'))
let p = noIds(read('PROBLEMS.md'))
p = p.slice(p.indexOf('## Looks wrong on the screen'))
p = '# Solved problems\n\nWhat went wrong while porting, why, and what helped. These are working notes. `insert_asset`, `screen_capture`, `video_capture` and the like are tools of the MCP server built into Roblox Studio.\n\n' + p
for (const [a, b] of [['ask the user to open the window, or say that it was not looked at', 'open the window'], ['when the user writes something meanwhile, running', 'running'], ['stop it if we started it; ask first if the user did', 'stop it']]) p = must(p, a, b)
put('docs/PROBLEMS.md', p)

// ---- the check
const all = [], bad = []; let size = 0
;(function w(d) { for (const e of fs.readdirSync(OUT + d, { withFileTypes: true })) if (e.name !== '.git') e.isDirectory() ? w(d + e.name + '/') : all.push(d + e.name) })('')
const LOOK = [['asset number', /\b\d{11,16}\b/], ['mail address', /[\w.]+@(gmail|outlook|hotmail|icloud|yahoo)\.\w+/i], ['folder of a computer', /C:[\\/]+(Users|projects)/i], ['key', /ghp_\w{10}|github_pat_\w{10}|_\|WARNING:-DO-NOT-SHARE/], ['packed data', /[A-Za-z0-9+/]{300,}/]]
for (const f of all) {
  const b = fs.readFileSync(OUT + f), s = b.toString('utf8'); size += b.length
  if (!/(\.(luau|js|ps1|rs|md|json|patch)|LICENSE|\.gitignore)$/.test(f)) bad.push(f + ': kind of file')
  const value = VALUES.some(n => f === `roblox/src/ABG/Data/${n}.luau`)
  if (b.length > (value ? 200000 : 130000)) bad.push(f + ': ' + b.length + ' bytes')
  if (b.includes(0)) bad.push(f + ': binary')
  if (/\/(Data|Models)\//.test(f) && !value) bad.push(f + ': made from game data')
  if (value && (s.replace(/--.*/g, '').match(/"[^"]*[a-z]+ [a-z]+ [a-z]+[^"]*"/gi) || []).length) bad.push(f + ': sentences')
  if (f !== 'tools/export_repo.js') for (const [n, r] of LOOK) if (r.test(s)) bad.push(`${f}: ${n}: ${s.match(r)[0].slice(0, 60)}`)
}
console.log(all.length, 'files', Math.round(size / 1024) + ' KB')
if (bad.length) { console.log('NOT CLEAN\n' + bad.join('\n')); process.exit(1) }
console.log('clean')
