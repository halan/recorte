import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, copyFileSync, writeFileSync, statSync, readFileSync, rmSync, realpathSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { execFileSync } from 'node:child_process'

test('signed synthetic upgrades preserve the directory, reject mismatched IDs and restore', {
  skip: process.platform !== 'darwin'
}, t => {
  const cwd = realpathSync(mkdtempSync(join(tmpdir(), 'recorte-build-')))
  t.after(() => rmSync(cwd, {recursive: true, force: true}))
  mkdirSync(join(cwd, 'scripts'))
  copyFileSync('scripts/local-app.sh', join(cwd, 'scripts/local-app.sh'))
  // No registration, launch, or access to real applications.
  writeFileSync(join(cwd, 'swift'), '#!/bin/sh\nexit 0\n', {mode: 0o755})
  writeFileSync(join(cwd, 'git'), '#!/bin/sh\necho "worktree $PWD"\n', {mode: 0o755})
  writeFileSync(join(cwd, 'build.sh'), `set -eu
a="$RECORTE_BUILD_DIR/Recorte.app"
mkdir -p "$a/Contents/MacOS"
cp /usr/bin/true "$a/Contents/MacOS/Recorte"
p="$a/Contents/Info.plist"
plutil -create xml1 "$p"
plutil -insert CFBundleIdentifier -string "$ID" "$p"
plutil -insert CFBundleExecutable -string Recorte "$p"
plutil -insert CFBundlePackageType -string APPL "$p"
mkdir -p "$a/Contents/Resources"
echo "$N" > "$a/Contents/Resources/version"
codesign --force -s - "$a"`)
  const run = (N, ...args) => execFileSync('zsh', ['scripts/local-app.sh', ...args], {
    cwd, encoding: 'utf8', stdio: 'pipe',
    env: {PATH: cwd + ':/usr/bin:/bin:/usr/sbin', N, ID: N === 'bad' ? 'invalid' : 'local.halan.Recorte.studio'}
  })
  const app = join(cwd, 'Recorte.app')
  const version = () => readFileSync(join(app, 'Contents/Resources/version'), 'utf8').trim()
  run('one', 'build')
  const inode = statSync(app).ino
  assert.throws(() => run('bad', 'build'))
  assert.equal(version(), 'one')
  const backup = run('two', 'build').match(/restore (backup\.\w+)/)[1]
  assert.equal(version(), 'two')
  assert.equal(statSync(app).ino, inode)
  run('', 'restore', backup)
  assert.equal(version(), 'one')
})
