import AppKit
import ImageEditing
import MacAdapters
import Privacy

enum ShapeFill: String, Codable, CaseIterable {
  case outline, solid, pixelate, blur

  var title: String {
    switch self {
    case .outline: L("Outline")
    case .solid: L("Solid color")
    case .pixelate: L("Pixelation")
    case .blur: L("Blur effect")
    }
  }

  var isFilter: Bool { self == .pixelate || self == .blur }
}

/// Dimensions use source pixels, independent of display scale and editor zoom.
struct ShapeAppearance: Codable, Equatable {
  static let levels: ClosedRange<Double> = 2...80
  var style: ShapeFill = .outline
  private(set) var blockSize = 18
  private(set) var blurRadius = 12

  var level: Double {
    get { Double(style == .pixelate ? blockSize : blurRadius) }
    set {
      guard newValue.isFinite else { return }
      let amount = Int(min(Self.levels.upperBound, max(Self.levels.lowerBound, newValue)).rounded())
      if style == .pixelate { blockSize = amount }
      if style == .blur { blurRadius = amount }
    }
  }
}

/// Cache small filtered tiles outside edit history. Editing a shape or a mask
/// invalidates its tile. Moving it samples the new location on the source.
@MainActor
final class ShapeFillRenderer {
  private struct Tile {
    let area: CGRect
    let fill: ShapeAppearance
    let image: CGImage
    var cost: Int { image.bytesPerRow * image.height }
  }

  private var tiles: [Tile] = []
  private var input: CGImage?
  private var covers: [CGRect] = []
  private var layers: [ImageLayer] = []

  struct ImageLayer: Equatable {
    let image: NSImage
    let frame: CGRect

    init?(_ mark: Mark) {
      guard mark.tool == .image, let pixels = mark.effect else { return nil }
      image = pixels
      frame = mark.extent
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
      lhs.image === rhs.image && lhs.frame == rhs.frame
    }
  }

  /// Sample inserted screenshots in canvas coordinates, including transparent
  /// space created by an attachment. Never sample the editor chrome or handles.
  static func composite(_ base: CGImage, size: CGSize, layers: [ImageLayer]) -> CGImage? {
    guard !layers.isEmpty else { return base }
    guard
      let context = CGContext(
        data: nil, width: base.width, height: base.height,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.scaleBy(x: CGFloat(base.width) / size.width, y: CGFloat(base.height) / size.height)
    context.draw(base, in: CGRect(origin: .zero, size: size))
    for layer in layers {
      guard let pixels = layer.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
      else { return nil }
      context.draw(pixels, in: layer.frame)
    }
    return context.makeImage()
  }

  func reset() {
    input = nil
    layers.removeAll()
    tiles.removeAll()
  }

  func draw(_ mark: Mark, source: NSImage, masks: [CGRect], images: [ImageLayer]) {
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    mark.shapePath.addClip()
    if let tile = tile(for: mark, source: source, masks: masks, images: images) {
      ctx.interpolationQuality = mark.fill.style == .pixelate ? .none : .high
      ctx.draw(tile.image, in: tile.area)
    } else {
      NSColor.black.setFill()
      mark.extent.fill()
    }
  }

  private func tile(for mark: Mark, source: NSImage, masks: [CGRect], images: [ImageLayer]) -> Tile? {
    if masks != covers || images != layers {
      reset()
      covers = masks
      layers = images
    }

    if input == nil {
      guard
        let base = (source.representations.first as? NSBitmapImageRep)?.cgImage
          ?? source.cgImage(forProposedRect: nil, context: nil, hints: nil),
        let cg = Self.composite(base, size: source.size, layers: layers)
      else { return nil }
      let transform = CGAffineTransform(
        scaleX: CGFloat(cg.width) / source.size.width,
        y: CGFloat(cg.height) / source.size.height)
      if masks.isEmpty {
        input = cg
      } else {
        // Flatten covers before Core Image can sample neighboring pixels.
        let boxes = masks.map { Finding(category: "Manual", rect: $0.applying(transform).integral) }
        guard let covered = maskedImage(cg, findings: boxes, style: .cover) else { return nil }
        input = covered
      }
    }
    guard let input else { return nil }
    let frame = CGRect(x: 0, y: 0, width: input.width, height: input.height)
    let transform = CGAffineTransform(
      scaleX: frame.width / source.size.width,
      y: frame.height / source.size.height)
    let pixels = mark.extent.applying(transform).integral.intersection(frame)
    guard !pixels.isEmpty else { return nil }
    let area = pixels.applying(transform.inverted())
    if let hit = tiles.first(where: { $0.area == area && $0.fill == mark.fill }) { return hit }
    let pixelate = mark.fill.style == .pixelate
    guard let image = RasterFilter.render(input, pixelate: pixelate, level: mark.fill.level, in: pixels)
    else { return nil }
    let tile = Tile(area: area, fill: mark.fill, image: image)
    tiles.append(tile)
    while tiles.count > 24 || tiles.reduce(0, { $0 + $1.cost }) > 32 * 1024 * 1024 {
      tiles.removeFirst()
    }
    return tile
  }
}
