import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { plan } from '../../scripts/ci-plan.mjs'

test('CI defaults to full checks for unknown, shared, release and mixed paths', () => {
  assert.equal(plan(['docs/SETUP.md','README.md']).mode, 'docs')
  assert.deepEqual(plan(['Sources/VideoStudio/KeyframeTrack.swift']).suites,['video','recording'])
  assert.deepEqual(plan(['Sources/RecortePII/Detector.swift','Tests/ImageEditingTests/X.swift']).suites,['privacy','editor','visual'])
  for (const paths of [[],['build.sh'],['Sources/Privacy/X.swift','Package.swift'],['VERSION'],['Sources/Capture/A.swift']]) {
    assert.equal(plan(paths).mode,'full')
  }
  assert.equal(plan(['README.md'],true).mode,'full')
})

test('domain targets keep AppKit, adapters and sibling domains outside their boundaries', () => {
  const domains = ['Capture','ImageEditing','Privacy','RecortePII','VideoStudio','Sharing']
  const blocked = [...domains,'AppKit','SwiftUI','RecorteApp','MacAdapters','ScreenCaptureKit','AVFoundation']
  for (const target of domains) {
    const root = 'Sources/'+target
    for (const file of readdirSync(root,{recursive:true}).filter(f=>f.endsWith('.swift'))) {
      const source = readFileSync(root+'/'+file,'utf8')
      for (const [,name] of source.matchAll(/^\s*(?:@\w+\s+|(?:public|internal|package|private)\s+)*import\s+(?:(?:struct|enum|class|func|protocol|var|let|typealias)\s+)?(\w+)/gm)) {
        if (target === 'Privacy' && name === 'RecortePII') continue
        assert.ok(!blocked.includes(name), target+'/'+file+' imports '+name)
      }
    }
  }
})
