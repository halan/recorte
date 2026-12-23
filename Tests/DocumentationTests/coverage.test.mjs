import test from 'node:test'
import assert from 'node:assert/strict'
import { evaluate } from '../../scripts/coverage.mjs'

test('coverage excludes tests, fails missing targets and checks before rounding', () => {
  const file = (filename, covered, count) => ({ filename, summary: { lines: { covered, count } } })
  const rows = evaluate([file('/p/Sources/Capture/a.swift', 89999, 100000),
    file('/p/Tests/Capture/b.swift', 100000, 100000), file('/p/Sources/Privacy/c.swift', 9, 10)], '/p/Sources')
  assert.equal(rows.find(r => r.module === 'Capture').pass, false)
  assert.equal(rows.find(r => r.module === 'Sharing').pass, false)
  assert.equal(rows.find(r => r.module === 'Privacy').pass, true)
})
