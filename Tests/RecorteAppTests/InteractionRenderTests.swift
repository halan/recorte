import ImageEditing
import SwiftUI
import Testing
@testable import RecorteApp

/// Exercise real SwiftUI controls offline. Export synthetic proofs only on request.
@Test @MainActor func previewAndCaptureComponents() throws {
  let folder = ProcessInfo.processInfo.environment["RECORTE_RENDER_COMPONENTS"]
    .map { URL(fileURLWithPath: $0, isDirectory: true) }
  try folder.map { try FileManager.default.createDirectory(at: $0, withIntermediateDirectories: true) }
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  func render<V: View>(_ view: V, _ name: String, size: CGSize) throws {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    #expect(image.width == Int(size.width) * 2)
    #expect(image.height == Int(size.height) * 2)
    if name == "capture-tools" {
      // Native guide anchors render as yellow warning tiles without a window.
      let pixels = NSBitmapImageRep(cgImage: image)
      let warnings = (0..<image.width).filter { x in
        guard let color = pixels.colorAt(x: x, y: image.height / 3)?.usingColorSpace(.sRGB) else {
          return false
        }
        return color.redComponent > 0.9 && color.greenComponent > 0.65 && color.blueComponent < 0.1
      }
      #expect(warnings.count < image.width / 10)
    }
    guard let folder else { return }
    let data = try #require(image.pngData(scale: 2))
    try data.write(to: folder.appendingPathComponent(name + ".png"))
  }

  for (name, scale, right, overlap) in [
    ("default", 1.0, false, 20), ("separate", 1.5, true, 0),
    ("compact", 0.75, false, 7),
  ] {
    let layout = PreviewStack(scale: scale, right: right, overlap: overlap)
    let example = PreviewExample(layout: layout, enabled: true)
    try render(example.frame(width: 520), "settings-preview-" + name, size: CGSize(width: 520, height: 168))
  }
  try render(
    CaptureStrip { _ in }.environment(\.tracksGuideTargets, false).padding(6), "capture-tools",
    size: CGSize(width: CaptureToolbarLayout.actions + 24, height: CaptureToolbarLayout.height + 12))
  for scale in [0.75, 1.0, 1.5] {
    let card = PreviewStack(scale: scale, right: false, overlap: 20).size
    let image = try #require(
      NSImage(contentsOf: root.appendingPathComponent("docs/screenshots/activity.png")))
    let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
    let failed = scale < 1
    let sample = Image(nsImage: image).resizable().scaledToFit()
      .frame(width: card.width - 8, height: card.height - 8)
      .clipShape(RoundedRectangle(cornerRadius: 11)).padding(4)
      .background(Color(nsColor: .underPageBackgroundColor), in: shape)
      .overlay {
        PreviewControls(
          perform: { _ in },
          privacy: PreviewPrivacyLabel(
            title: failed ? "Scan incomplete. Check the image." : "Privacy",
            count: 0, covered: false, attention: failed, failed: failed),
          more: Image(systemName: "ellipsis"))
      }.clipShape(shape).overlay(shape.strokeBorder(.primary.opacity(0.13)))
    try render(sample, "preview-controls-\(Int(scale * 100))", size: card)
    if scale == 1 {
      let video = PreviewControls(
        perform: { _ in }, privacy: EmptyView(), more: EmptyView(),
        recording: .video)
      try render(
        video.frame(width: card.width, height: card.height).background(.black),
        "recording-controls", size: card)
    }
  }
}

@Test @MainActor func longScanWarningsKeepAllCompactActionsInPlace() throws {
  let size = PreviewStack(scale: 0.75, right: false, overlap: 20).size
  func actionRow(_ title: String, shift: CGFloat = 0) throws -> [UInt8] {
    let controls = PreviewControls(
      perform: { _ in },
      privacy: PreviewPrivacyLabel(title: title, count: 0, covered: false, attention: true, failed: true),
      more: Image(systemName: "ellipsis"))
    let renderer = ImageRenderer(
      content: controls.frame(width: size.width, height: size.height).offset(x: shift))
    let image = try #require(renderer.cgImage)
    let row = try #require(
      image.cropping(to: CGRect(x: 0, y: size.height - 40, width: size.width, height: 40)))
    let context = try #require(
      CGContext(
        data: nil, width: row.width, height: row.height,
        bitsPerComponent: 8, bytesPerRow: row.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(row, in: CGRect(x: 0, y: 0, width: row.width, height: row.height))
    let data = try #require(context.data)
    return Array(
      UnsafeBufferPointer(
        start: data.assumingMemoryBound(to: UInt8.self),
        count: context.bytesPerRow * context.height))
  }
  let baseline = try actionRow("!")
  let warning = try actionRow("Scan incomplete. Check the image.")
  // Compare rendered pixels, not PNG encoding or metadata. Ignore minor rounding in shadows.
  func differences(_ pixels: [UInt8]) -> Int {
    zip(baseline, pixels).filter { abs(Int($0) - Int($1)) > 2 }.count
  }
  #expect(differences(warning) == 0)
  let shifted = try actionRow("!", shift: 1)
  #expect(differences(shifted) > 0)
}

@MainActor @Test(arguments: [0.75, 1.0, 1.5], [false, true])
func settingsExampleTracksTheActualStack(scale: Double, right: Bool) {
  let size = CGSize(width: 520, height: 168)
  for overlap in [0, 1, 12, 20] {
    let layout = PreviewStack(scale: scale, right: right, overlap: overlap)
    let example = PreviewExample(layout: layout, enabled: true)
    let cards = example.cards(in: size)
    #expect(cards.count == 3)
    #expect(cards.allSatisfy { CGRect(origin: .zero, size: size).contains($0) })
    guard cards.count == 3 else { continue }
    #expect((cards[0].midX > size.width / 2) == right)
    #expect(abs(cards[0].width * PreviewExample.displayHeight / size.height - layout.size.width) < 0.001)
    let gap = (cards[0].minY - cards[1].maxY) * PreviewExample.displayHeight / size.height
    let expected = overlap == 0 ? 8 : -floor(layout.size.height * CGFloat(overlap) / 100)
    #expect(abs(gap - expected) < 0.001)
    #expect(PreviewExample(layout: layout, enabled: false).cards(in: size).isEmpty)
  }
}

@Test @MainActor func maskIconsShowAnOpaqueBarAndTonalMosaic() throws {
  for size in [12, 16] {
    for scale in [1, 2] {
      func render(_ effect: AnnotationTool) throws -> NSBitmapImageRep {
        let icon = MaskEffectIcon(effect: effect, size: CGFloat(size))
          .frame(width: CGFloat(size + 4), height: CGFloat(size))
          .foregroundStyle(.black)
        let renderer = ImageRenderer(content: icon)
        renderer.scale = CGFloat(scale)
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
      }
      let bar = try render(.blackout)
      let center = bar.pixelsHigh / 2
      for x in scale..<(bar.pixelsWide - scale) {
        #expect(try #require(bar.colorAt(x: x, y: center)).alphaComponent > 0.95)
      }

      let mosaic = try render(.pixelate)
      let tile = size * scale / 4
      var tones = Set<Int>()
      for row in 0..<4 {
        for column in 0..<4 {
          let x = 2 * scale + column * tile + tile / 2
          let y = row * tile + tile / 2
          let sample = try #require(mosaic.colorAt(x: x, y: y))
          tones.insert(Int((sample.alphaComponent * 10).rounded()))
        }
      }
      #expect(tones.count >= 3 && !tones.contains(0))
    }
  }
}
