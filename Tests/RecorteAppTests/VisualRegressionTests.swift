import AppKit
import Foundation
import Testing
@testable import RecorteApp

private struct Difference: Codable {
  let file: String
  let changed: Int
  let pixels: Int
  var percent: Double { Double(changed) * 100 / Double(pixels) }
}

private func difference(_ a: [UInt8], _ b: [UInt8]) -> [UInt8] {
  precondition(a.count == b.count && a.count % 4 == 0)
  var diff = [UInt8]()
  for i in stride(from: 0, to: a.count, by: 4) {
    let changed = (0..<4).contains { abs(Int(a[i + $0]) - Int(b[i + $0])) > 8 }
    diff += changed ? [255, 0, 90, 255] : [0, 0, 0, 255]
  }
  return diff
}

@Test func visualDiffDetectsChangesAndToleratesRounding() {
  let a: [UInt8] = [0, 0, 0, 255, 0, 0, 0, 255]
  #expect(difference(a, [8, 0, 0, 255, 0, 9, 0, 255]) == [0, 0, 0, 255, 255, 0, 90, 255])
}

@MainActor private func bitmap(_ w: Int, _ h: Int) throws -> NSBitmapImageRep {
  try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: w * 4, bitsPerPixel: 32))
}

@MainActor private func pixels(_ rep: NSBitmapImageRep) throws -> [UInt8] {
  let w = rep.pixelsWide, h = rep.pixelsHigh
  let context = try #require(
    CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.draw(try #require(rep.cgImage), in: CGRect(x: 0, y: 0, width: w, height: h))
  let data = try #require(context.data)
  return Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["RECORTE_SNAPSHOTS"] != nil))
@MainActor func permissionArrowSnapshots() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let refs = root.appendingPathComponent("Fixtures/Visual")
  let output = root.appendingPathComponent("Artifacts/Visual")
  let record = ProcessInfo.processInfo.environment["RECORTE_SNAPSHOTS"] == "record"
  for folder in [output, refs] {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }
  var results = [Difference]()
  for scale in [1, 2] {
    for dark in [false, true] {
      for compact in [false, true] {
        let width = compact ? 96 : 160
        let w = width * scale, h = 84 * scale
        let name = (compact ? "compact" : "regular") + (dark ? "-dark" : "-light") + "-\(scale)x"
        let rep = try bitmap(w, h)
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        NSColor(white: dark ? 0.13 : 0.96, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: width, height: 84).fill()
        let y = PermissionArrow.baseInset + PermissionArrow.height(at: 0.39, reduceMotion: compact)
        PermissionArrow.draw(at: CGPoint(x: CGFloat(width) / 2, y: y))
        NSGraphicsContext.restoreGraphicsState()
        let actual = try #require(rep.representation(using: .png, properties: [:]))
        let reference = refs.appendingPathComponent(name + ".png")
        if record { try actual.write(to: reference, options: .atomic) }
        try actual.write(to: output.appendingPathComponent(name + "-actual.png"))
        let data = try Data(contentsOf: reference)
        try data.write(to: output.appendingPathComponent(name + "-reference.png"))
        let expected = try #require(NSBitmapImageRep(data: data))
        try #require(expected.pixelsWide == w && expected.pixelsHigh == h)
        let delta = try difference(pixels(expected), pixels(#require(NSBitmapImageRep(data: actual))))
        let diff = try bitmap(w, h)
        let buffer = try #require(diff.bitmapData)
        buffer.update(from: delta, count: delta.count)
        try #require(diff.representation(using: .png, properties: [:])).write(
          to: output.appendingPathComponent(name + "-diff.png"))
        let changed = stride(from: 0, to: delta.count, by: 4).filter { delta[$0] != 0 }.count
        let result = Difference(file: name, changed: changed, pixels: w * h)
        results.append(result)
        print(name, result.percent, "% changed")
        #expect(result.percent <= 0.1)
      }
    }
  }
  try JSONEncoder().encode(results).write(to: output.appendingPathComponent("report.json"))
}
