// The check of the public repository (npm run check): the tools have no syntax errors, and nothing is in it that does not belong there:
// game files, numbers of uploads, keys, personal data. Links between the documents have to lead somewhere.
const fs = require('fs'), path = require('path'), { spawnSync } = require('child_process')
const ROOT = path.join(__dirname, '..'), git = spawnSync('git', ['ls-files', '-co', '--exclude-standard'], { cwd: ROOT, encoding: 'utf8' })
if (git.status !== 0) { console.log('git is needed for this check'); process.exit(1) }
const files = git.stdout.trim().split('\n').filter(f => fs.existsSync(path.join(ROOT, f))), bad = []
const TEXT = /(\.(luau|js|ps1|rs|md|json|yml|patch)|(^|\/)(LICENSE|\.gitignore|\.gitattributes|\.editorconfig))$/
const NOT = [['number of an upload', /(?<![\d.])\d{11,16}\b/], ['mail address', /[\w.]+@(gmail|outlook|hotmail|icloud|yahoo)\.\w+/i], ['folder of a computer', /C:[\\/]+(Users|projects)/i], ['key', /ghp_\w{10}|github_pat_\w{10}|_\|WARNING:-DO-NOT-SHARE/], ['packed data', /[A-Za-z0-9+/]{300,}/]]
for (const f of files) {
  const b = fs.readFileSync(path.join(ROOT, f)), t = b.toString('utf8')
  if (!TEXT.test(f) || b.includes(0)) { bad.push(f + ': only text files belong here'); continue }
  if (b.length > 200000) bad.push(f + ': larger than 200 KB')
  if (!/tools\/(check|export)_repo\.js$/.test(f)) for (const [n, r] of NOT) if (r.test(t)) bad.push(`${f}: ${n}`)
  if (f.endsWith('.js')) { const r = spawnSync(process.execPath, ['--check', path.join(ROOT, f)], { encoding: 'utf8' }); if (r.status !== 0) bad.push(f + ': ' + r.stderr.trim().split('\n').slice(0, 5).join(' ')) }
  if (f.endsWith('.json')) try { JSON.parse(t) } catch (e) { bad.push(`${f}: ${e.message}`) }
  if (f.endsWith('.md')) for (const m of t.matchAll(/\]\((?!https?:|#|mailto:)([^)#\s]+)(#[^)]*)?\)/g)) if (!fs.existsSync(path.join(ROOT, path.dirname(f), m[1]))) bad.push(`${f}: the link to ${m[1]} leads nowhere`)
}
console.log(bad.length ? bad.join('\n') + `\n\n${bad.length} problems in ${files.length} files` : `${files.length} files, all fine`)
process.exit(bad.length ? 1 : 0)
