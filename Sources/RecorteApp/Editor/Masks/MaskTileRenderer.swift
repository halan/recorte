import AppKit
import MacAdapters

/// Keep rendered samples out of the undo stack. A change to the underlying
/// composition invalidates all tiles, even if the document size stays fixed.
@MainActor final class MaskTileRenderer {
  private struct Tile {
    let rect: CGRect
    let pixelate: Bool
    let level: CGFloat
    let image: CGImage
    var cost: Int { image.bytesPerRow * image.height }
  }

  private var tiles = [Tile]()
  private var content = [Mark]()
  private var covers = [CGRect]()
  private var raster: CGImage?

  func reset() {
    raster = nil
    tiles.removeAll()
    content.removeAll()
    covers.removeAll()
  }

  func draw(_ mark: Mark, level: CGFloat, on canvas: Canvas) {
    let box = mark.extent
    NSColor.black.setFill()
    box.fill()
    let composition = canvas.marks.filter { !$0.tool.isMask }
    let masks = canvas.marks.filter { $0.tool.isMask }.map(\.extent)
    // Filtered shapes sample the positions of masks beneath them.
    let exclusions = composition.contains(where: \.hasFilteredFill) ? masks : []
    if composition != content || covers != exclusions {
      reset()
      content = composition
      covers = exclusions
    }
    if raster == nil {
      raster = canvas.renderedImage(framed: false, includingMasks: false, commitText: false)
    }
    guard let raster, let ctx = NSGraphicsContext.current?.cgContext else { return }
    let scale = canvas.imageScale
    let pixels = box.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
      .intersection(CGRect(x: 0, y: 0, width: raster.width, height: raster.height))
    guard !pixels.isEmpty else { return }
    let pixelate = mark.tool == .pixelate
    let tile: Tile
    if let existing = tiles.first(where: {
      $0.rect == pixels && $0.pixelate == pixelate && $0.level == level
    }) {
      tile = existing
    } else {
      guard let image = RasterFilter.render(raster, pixelate: pixelate, level: level, in: pixels)
      else { return }
      tile = Tile(rect: pixels, pixelate: pixelate, level: level, image: image)
      tiles.append(tile)
      while tiles.count > 24 || tiles.reduce(0, { $0 + $1.cost }) > 32 * 1024 * 1024 {
        tiles.removeFirst()
      }
    }
    ctx.saveGState()
    ctx.clip(to: box)
    ctx.interpolationQuality = pixelate ? .none : .high
    ctx.draw(tile.image, in: pixels.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)))
    ctx.restoreGState()
  }
}
