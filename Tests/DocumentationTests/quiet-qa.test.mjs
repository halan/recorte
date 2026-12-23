import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, writeFileSync, copyFileSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { spawnSync } from 'node:child_process'

// Exercise the real dispatchers in a disposable project without starting AppKit.
function fixture(t) {
  const cwd = mkdtempSync(join(tmpdir(), 'recorte-qa-'))
  t.after(() => rmSync(cwd, { recursive: true, force: true }))
  for (const dir of ['scripts', 'Tests/DocumentationTests', 'Resources/en.lproj', 'Artifacts/QA/Recorte UI Test.app/Contents/MacOS'])
    mkdirSync(join(cwd, dir), { recursive: true })
  for (const file of ['dev', 'qa-local.sh', 'qa.sh']) copyFileSync(file, join(cwd, file))
  function stub(file, code) {
    writeFileSync(join(cwd, file), '#!/bin/zsh\n' + code + '\n', { mode: 0o755 })
  }
  stub('Tests/DocumentationTests/example.test.mjs', 'exit 0')
  stub('codesign', 'exit 0')
  stub('node', 'echo "node $*"')
  stub('unit.sh', 'echo "units $RECORTE_SNAPSHOTS"; exit ${FAIL_UNITS:-0}')
  stub('build.sh', `echo "build $QA"
if [[ $QA != 1 ]]; then
  bin="$RECORTE_BUILD_DIR/Recorte.app/Contents/MacOS"
  mkdir -p "$bin"
  printf '#!/bin/zsh\\necho "Localizable · en ·"\\n' > "$bin/Recorte"
  chmod +x "$bin/Recorte"
fi`)
  for (const file of ['scripts/qa-desktop.sh', 'Artifacts/QA/Recorte UI Test.app/Contents/MacOS/Recorte'])
    stub(file, 'echo DESKTOP')
  return (args, extra = {}) => spawnSync('zsh', args, {
    cwd, encoding: 'utf8', env: { PATH: cwd + ':/usr/bin:/bin', ...extra }
  })
}

test('default QA never starts the desktop harness', t => {
  const run = fixture(t)
  for (const args of [['dev', 'qa'], ['qa-local.sh'], ['qa.sh']]) {
    const result = run(args)
    assert.equal(result.status, 0, result.stderr)
    assert.doesNotMatch(result.stdout, /DESKTOP/)
    if (args[0] !== 'qa.sh') assert.match(result.stdout, /units compare/)
  }
})

test('quiet failure preserves exit code and reports pending work', t => {
  const result = fixture(t)(['dev', 'qa'], { FAIL_UNITS: '7' })
  assert.equal(result.status, 7)
  assert.match(result.stdout, /failed • Swift tests/)
  assert.match(result.stdout, /pending • Signed release/)
  assert.doesNotMatch(result.stdout, /DESKTOP/)
})

test('explicit desktop dispatch stays available', t => {
  const result = fixture(t)(['dev', 'desktop', 'en'])
  assert.equal(result.status, 0)
  assert.match(result.stdout, /DESKTOP/)
})
