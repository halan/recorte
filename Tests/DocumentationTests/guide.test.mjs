import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { checkGuide, checkReview } from '../../scripts/check-docs.mjs'

test('checks relative links, headings, nested screenshots and the release number', t => {
  const dir = mkdtempSync(join(tmpdir(), 'recorte-guide-'))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  mkdirSync(join(dir, 'docs'))
  const write = (name, data) => writeFileSync(join(dir, name), data)
  write('VERSION', '1.0.0\n')
  write('README.md', '# Recorte\n**1.0.0 · Experimental**\n[![Preview](docs/preview.png)](docs/help.md#first-step)')
  write('docs/help.md', '## First step\n[Home](../README.md)\n[Outside](https://example.org)')
  write('docs/preview.png', 'sample')
  assert.deepEqual(checkGuide(dir).errors, [])
  assert.deepEqual([...checkGuide(dir).visuals], ['docs/preview.png'])
  write('VERSION', '1.0.1')
  write('docs/preview.png', '')
  write('docs/help.md', '## New heading\n[Missing](missing.png)\n<img src="tab.png" width="216">')
  assert.equal(checkGuide(dir).errors.length, 5)
})

test('requires a README and visual review for product changes', () => {
  const change = ['Sources/RecorteApp/Editor/EditorWindow.swift']
  const images = new Set(['docs/editor.png'])
  assert.deepEqual(checkReview([...change, 'README.md', 'docs/editor.png'], images), [])
  assert.equal(checkReview([...change, 'docs/unused.png'], images).length, 2)
  assert.equal(checkReview(change, images, '<!-- README unchanged — example -->').length, 2)
  assert.equal(checkReview(['Sources/Capture/Selection/SelectionTargets.swift'], images, 'Screenshots unchanged — only text changed').length, 1)
  assert.deepEqual(checkReview(change, images,
    'README unchanged — Internal refactoring only.\nScreenshots unchanged — Existing views are identical.'), [])
  assert.deepEqual(checkReview(['Tests/example.swift'], images), [])
})
