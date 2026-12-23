import { plan } from './ci-plan.mjs'
import { spawnSync, execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, readFileSync, writeFileSync, existsSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

export const suites = ['permissions', 'recording', 'editor', 'collection', 'video', 'privacy', 'selection', 'visual']
export function runSuites(names, run, save) {
  const results = []
  for (const suite of names) {
    const start = Date.now()
    try {
      run(suite)
      results.push({ suite, passed: true, durationMs: Date.now() - start })
    } catch (e) {
      results.push({ suite, passed: false, durationMs: Date.now() - start, error: e.message })
    }
    save(results)
  }
  return results.every(r => r.passed)
}

export function validateReport(text, version, language, suite) {
  const lines = text.trim().split('\n')
  if (lines[0] !== `Recorte ${version} · ${language} · UI tests` ||
      !lines.includes('Suite ' + suite) || lines.at(-1) !== 'Finished' ||
      lines.some(line => line.startsWith('FAILED'))) throw Error('Missing or incomplete desktop report')
}

export function changedSuites(git = args => execFileSync('git', args, { encoding: 'utf8' })) {
  const base = git(['merge-base', 'origin/main', 'HEAD']).trim()
  const paths = [
    git(['diff', '--no-renames', '--name-only', '-z', base, '--']),
    git(['ls-files', '--others', '--exclude-standard', '-z'])
  ].flatMap(output => output.split('\0').filter(Boolean))
  const selection = plan(paths)
  return selection.mode === 'full' ? suites : selection.suites
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [requested = 'all', locale = 'en', ...extra] = process.argv.slice(2)
  if (extra.length || ![...suites, 'all', 'changed'].includes(requested) ||
      !/^[a-z]{2}(-[A-Za-z]+)?$/.test(locale) || !existsSync('Resources/' + locale + '.lproj')) {
    throw Error('Expected a suite and an optional supported language')
  }
  const names = requested === 'changed' ? changedSuites() : requested === 'all' ? suites : [requested]
  if (!names.length) {
    console.log('Documentation only. No desktop suites selected.')
    process.exit(0)
  }
  console.warn('Desktop QA will open windows and take focus. Press Ctrl-C to cancel.', names)
  if (process.stdin.isTTY) await new Promise(resolve => setTimeout(resolve, 3000))
  if (requested === 'changed') execFileSync('zsh', ['qa.sh'], { stdio: 'inherit' })
  const app = 'Recorte UI Test.app'
  const source = join('Artifacts/QA', app)
  execFileSync('codesign', ['--verify', '--strict', '--deep', source])
  const root = mkdtempSync('Artifacts/Suites-')
  console.log('Desktop reports in', root)
  const version = readFileSync('VERSION', 'utf8').trim()
  const ok = runSuites(names, suite => {
    const folder = join(root, suite)
    mkdirSync(folder)
    const bundle = join(folder, app)
    execFileSync('ditto', [source, bundle])
    const result = spawnSync(join(bundle, 'Contents/MacOS/Recorte'),
      ['--suite', suite, '-AppleLanguages', '(' + locale + ')'],
      { timeout: 180000, killSignal: 'SIGKILL', stdio: 'inherit' })
    if (result.error) throw result.error
    if (result.status !== 0) throw Error('Exit ' + (result.signal ?? result.status))
    validateReport(readFileSync(join(folder, 'screen-tests.txt'), 'utf8'), version, locale, suite)
  }, results => {
    writeFileSync(join(root, 'results.json'), JSON.stringify({ version, locale, results }, null, 2))
    console.log(results.at(-1))
  })
  if (!ok) process.exitCode = 1
}
