import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, statSync } from 'node:fs'

const html = readFileSync('docs/index.html', 'utf8')
const script = readFileSync('docs/site.js', 'utf8')

test('Pages assets and gallery resolve under the project subdirectory', () => {
  const base = new URL('https://halan.github.io/recorte/')
  const assets = [...html.matchAll(/(?:src|href)="([^"#]+)"/g)].map(match => match[1])
  const demos = [...script.matchAll(/^  \['([a-z-]+)',/gm)].map(match => match[1])
  assert.equal(demos.length, html.match(/aria-pressed="/g).length)
  assert.ok(demos.length > 0)
  assets.push(...demos.map(name => 'screenshots/' + name + '.png'))
  assets.push(html.match(/property="og:image" content="([^"]+)"/)[1])
  for (const path of assets) {
    const url = new URL(path, base)
    if (url.origin === 'https://github.com') continue
    assert.ok(url.href.startsWith(base.href), path)
    if (url.href === base.href) continue
    const file = statSync('docs/' + url.href.slice(base.href.length))
    assert.ok(file.isFile() && file.size > 0, path)
  }
})

test('the copyable installation commands match the setup guide', () => {
  const commands = html.match(/<pre><code>([^<]+)<\/code>/)[1]
  assert.ok(readFileSync('docs/SETUP.md', 'utf8').includes(commands))
})
