import AppKit
import Testing

@testable import MacAdapters

/// The upper half is striped and the lower half is black. Sampling the wrong
/// origin, returning the source or filling the whole shape black all fail.
@Test(arguments: [false, true])
func softwareFiltersSampleTheRequestedTile(pixelate: Bool) throws {
  let ctx = try #require(
    CGContext(
      data: nil, width: 64, height: 96, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.setFillColor(gray: 0, alpha: 1)
  ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 96))
  ctx.setFillColor(gray: 1, alpha: 1)
  for x in stride(from: 0, to: 64, by: 2) {
    ctx.fill(CGRect(x: x, y: 48, width: 1, height: 48))
  }
  let source = try #require(ctx.makeImage())
  let area = CGRect(x: 16, y: 60, width: 32, height: 24)
  let tile = try #require(RasterFilter.rasterize(source, pixelate: pixelate, level: 8, in: area))
  #expect(tile.width == 32 && tile.height == 24)
  let rep = NSBitmapImageRep(cgImage: tile)
  for x in 8..<24 {
    let color = try #require(rep.colorAt(x: x, y: 12)?.usingColorSpace(.deviceRGB))
    #expect((0.3...0.7).contains(color.brightnessComponent))
    #expect(color.alphaComponent == 1)
  }
}

@Test func pixelationUsesOneGridAcrossAdjacentTiles() throws {
  let context = try #require(
    CGContext(
      data: nil, width: 61, height: 43, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  for x in 0..<61 {
    for y in 0..<43 {
      context.setFillColor(red: CGFloat(x) / 60, green: CGFloat(y) / 42, blue: 0, alpha: 1)
      context.fill(CGRect(x: x, y: y, width: 1, height: 1))
    }
  }
  let source = try #require(context.makeImage())
  func filtered(_ rect: CGRect) throws -> NSBitmapImageRep {
    let result = try #require(RasterFilter.rasterize(source, pixelate: true, level: 8, in: rect))
    return NSBitmapImageRep(cgImage: result)
  }
  let whole = try filtered(CGRect(x: 0, y: 0, width: 61, height: 43))
  for area in [CGRect(x: 3, y: 1, width: 22, height: 31), CGRect(x: 25, y: 1, width: 36, height: 31)] {
    let tile = try filtered(area)
    let top = whole.pixelsHigh - Int(area.maxY)
    for y in 0..<tile.pixelsHigh {
      let actual = (0..<tile.pixelsWide).map { tile.colorAt(x: $0, y: y) }
      let expected = (0..<tile.pixelsWide).map { whole.colorAt(x: Int(area.minX) + $0, y: top + y) }
      #expect(actual == expected)
    }
  }
}
