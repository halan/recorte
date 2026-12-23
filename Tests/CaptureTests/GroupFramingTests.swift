import AppKit
import Capture
import Testing

// Two rows with a missing final cell. The widest label, paper shadow and
// bottom caption are deliberately in different cells. All coordinates are pixels.
private func documentGrid(shadow: CGFloat = 0.92) throws -> CGImage {
  let ctx = try #require(
    CGContext(
      data: nil, width: 1920, height: 659, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  func paint(_ rect: CGRect, _ gray: CGFloat) {
    ctx.setFillColor(red: gray, green: gray, blue: gray, alpha: 1)
    ctx.fill(rect)
  }
  paint(CGRect(x: 0, y: 0, width: 1920, height: 659), 1)
  for index in 0..<15 {
    let center = 195 + (index % 8) * 224
    let y = index < 8 ? 408 : 184
    let half = index == 8 ? 70 : 33
    paint(CGRect(x: center - half, y: y - 49, width: half * 2, height: 18), 0.1)
    paint(CGRect(x: center - 46, y: y, width: 92, height: 112), shadow)
    paint(CGRect(x: center - 42, y: y + 4, width: 84, height: 104), 1)
    paint(CGRect(x: center - 29, y: y + 75, width: 55, height: 12), 0.3)
  }
  return try #require(ctx.makeImage())
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func incompleteGridHasExactFourSidedPaddingInEncodedPNG(scale: CGFloat) throws {
  let image = try documentGrid()
  let size = CGSize(width: 1920 / scale, height: 659 / scale)
  let map = try #require(EdgeMap(image, width: size.width))
  let a = CGPoint(x: 100 / scale, y: 559 / scale)
  let b = CGPoint(x: 1820 / scale, y: 100 / scale)
  let regular = map.preview(from: a, to: b, intent: .crop)
  #expect(regular.x.margin == 25 && regular.y.margin == 39)
  #expect(
    regular.box == CGRect(x: 100 / scale, y: 96 / scale, width: 1734 / scale, height: 463 / scale))
  #expect(regular.group?.suggestedMargin == 24)
  let equal = map.preview(from: a, to: b, intent: .crop, previous: regular, equalMargins: true)
  #expect(
    equal.box == CGRect(x: 101 / scale, y: 111 / scale, width: 1732 / scale, height: 433 / scale))
  let crop = try #require(frozenSelection(image, box: equal.box, display: size))
  let data = try #require(
    NSBitmapImageRep(cgImage: crop).representation(using: .png, properties: [:]))
  let png = try #require(NSBitmapImageRep(data: data)?.cgImage)
  #expect(png.width == 1732 && png.height == 433)
  // Decode independently of the detector. Every pixel in the outer 24 rows
  // and columns must be white, and the next line must touch ink on each side.
  let ctx = try #require(
    CGContext(
      data: nil, width: png.width, height: png.height, bitsPerComponent: 8,
      bytesPerRow: png.width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.draw(png, in: CGRect(x: 0, y: 0, width: png.width, height: png.height))
  let bytes = try #require(ctx.data).assumingMemoryBound(to: UInt8.self)
  let w = png.width
  let h = png.height
  var left = w
  var right = w
  var top = h
  var bottom = h
  for y in 0..<h {
    for x in 0..<w where bytes[(y * w + x) * 4] < 255 {
      left = min(left, x)
      right = min(right, w - 1 - x)
      top = min(top, y)
      bottom = min(bottom, h - 1 - y)
    }
  }
  let margins: [Int] = [left, right, top, bottom]
  #expect(margins == [24, 24, 24, 24])
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func grazingPaperShadowKeepsGroupButSolidEdgeDoesNot(scale: CGFloat) throws {
  let a = CGPoint(x: 100 / scale, y: 559 / scale)
  let map = try #require(EdgeMap(try documentGrid(), width: 1920 / scale))
  let expected = map.preview(
    from: a, to: CGPoint(x: 1820 / scale, y: 100 / scale), intent: .crop, equalMargins: true)
  var previous: SelectionPreview?
  for x: CGFloat in [1807, 1808, 1809, 1810, 1820, 1808] {
    let cut = map.preview(
      from: a, to: CGPoint(x: x / scale, y: 100 / scale), intent: .crop,
      previous: previous, equalMargins: true)
    #expect(cut.group?.equalized == true && cut.box == expected.box)
    previous = cut
  }
  let solid = try #require(EdgeMap(try documentGrid(shadow: 0.25), width: 1920 / scale))
  #expect(
    solid.preview(
      from: a, to: CGPoint(x: 1808 / scale, y: 100 / scale), intent: .crop,
      equalMargins: true
    ).group == nil)
}
