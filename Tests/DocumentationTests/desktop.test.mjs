import test from 'node:test'
import assert from 'node:assert/strict'
import { runSuites, validateReport } from '../../scripts/desktop.mjs'

test('a failed Collection process does not suppress video or privacy results', () => {
  const saved = []
  const ok = runSuites(['collection', 'video', 'privacy'], suite => {
    if (suite === 'collection') throw Error('simulated crash')
  }, results => saved.push(results.map(r => r.passed)))
  assert.equal(ok, false)
  assert.deepEqual(saved, [[false], [false, true], [false, true, true]])
})
test('reject stale, incomplete, mismatched and failed reports', () => {
  const text = 'Recorte 1 · en · UI tests\nSuite editor\nFinished\n'
  validateReport(text, '1', 'en', 'editor')
  for (const invalid of [text.replace('1', '2'), text.replace('editor', 'video'), text.replace('en', 'de'),
    text.replace('Finished', ''), text.replace('Finished', 'FAILED test\nFinished')]) {
    assert.throws(() => validateReport(invalid, '1', 'en', 'editor'))
  }
})

test('local desktop selection includes branch changes and untracked files', async () => {
  const { changedSuites, suites } = await import('../../scripts/desktop.mjs')
  const select = (diff, untracked = '') => changedSuites(args => ({
    'merge-base': 'abc\n', diff, 'ls-files': untracked
  })[args[0]])
  assert.deepEqual(select('README.md\0'), [])
  assert.deepEqual(select('Sources/Privacy/A.swift\0', 'Sources/VideoStudio/New File.swift\0'),
    ['privacy', 'video', 'recording'])
  assert.deepEqual(select('README.md\0', 'Package.swift\0'), suites)
  assert.deepEqual(select(''), suites)
})
