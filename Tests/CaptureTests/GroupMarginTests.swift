import Capture
import CoreGraphics
import Testing

private func scene(_ boxes: [CGRect], width: Int = 640, height: Int = 400, dark: Bool = false)
  throws -> CGImage
{
  let context = try #require(
    CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8,
      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.setFillColor(gray: dark ? 0.12 : 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: width, height: height))
  context.setFillColor(gray: dark ? 0.95 : 0.1, alpha: 1)
  context.fill(boxes)
  return try #require(context.makeImage())
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func sparseGridUsesLabelsAndAnIncompleteLastRow(scale: CGFloat) throws {
  // Different cells define all four extrema. Leave the last cell empty.
  var shapes = [CGRect]()
  for index in 0..<15 {
    let x = 94 + (index % 8) * 224
    let y = index < 8 ? 442 : 218
    shapes.append(CGRect(x: x - 42, y: y, width: 84, height: 112))
    let half = index == 8 ? 72 : 45
    shapes.append(CGRect(x: x - half, y: y - 46, width: 2 * half, height: 18))
  }
  shapes.append(CGRect(x: 224, y: 164, width: 186, height: 34))
  let image = try scene(shapes, width: 1787, height: 594)
  let map = try #require(EdgeMap(image, width: 1787 / scale))
  let start = CGPoint(x: 0, y: 594 / scale)
  let end = CGPoint(x: 1787 / scale, y: 0)
  var preview: SelectionPreview?
  for n in 1...32 {
    let t = CGFloat(n) / 32
    preview = map.preview(
      from: start, to: CGPoint(x: end.x * t, y: start.y * (1 - t)), intent: .crop, previous: preview
    )
  }
  let cut = try #require(preview)
  #expect(cut.x.mirrored && cut.x.margin == 22)
  #expect(cut.y.mirrored && cut.y.margin == 40)
  #expect(cut.box == CGRect(x: 0, y: 124 / scale, width: 1729 / scale, height: 470 / scale))
  let png = try #require(
    frozenSelection(image, box: cut.box, display: CGSize(width: 1787 / scale, height: 594 / scale)))
  #expect(png.width == 1729 && png.height == 470)
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func groupRespectsBothDirectionsAndFixedHandles(scale: CGFloat) throws {
  let boxes = [
    CGRect(x: 90, y: 80, width: 83, height: 140), CGRect(x: 233, y: 100, width: 98, height: 130),
    CGRect(x: 420, y: 102, width: 88, height: 165),
  ]
  let map = try #require(EdgeMap(try scene(boxes, dark: true), width: 640 / scale))
  for right in [true, false] {
    for up in [true, false] {
      let a = CGPoint(x: (right ? 78 : 520) / scale, y: (up ? 64 : 283) / scale)
      let b = CGPoint(x: (right ? 543 : 55) / scale, y: (up ? 301 : 46) / scale)
      let cut = map.preview(from: a, to: b, intent: .crop)
      #expect(
        cut.box == CGRect(x: 78 / scale, y: 64 / scale, width: 442 / scale, height: 219 / scale))
      #expect(cut.x.margin == 12 && cut.y.margin == 16)
      let resize = map.preview(from: a, to: b, intent: .crop, fixedStart: true, adjustY: false)
      #expect(resize.x.mirrored && resize.x.first == cut.x.first)
      #expect(resize.y.first == Int(a.y * scale) && resize.y.last == Int(b.y * scale))
      let measure = map.preview(from: a, to: b, intent: .measure)
      #expect(measure.x.margin == nil && measure.y.margin == nil)
    }
  }
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func sparseNeighborsBoundGroupMarginsAndBlockUnsafeExpansion(scale: CGFloat) throws {
  for gap in [8, 40] {
    let boxes = [
      CGRect(x: 30, y: 98, width: 46, height: 32), CGRect(x: 100, y: 100, width: 70, height: 46),
      CGRect(x: 180, y: 182, width: 100, height: 38), CGRect(x: 305, y: 166, width: 55, height: 54),
      CGRect(x: 360 + gap, y: 192, width: 25, height: 15),
    ]
    let map = try #require(EdgeMap(try scene(boxes), width: 640 / scale))
    let a = CGPoint(x: 86 / scale, y: 236 / scale)
    let b = CGPoint(x: CGFloat(360 + gap / 2) / scale, y: 73 / scale)
    let cut = map.preview(from: a, to: b, intent: .crop)
    #expect(cut.x.first == 88 && cut.x.margin == 12)
    #expect(cut.y.mirrored && cut.y.margin == 16)
    if gap == 8 {
      #expect(cut.x.insufficientSpace == 8 && !cut.x.mirrored && cut.x.last == 364)
    } else {
      #expect(cut.x.mirrored && cut.x.last == 372)
    }
  }
}

@Test func diagonalNeighborCanBlockOnlyOneOfTwoExtensions() throws {
  let shapes = [
    CGRect(x: 50, y: 50, width: 90, height: 80), CGRect(x: 170, y: 90, width: 60, height: 50),
    CGRect(x: 238, y: 148, width: 9, height: 9),
  ]
  let map = try #require(EdgeMap(try scene(shapes), width: 640))
  let start = CGPoint(x: 38, y: 38)
  let end = CGPoint(x: 235, y: 145)
  let cut = map.preview(from: start, to: end, intent: .crop)
  #expect(cut.x.mirrored && cut.x.last == 242)
  #expect(cut.y.insufficientSpace == 8 && cut.y.last == 145)
  #expect(!cut.box.intersects(shapes[2]))
}

@Test func changingTheBackdropOrDragExtentDoesNotReuseStaleContent() throws {
  let image = try scene([
    CGRect(x: 12, y: 60, width: 44, height: 88), CGRect(x: 100, y: 72, width: 60, height: 74),
    CGRect(x: 195, y: 96, width: 45, height: 52), CGRect(x: 300, y: 200, width: 230, height: 176),
  ])
  let cached = try #require(EdgeMap(image, width: 640))
  let fresh = try #require(EdgeMap(image, width: 640))
  let a = CGPoint(x: 0, y: 48)
  let b = CGPoint(x: 260, y: 166)
  let expected = fresh.preview(from: a, to: b, intent: .crop)
  #expect(expected.x.mirrored)
  for end in [b, CGPoint(x: 177, y: 174), CGPoint(x: 580, y: 391), CGPoint(x: 267, y: 68)] {
    _ = cached.preview(from: a, to: end, intent: .crop)
    _ = cached.preview(from: CGPoint(x: 315, y: 205), to: CGPoint(x: 512, y: 355), intent: .crop)
    #expect(cached.preview(from: a, to: b, intent: .crop) == expected)
  }
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func groupGuideOffersOneInsetWithoutChangingFirstCuts(scale: CGFloat) throws {
  let shapes = [
    CGRect(x: 75, y: 210, width: 70, height: 80),
    CGRect(x: 402, y: 200, width: 86, height: 100),
    CGRect(x: 141, y: 100, width: 100, height: 28),
  ]
  let map = try #require(EdgeMap(try scene(shapes), width: 640 / scale))
  for right in [true, false] {
    for up in [true, false] {
      let start = CGPoint(x: (right ? 50 : 513) / scale, y: (up ? 61 : 339) / scale)
      let end = CGPoint(x: (right ? 499 : 64) / scale, y: (up ? 335 : 65) / scale)
      let preview = map.preview(from: start, to: end, intent: .crop)
      #expect(preview.x.margin == 25 && preview.y.margin == 39)
      #expect(preview.group?.suggestedMargin == 24)
      let equal = map.preview(
        from: start, to: end, intent: .crop, previous: preview, equalMargins: true)
      #expect(equal.group?.equalized == true)
      #expect(
        equal.box == CGRect(x: 51 / scale, y: 76 / scale, width: 461 / scale, height: 248 / scale))
      #expect(map.preview(from: start, to: end, intent: .crop, previous: equal) == preview)
      #expect(
        map.preview(from: start, to: end, intent: .crop, fixedStart: true, equalMargins: true).group
          == nil)
    }
  }
}

@Test func uniformOfferChecksNewCornersAndNeverShrinksToFit() throws {
  let boxes = [
    CGRect(x: 70, y: 80, width: 54, height: 100),
    CGRect(x: 170, y: 142, width: 60, height: 48),
  ]
  for neighbor in [
    CGRect(x: 245, y: 199, width: 8, height: 14),
    CGRect(x: 238, y: 168, width: 12, height: 9),
  ] {
    let map = try #require(EdgeMap(try scene(boxes + [neighbor]), width: 640))
    let a = CGPoint(x: 55, y: 65)
    let b = CGPoint(x: 235, y: 202)
    let cut = map.preview(from: a, to: b, intent: .crop, equalMargins: true)
    #expect(cut.group?.suggestedMargin == nil)
    #expect(cut.x.margin == 15 && cut.y.margin == 15)
    #expect(!cut.box.intersects(neighbor))
    #expect(cut.x.last == (neighbor.minX == 238 ? 235 : 245))
  }
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func onePixelShortOnAnySideBlocksUniformPadding(scale: CGFloat) throws {
  let items = [
    CGRect(x: 100, y: 100, width: 50, height: 90),
    CGRect(x: 202, y: 140, width: 98, height: 110),
  ]
  let start = CGPoint(x: 78 / scale, y: 78 / scale)
  let end = CGPoint(x: 312 / scale, y: 262 / scale)
  for room in [23, 24] {
    let obstacles = [
      CGRect(x: 100 - room - 8, y: 125, width: 8, height: 16),
      CGRect(x: 300 + room, y: 170, width: 8, height: 16),
      CGRect(x: 120, y: 100 - room - 8, width: 16, height: 8),
      CGRect(x: 232, y: 250 + room, width: 16, height: 8),
    ]
    for obstacle in obstacles {
      let image = try scene(items + [obstacle])
      let map = try #require(EdgeMap(image, width: 640 / scale))
      let preview = map.preview(from: start, to: end, intent: .crop, equalMargins: true)
      #expect(
        !preview.box.intersects(
          CGRect(
            x: obstacle.minX / scale, y: obstacle.minY / scale,
            width: obstacle.width / scale, height: obstacle.height / scale)))
      #expect(preview.group?.equalized == (room == 24))
      #expect(preview.x.margin == (room == 24 ? 24 : 22))
      #expect(preview.y.margin == (room == 24 ? 24 : 22))
    }
  }
}
