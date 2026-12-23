import AppKit
import ImageEditing
import Testing
@testable import RecorteApp

/// Opt in with RECORTE_BENCHMARK=1 and run only this test in release mode.
/// Rendering is offscreen. Peak RSS includes the test runner and system caches.
@Test(.enabled(if: ProcessInfo.processInfo.environment["RECORTE_BENCHMARK"] == "1"))
@MainActor func detailedMaskWorkload() throws {
  let context = try #require(
    CGContext(
      data: nil, width: 3840, height: 2160, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  for row in 0..<216 {
    for col in 0..<384 {
      let tone = CGFloat((col * 17 + row * 13) % 31) / 30
      context.setFillColor(red: tone, green: 1 - tone, blue: 0.5, alpha: 1)
      context.fill(CGRect(x: col * 10, y: row * 10, width: 10, height: 10))
    }
  }
  let image = NSImage(cgImage: try #require(context.makeImage()), size: NSSize(width: 3840, height: 2160))
  var render = [Double](), export = [Double]()
  var reference: Data?
  for i in 0...30 {
    try autoreleasepool {
      let canvas = Canvas(image)
      let start = CFAbsoluteTimeGetCurrent()
      for j in 0..<8 {
        let box = CGRect(x: 67 + 390 * j, y: 73 + 233 * j, width: 120, height: 30)
        #expect(canvas.applyMasks([box], kind: .pixelate))
      }
      let pixels = try #require(canvas.renderedImage())
      let elapsed = CFAbsoluteTimeGetCurrent() - start
      let png = try #require(canvas.png())
      let total = CFAbsoluteTimeGetCurrent() - start
      #expect(pixels.width == 3840 && pixels.height == 2160)
      if let reference { #expect(reference == png) } else { reference = png }
      if i > 0 {
        render.append(elapsed * 1_000)
        export.append(total * 1_000)
      }
      for _ in 0..<8 {
        let snapshot = canvas.history.undo(canvas.snapshot)
        let prior = try #require(snapshot)
        canvas.marks = prior.marks
      }
      #expect(canvas.marks.isEmpty)
    }
  }
  var usage = rusage()
  getrusage(RUSAGE_SELF, &usage)
  print(
    "4K 8 steps n=30, render ms p50/p95", render.sorted()[14], render.sorted()[28],
    "through PNG ms p50/p95", export.sorted()[14], export.sorted()[28],
    "peak RSS MiB", usage.ru_maxrss / 1_048_576)
}
