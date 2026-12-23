import SwiftUI
import Testing
@testable import RecorteApp

// The primary action should stay recognizable against light and dark content.
@Test @MainActor func floatingControlsShareOnePrimaryFill() throws {
  let session = ScrollSession()
  session.count = 2
  let size = CGSize(width: 320, height: 180)
  let panels = [
    AnyView(CaptureStrip { _ in }),
    AnyView(RecordingOptions(width: "320", height: "180", limit: size) { _, _ in }),
    AnyView(ScrollControls(session: session, interactiveMenu: false)),
    AnyView(
      PreviewControls(perform: { _ in }, privacy: EmptyView(), more: Image(systemName: "ellipsis"))
        .frame(width: 216, height: 136)),
  ]
  var reference: SIMD3<Int>?
  for scheme in [ColorScheme.light, .dark] {
    for (index, panel) in panels.enumerated() {
      let renderer = ImageRenderer(
        content: panel.environment(\.tracksGuideTargets, false).environment(\.colorScheme, scheme))
      renderer.scale = 1
      let image = try #require(renderer.cgImage)
      let bitmap = try #require(
        CGContext(
          data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
          bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      let pixels = try #require(bitmap.data?.assumingMemoryBound(to: UInt8.self))
      var fills: [SIMD3<Int>: Int] = [:]
      for offset in stride(from: 0, to: bitmap.bytesPerRow * bitmap.height, by: 4) {
        let rgb = SIMD3(Int(pixels[offset]), Int(pixels[offset + 1]), Int(pixels[offset + 2]))
        if rgb.z > 160 && rgb.z - rgb.x > 120 && rgb.z - rgb.y > 60 {
          fills[rgb, default: 0] += 1
        }
      }
      let fill = try #require(fills.max(by: { $0.value < $1.value }), "Missing primary in panel `\(index)`")
      // Shadow compositing can vary the same blue by a few levels.
      let area = fills.filter { color, _ in
        abs(color.x - fill.key.x) <= 6 && abs(color.y - fill.key.y) <= 6 && abs(color.z - fill.key.z) <= 6
      }.values.reduce(0, +)
      #expect(area > 250, "Primary area on panel \(index)")
      if let reference {
        #expect(abs(fill.key.x - reference.x) <= 2)
        #expect(abs(fill.key.y - reference.y) <= 2)
        #expect(abs(fill.key.z - reference.z) <= 2)
      } else {
        reference = fill.key
      }
    }
  }
}

@Test @MainActor func scrollingPaletteStacksOnNarrowDisplays() {
  let session = ScrollSession()
  session.count = 1
  for review in [false, true] {
    session.reviewOnFinish = review
    let wide = NSHostingView(rootView: ScrollControls(session: session)).fittingSize
    let small = NSHostingView(rootView: ScrollControls(session: session, compact: true)).fittingSize
    #expect(small.width <= 310)
    #expect(wide.width >= 592 && wide.width <= 710)
    #expect(small.height > wide.height)
  }
}

@Test @MainActor func floatingControlsFitACompactRecordingWithBothTimers() throws {
  let view = RegionView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
  view.recordAction = { _ in Issue.record("Layout started a take") }
  view.box = CGRect(x: 3, y: 268, width: 314, height: 181)
  view.recordingTiming.countdown = 10
  view.recordingTiming.stopAfter = 300
  view.review()
  let panel = try #require(view.subviews.last as? NSHostingView<RecordingOptions>)
  #expect(panel.fittingSize.width <= view.bounds.width)
  #expect(panel.frame.maxY < view.box.minY)
  #expect(panel.rootView.width == "314" && panel.rootView.height == "181")
  #expect(view.recordingTiming.countdown == 10 && view.recordingTiming.stopAfter == 300)
}
