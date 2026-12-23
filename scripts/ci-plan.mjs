import { execFileSync } from 'node:child_process'
import { appendFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

export function plan(paths, full = false) {
  const docs = !full && paths.length > 0 && paths.every(p => /^(docs\/|README\.md$|AGENTS\.md$)/.test(p))
  const suites = new Set()
  for (const p of paths) {
    if (/^(docs\/|README\.md$|AGENTS\.md$)/.test(p)) continue
    if (/^(Sources|Tests)\/(RecortePII|Privacy)(Tests)?\//.test(p)) suites.add('privacy')
    else if (/^(Sources|Tests)\/VideoStudio(Tests)?\//.test(p)) {
      suites.add('video')
      suites.add('recording')
    } else if (/^(Sources|Tests)\/ImageEditing(Tests)?\//.test(p)) {
      suites.add('editor')
      suites.add('privacy')
      suites.add('visual')
    } else full = true
  }
  return {mode: docs ? 'docs' : full || !suites.size ? 'full' : 'focused', suites: [...suites]}
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const pr = process.env.GITHUB_EVENT_NAME === 'pull_request'
  const paths = pr ? execFileSync('git', ['diff','--name-only','--no-renames','-z','HEAD^1','HEAD'],
    {encoding:'utf8'}).split('\0').filter(Boolean) : []
  const result = plan(paths,!pr)
  console.log(result)
  appendFileSync(process.env.GITHUB_OUTPUT, 'mode='+result.mode+'\nsuites='+JSON.stringify(result.suites)+'\n')
}
