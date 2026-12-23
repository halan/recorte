import AppKit
import Testing

@testable import RecorteApp

@Test func compositionGuidesHaveExactSymmetricFractions() {
  #expect(CompositionGrid.thirds.divisions == [CGFloat(1) / 3, CGFloat(2) / 3])
  let cuts = CompositionGrid.golden.divisions
  #expect(abs(cuts[0] + cuts[1] - 1) < 1e-10)
  #expect(abs(cuts[1] / cuts[0] - 1.61803398875) < 1e-9)
  var style = CompositionGrid.off
  for grid in CompositionGrid.allCases {
    #expect(grid == style)
    style = style.next
  }
  #expect(style == .off)
}

@Test func allGuidePathsStayInLandscapeAndPortraitFrames() {
  for frame in [
    CGRect(x: 53, y: 27, width: 618, height: 377), CGRect(x: 23, y: 45, width: 300, height: 520),
  ] {
    for grid in CompositionGrid.allCases {
      let path = grid.path(in: frame)
      #expect(path.isEmpty == (grid == .off))
      guard !path.isEmpty else { continue }
      #expect(frame.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingBox))
      #expect(abs(path.boundingBox.midX - frame.midX) < 0.01)
      #expect(abs(path.boundingBox.midY - frame.midY) < 0.01)
    }
  }
}

@MainActor @Test func editorGridFollowsAReverseCropAtZoomAndNeverAltersTheExport() throws {
  let context = try #require(
    CGContext(
      data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 1600,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.setFillColor(gray: 0.3, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
  let source = try #require(context.makeImage())
  let canvas = Canvas(NSImage(cgImage: source, size: CGSize(width: 400, height: 200)))
  canvas.frame = CGRect(x: 0, y: 0, width: 1000, height: 600)
  canvas.zoom = 2
  let png = try #require(canvas.png())
  for grid in CompositionGrid.allCases {
    canvas.grid = grid
    #expect(canvas.png() == png)
  }
  canvas.tool = .crop
  canvas.marks = [Mark(tool: .crop, a: CGPoint(x: 210, y: 136), b: CGPoint(x: 10, y: 36))]
  #expect(canvas.gridFrame == CGRect(x: 120, y: 172, width: 400, height: 200))
}
