import { execFileSync } from 'node:child_process'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('../', import.meta.url))

// Inspect the inline Markdown links and ATX headings used in the project guide.
export function checkGuide(directory) {
  const read = file => readFileSync(join(directory, file), 'utf8')
  const pages = ['README.md', ...readdirSync(join(directory, 'docs'))
    .filter(file => file.endsWith('.md')).map(file => 'docs/' + file)]
  const errors = []
  const visuals = new Set()
  const version = read('VERSION').trim()
  if (!version || !read('README.md').includes('**' + version + ' ·')) {
    errors.push('README.md must show the current VERSION (' + version + ')')
  }
  for (const page of pages) {
    const markdown = read(page).replace(/^```[^]*?^```/gm, '')
    const links = [...markdown.matchAll(/\]\(([^)\s]+)\)/g), ...markdown.matchAll(/<img\b[^>]*\bsrc=["']([^"']+)["']/gi)]
    for (const [, url] of links) {
      if (/^(https?:|mailto:)/i.test(url)) continue
      const [path, anchor] = url.split('#')
      const target = path ? join(dirname(page), decodeURIComponent(path)) : page
      const stat = target.startsWith('../') ? null : statSync(join(directory, target), { throwIfNoEntry: false })
      if (!stat || (stat.isFile() && !stat.size)) {
        errors.push(page + ' has a missing or empty target ' + url)
        continue
      }
      if (/\.(png|gif|jpe?g|webp|svg)$/i.test(target)) {
        if (!stat.isFile()) errors.push(page + ' expected an image file at ' + url)
        visuals.add(target)
      }
      if (anchor && target.endsWith('.md')) {
        const headings = [...read(target).matchAll(/^#{1,6}\s+(.+)$/gm)]
          .map(([, title]) => title.trim().toLowerCase().replace(/[^\p{L}\p{N}_ -]/gu, '').replaceAll(' ', '-'))
        if (!headings.includes(anchor)) errors.push(page + ' has a broken section link ' + url)
      }
    }
  }
  if (!/!\[[^\]]*\]\([^)]+\)/.test(read('README.md'))) errors.push('README.md must include visual examples')
  return { errors, visuals, pages }
}

export function checkReview(changed, visuals, body = '') {
  if (!changed.some(file => /^(Sources|Resources|Installer)\//.test(file))) return []
  const errors = []
  const note = body.replace(/<!--[\s\S]*?-->/g, '')
  if (!changed.includes('README.md') && !/^README unchanged — \S.+/mi.test(note)) {
    errors.push('Update README.md or explain why it is current in the PR with “README unchanged — …”.')
  }
  if (!changed.some(file => visuals.has(file)) && !/^Screenshots unchanged — \S.+/mi.test(note)) {
    errors.push('Refresh affected visuals or explain why in the PR with “Screenshots unchanged — …”.')
  }
  return errors
}

if (resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const { errors, visuals, pages } = checkGuide(root)
  if (process.argv.includes('--pr')) {
    const { pull_request: pr } = JSON.parse(readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8'))
    const changed = execFileSync('git', ['diff', '--name-only', '-z', pr.base.sha, 'HEAD', '--'],
      { cwd: root, encoding: 'utf8' }).split('\0')
    errors.push(...checkReview(changed, visuals, pr.body ?? ''))
  }
  console.log('Checked', pages.length, 'pages and', visuals.size, 'linked visuals.')
  for (const error of errors) console.error(error)
  if (errors.length) process.exitCode = 1
}
