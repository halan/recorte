import { readFileSync, writeFileSync, existsSync, mkdirSync } from 'node:fs'
import { resolve, relative, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

export const floors = { Capture: 90, ImageEditing: 90, Privacy: 90, RecortePII: 90,
  Sharing: 90, VideoStudio: 90, MacAdapters: 70, RecorteApp: 14 }

export function evaluate(files, root) {
  const rows = Object.entries(floors).map(([module, floor]) => {
    let covered = 0, count = 0
    for (const file of files) {
      if (relative(root, file.filename).split(sep)[0] !== module) continue
      const lines = file.summary.lines
      covered += lines.covered
      count += lines.count
    }
    const percent = count ? 100 * covered / count : 0
    return { module, covered, count, percent: +percent.toFixed(2), floor, pass: count > 0 && percent >= floor }
  })
  return rows
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const input = JSON.parse(readFileSync(process.argv[2], 'utf8'))
  const rows = evaluate(input.data.flatMap(d => d.files), resolve('Sources'))
  const output = 'Artifacts/Coverage/modules.json'
  mkdirSync('Artifacts/Coverage', { recursive: true })
  if (existsSync(output)) {
    const previous = JSON.parse(readFileSync(output, 'utf8'))
    for (const row of rows) {
      const old = previous.find(p => p.module === row.module)
      if (old) row.delta = +(row.percent - old.percent).toFixed(2)
    }
  }
  console.table(rows)
  writeFileSync(output, JSON.stringify(rows, null, 2) + '\n')
  if (rows.some(r => !r.pass)) process.exitCode = 1
}
