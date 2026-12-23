import Capture
import CoreGraphics
import Testing

private func map(width: Int = 360, height: Int = 240, scale: CGFloat = 1, boxes: [CGRect]) throws
  -> EdgeMap
{
  let ctx = try #require(
    CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8,
      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.setFillColor(gray: 1, alpha: 1)
  ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
  ctx.setFillColor(gray: 0.12, alpha: 1)
  ctx.fill(boxes)
  let image = try #require(ctx.makeImage())
  return try #require(EdgeMap(image, width: CGFloat(width) / scale))
}

private func row(
  lastGap: CGFloat = 40, reverse: Bool = false, vertical: Bool = false,
  scale: CGFloat
) throws -> EdgeMap {
  let boxes = [
    CGRect(x: 10, y: 40, width: 30, height: 140),
    CGRect(x: 64, y: 40, width: 100, height: 140),
    CGRect(x: 164 + lastGap, y: 40, width: 17, height: 140),
  ].map { r in
    let x = reverse ? 240 - r.maxX : r.minX
    if vertical { return CGRect(x: r.minY, y: x, width: r.height, height: r.width) }
    return CGRect(x: x, y: r.minY, width: r.width, height: r.height)
  }
  return try map(scale: scale, boxes: boxes)
}

@Test(arguments: [1.0, 2.0])
func hoverAndCutUsePhysicalPixelsAtBothDensities(scale: CGFloat) throws {
  let screen = try row(scale: scale)
  let gap = try #require(screen.measurement(at: CGPoint(x: 50 / scale, y: 75 / scale))?.horizontal)
  #expect(gap.length == 24)
  #expect(gap.middle == 52)
  #expect(screen.points(gap.length) == 24 / scale)
  let proposal = screen.preview(
    from: CGPoint(x: 50 / scale, y: 37 / scale),
    to: CGPoint(x: 184 / scale, y: 181 / scale), intent: .crop)
  #expect(proposal.x.margin == 12)
  #expect(proposal.x.mirrored)
  #expect(proposal.x.first == 52)
  #expect(proposal.x.last == 176)
  #expect(proposal.box.minX == 52 / scale)
  #expect(proposal.box.maxX == 176 / scale)
  #expect(proposal.box.maxY == 180 / scale)
  #expect(proposal.box.minY == 40 / scale)
}

@Test(arguments: [1.0, 2.0])
func mirrorDoesNotClampOrFallBackToCenterOrNearestEdge(scale: CGFloat) throws {
  let screen = try row(lastGap: 8, scale: scale)
  for position in [165, 167, 169, 171] {
    let cut = screen.preview(
      from: CGPoint(x: 51 / scale, y: 40 / scale),
      to: CGPoint(x: CGFloat(position) / scale, y: 180 / scale), intent: .crop)
    #expect(cut.x.margin == 12)
    #expect(!cut.x.mirrored)
    #expect(cut.x.insufficientSpace == 8)
    #expect(cut.x.last == position)
  }
}

@Test(arguments: [1.0, 2.0])
func mirroringIsSymmetricOnBothAxesAndInBothDragDirections(scale: CGFloat) throws {
  for reversed in [true, false] {
    for vertical in [true, false] {
      let screen = try row(reverse: reversed, vertical: vertical, scale: scale)
      func point(_ along: CGFloat, _ cross: CGFloat) -> CGPoint {
        let v = (reversed ? 240 - along : along) / scale
        return vertical ? CGPoint(x: cross / scale, y: v) : CGPoint(x: v, y: cross / scale)
      }
      let cut = screen.preview(from: point(53, 40), to: point(183, 180), intent: .crop)
      let side = vertical ? cut.y : cut.x
      #expect(side.margin == 12)
      #expect(side.mirrored)
      #expect(side.last == (reversed ? 64 : 176))
      let resize = screen.preview(
        from: point(55, 40), to: point(181, 180),
        intent: .crop, fixedStart: true)
      let anchored = vertical ? resize.y : resize.x
      #expect(anchored.margin == 9)
      #expect(anchored.mirrored)
      #expect(anchored.first == (reversed ? 185 : 55))
      #expect(anchored.last == (reversed ? 67 : 173))
    }
  }
}

@Test func oddGapsKeepTheExtraPixelOutside() throws {
  let gap = try #require(PixelGap(31, 56))
  #expect(gap.cut(keeping: 12, nextToLower: true) == 43)
  #expect(gap.cut(keeping: 12, nextToLower: false) == 44)
  #expect(gap.cut(keeping: 25, nextToLower: false) == 31)
  #expect(gap.cut(keeping: 26, nextToLower: false) == nil)
  #expect(gap.cut(keeping: -1, nextToLower: false) == nil)
  #expect(PixelGap(8, 8) == nil)
}

@Test(arguments: [1.0, 2.0])
func approximateDragFindsFourSidesEvenWhenAllCornersAreOutside(scale: CGFloat) throws {
  let box = CGRect(x: 51, y: 43, width: 159, height: 125)
  let screen = try map(scale: scale, boxes: [box])
  let start = CGPoint(x: 42 / scale, y: 33 / scale)
  let end = CGPoint(x: 222 / scale, y: 177 / scale)
  let result = screen.preview(from: start, to: end, intent: .measure)
  #expect(result.changed)
  #expect(result.box == box.applying(.init(scaleX: 1 / scale, y: 1 / scale)))
  #expect(result.box == screen.preview(from: end, to: start, intent: .measure).box)
  #expect(result.raw.origin == start)
  #expect(result.raw.maxX == end.x)
}

@Test func ambiguousEdgesLeaveTheUnresolvedSideManualAndDoNotJitter() throws {
  let screen = try map(boxes: [
    CGRect(x: 40, y: 20, width: 100, height: 170),
    CGRect(x: 152, y: 20, width: 80, height: 170),
  ])
  func proposal(_ x: Int, previous: SelectionPreview? = nil) -> SelectionPreview {
    screen.preview(
      from: CGPoint(x: 40, y: 20), to: CGPoint(x: x, y: 190),
      intent: .measure, previous: previous)
  }
  #expect(proposal(146).x.last == 146)
  let acquired = proposal(142)
  #expect(acquired.x.last == 140)
  let held = proposal(147, previous: acquired)
  #expect(held.x.last == 140)
  #expect(proposal(161, previous: held).x.last == 152)
}

@Test func blankAndTexturedAreasDoNotManufactureFourEdges() throws {
  let blank = try map(boxes: [])
  let point = CGPoint(x: 50, y: 50)
  #expect(blank.measurement(at: point) == nil)
  #expect(!blank.preview(from: point, to: CGPoint(x: 80, y: 120), intent: .crop).changed)
  let marks = try map(boxes: [CGRect(x: 46, y: 94, width: 5, height: 2)])
  #expect(!marks.preview(from: point, to: CGPoint(x: 145, y: 155), intent: .measure).changed)
  #expect(marks.measurement(at: CGPoint(x: -800, y: 900)) == nil)
}

@Test func sameFirstMarginSurvivesAChangingCrossSection() throws {
  let screen = try map(boxes: [
    CGRect(x: 8, y: 20, width: 32, height: 45),
    CGRect(x: 64, y: 20, width: 100, height: 180),
    CGRect(x: 204, y: 20, width: 32, height: 180),
  ])
  let start = CGPoint(x: 50, y: 20)
  let early = screen.preview(from: start, to: CGPoint(x: 100, y: 50), intent: .crop)
  let late = screen.preview(
    from: start, to: CGPoint(x: 182, y: 195), intent: .crop, previous: early)
  #expect(early.x.margin == 12)
  #expect(late.x.margin == early.x.margin)
  #expect(late.x.mirrored && late.x.last == 176)
}

@Test func approximateRetinaBoxRejectsTheNearerEdgeOfTheAdjacentCard() throws {
  let screen = try row(lastGap: 40, scale: 2)
  // Four pixels away from the left card, twenty from the start of the target.
  let a = CGPoint(x: 22, y: 16)
  let b = CGPoint(x: 89, y: 93)
  let card = CGRect(x: 32, y: 20, width: 50, height: 70)
  #expect(screen.preview(from: a, to: b, intent: .measure).box == card)
  #expect(screen.preview(from: b, to: a, intent: .measure).box == card)
}

@Test(arguments: [1.0, 2.0])
func nativeScrollFindsTheTopBetweenShortLinesAndLocksTheViewport(scale: CGFloat) throws {
  let screen = try map(
    scale: scale,
    boxes: [
      CGRect(x: 50, y: 193, width: 40, height: 8),
      CGRect(x: 50, y: 160, width: 17, height: 9),
      CGRect(x: 76, y: 160, width: 34, height: 9),
      CGRect(x: 51, y: 22, width: 201, height: 7),
    ])
  for descending in [false, true] {
    let a = CGPoint(x: 34 / scale, y: 185 / scale)
    let b = CGPoint(x: 280 / scale, y: 26 / scale)
    let p = screen.preview(from: descending ? a : b, to: descending ? b : a, intent: .scrolling)
    #expect(p.box.maxY == 181 / scale)
    #expect(p.box.minY == 26 / scale)
    #expect(p.box.minX == 34 / scale && p.box.maxX == 280 / scale)
  }
}

@Test func oneClickVisualTargetsNeedFourBoundaries() throws {
  let target = CGRect(x: 73, y: 44, width: 184, height: 132)
  let card = try map(scale: 2, boxes: [target])
  #expect(card.object(at: CGPoint(x: 43, y: 60)) == target.applying(.init(scaleX: 0.5, y: 0.5)))
  #expect(card.object(at: CGPoint(x: 22, y: 24)) == nil)
  #expect(card.object(at: CGPoint(x: -9, y: 14)) == nil)
}

@Test func offCenterPointerFindsTheWholeAvatar() throws {
  let context = try #require(
    CGContext(
      data: nil, width: 220, height: 180, bitsPerComponent: 8,
      bytesPerRow: 880, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 220, height: 180))
  context.setFillColor(gray: 0.1, alpha: 1)
  let avatar = CGRect(x: 60, y: 40, width: 86, height: 86)
  context.fillEllipse(in: avatar)
  let frame = try #require(context.makeImage())
  let edges = try #require(EdgeMap(frame, width: 220))
  let result = try #require(edges.object(at: CGPoint(x: 91, y: 95)))
  #expect(result == avatar)
}

@Test(arguments: [1.0, 2.0])
func roundAvatarHitUsesTheOuterBoundsAtFractionalEdges(scale: CGFloat) throws {
  let width = Int(320 * scale)
  let context = try #require(
    CGContext(
      data: nil, width: width, height: width, bitsPerComponent: 8,
      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.scaleBy(x: scale, y: scale)
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 320, height: 320))
  context.setFillColor(red: 0.2, green: 0.35, blue: 0.78, alpha: 1)
  let avatar = CGRect(x: 44, y: 203, width: 72, height: 72)
  context.fillEllipse(in: avatar)
  let frame = try #require(context.makeImage())
  let edges = try #require(EdgeMap(frame, width: 320))
  for p in [
    CGPoint(x: 74, y: 232), CGPoint(x: 57, y: 251), CGPoint(x: 86, y: 214), CGPoint(x: 80, y: 239),
  ] {
    #expect(edges.object(at: p) == avatar)
  }
}

@Test func nearbyMarksDoNotFrameAnImaginaryObject() throws {
  let marks = try map(boxes: [
    CGRect(x: 64, y: 112, width: 12, height: 15),
    CGRect(x: 244, y: 112, width: 12, height: 15),
    CGRect(x: 153, y: 44, width: 14, height: 12),
    CGRect(x: 153, y: 184, width: 14, height: 12),
  ])
  #expect(marks.object(at: CGPoint(x: 160, y: 120)) == nil)
}

@Test func interiorDecorationDoesNotReplaceButtonEdges() throws {
  let shell = CGRect(x: 68, y: 82, width: 185, height: 76)
  let context = try #require(
    CGContext(
      data: nil, width: 320, height: 240, bitsPerComponent: 8, bytesPerRow: 1280,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
  context.setFillColor(gray: 0.2, alpha: 1)
  context.fill(shell)
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 141, y: 111, width: 38, height: 18))
  let image = try #require(context.makeImage())
  let scene = try #require(EdgeMap(image, width: 320))
  #expect(scene.object(at: CGPoint(x: 83, y: 94)) == shell)
}

private func outlinedBanner() throws -> CGImage {
  let context = try #require(
    CGContext(
      data: nil, width: 1210, height: 252, bitsPerComponent: 8, bytesPerRow: 1210 * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.setFillColor(gray: 0.06, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 1210, height: 252))
  let card = CGRect(x: 56, y: 66, width: 1078, height: 120)
  context.setFillColor(red: 0.39, green: 0.28, blue: 0.09, alpha: 1)
  context.addPath(CGPath(roundedRect: card, cornerWidth: 12, cornerHeight: 12, transform: nil))
  context.fillPath()
  context.setFillColor(gray: 0.14, alpha: 1)
  context.fill(card.insetBy(dx: 2, dy: 2))
  return try #require(context.makeImage())
}

@Test(arguments: [1.0, 2.0])
func isolatedBannerKeepsTheFirstExteriorMarginInThePNG(scale: CGFloat) throws {
  let image = try outlinedBanner()
  let screen = try #require(EdgeMap(image, width: 1210 / scale))
  for reverse in [false, true] {
    let a = CGPoint(x: (reverse ? 1140 : 50) / scale, y: 202 / scale)
    let b = CGPoint(x: (reverse ? 30 : 1160) / scale, y: 50 / scale)
    let early = screen.preview(from: a, to: CGPoint(x: 500 / scale, y: b.y), intent: .crop)
    let cut = screen.preview(from: a, to: b, intent: .crop, previous: early)
    #expect(cut.x.margin == 6 && cut.x.mirrored)
    #expect(cut.y.margin == 16 && cut.y.mirrored)
    #expect(
      cut.box == CGRect(x: 50 / scale, y: 50 / scale, width: 1090 / scale, height: 152 / scale))
    let output = try #require(
      frozenSelection(
        image, box: cut.box, display: CGSize(width: 1210 / scale, height: 252 / scale)))
    #expect(output.width == 1090 && output.height == 152)
    let held = screen.preview(from: a, to: b, intent: .crop, previous: cut)
    #expect(held == cut)
    let resized = screen.preview(from: a, to: b, intent: .crop, fixedStart: true, adjustY: false)
    #expect(resized.x.mirrored && resized.box == cut.box)
    let measure = screen.preview(from: a, to: b, intent: .measure)
    #expect(measure.x.margin == nil && measure.y.margin == nil)
  }
}

@Test(arguments: [1.0, 2.0])
func verticalPaddingFollowsTheStartingSideAndTheResizeAnchor(scale: CGFloat) throws {
  let image = try outlinedBanner()
  let screen = try #require(EdgeMap(image, width: 1210 / scale))
  for down in [true, false] {
    let a = CGPoint(x: 46 / scale, y: (down ? 198 : 54) / scale)
    let b = CGPoint(x: 1144 / scale, y: (down ? 41 : 211) / scale)
    let expected = CGRect(x: 46 / scale, y: 54 / scale, width: 1098 / scale, height: 144 / scale)
    let cut = screen.preview(from: a, to: b, intent: .crop)
    #expect(cut.y.mirrored && cut.y.margin == 12)
    #expect(cut.x.mirrored && cut.x.margin == 10)
    #expect(cut.box == expected)
    let resized = screen.preview(from: a, to: b, intent: .crop, fixedStart: true, adjustX: false)
    #expect(resized.y.mirrored && resized.box == expected)
    let flushSides = screen.preview(
      from: CGPoint(x: 56 / scale, y: a.y), to: CGPoint(x: 1134 / scale, y: b.y), intent: .crop)
    #expect(flushSides.y.mirrored && flushSides.y.margin == 12)
    let reversed = screen.preview(from: b, to: a, intent: .crop)
    #expect(reversed.y.margin == 25)
    #expect(reversed.box.minY == 41 / scale && reversed.box.maxY == 211 / scale)
    let output = try #require(
      frozenSelection(
        image, box: cut.box, display: CGSize(width: 1210 / scale, height: 252 / scale)))
    #expect(output.width == 1098 && output.height == 144)
  }
}

@Test(arguments: [1.0, 2.0])
func exteriorPaddingNeverOverrunsTheScreenOrTheNextCard(scale: CGFloat) throws {
  for neighbor in [false, true] {
    var cards = [CGRect(x: 60, y: 8, width: 156, height: 140)]
    if neighbor {
      cards[0].origin.y += 60
      cards.append(CGRect(x: 60, y: 0, width: 156, height: 60))
    }
    let screen = try map(height: 350, scale: scale, boxes: cards)
    let a = CGPoint(x: 50 / scale, y: (cards[0].maxY + 12) / scale)
    let b = CGPoint(x: 226 / scale, y: (cards[0].minY - 5) / scale)
    let cut = screen.preview(from: a, to: b, intent: .crop)
    #expect(cut.y.insufficientSpace == 8 && !cut.y.mirrored)
    #expect(cut.box.minY == b.y)
  }
}

@Test(arguments: [1.0, 2.0])
func looseRulerEnclosureFitsOutsideTheNormalSnapRadius(scale: CGFloat) throws {
  let object = CGRect(x: 121, y: 81, width: 103, height: 67)
  let screen = try map(scale: scale, boxes: [object])
  let a = CGPoint(x: 37 / scale, y: 22 / scale)
  let b = CGPoint(x: 317 / scale, y: 212 / scale)
  let target = object.applying(.init(scaleX: 1 / scale, y: 1 / scale))
  for (from, to) in [(a, b), (b, a)] {
    let result = screen.preview(from: from, to: to, intent: .measure)
    #expect(result.box == target)
    #expect(result.raw.contains(target))
    #expect(screen.preview(from: from, to: to, intent: .crop).box != target)
  }
}

@Test func enclosureRejectsSeparatedObjectsAndClippedEdges() throws {
  let a = CGPoint(x: 20, y: 20)
  let b = CGPoint(x: 340, y: 220)
  for boxes in [
    [], [CGRect(x: 5, y: 75, width: 60, height: 60)],
    [CGRect(x: 60, y: 60, width: 40, height: 40), CGRect(x: 180, y: 60, width: 40, height: 40)],
  ] {
    let screen = try map(boxes: boxes)
    #expect(screen.enclosedObject(from: a, to: b) == nil)
  }
}

@Test(arguments: [1.0, 2.0])
func freehandRulerLoopFindsAnOffCenterRoundObject(scale: CGFloat) throws {
  let ctx = try #require(
    CGContext(
      data: nil, width: Int(240 * scale), height: Int(240 * scale),
      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.scaleBy(x: scale, y: scale)
  ctx.setFillColor(gray: 0.1, alpha: 1)
  ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 240))
  let circle = CGRect(x: 74, y: 83, width: 86, height: 86)
  ctx.setFillColor(gray: 0.95, alpha: 1)
  ctx.fillEllipse(in: circle)
  let image = try #require(ctx.makeImage())
  let screen = try #require(EdgeMap(image, width: 240, rulerTolerance: .medium))
  for direction in [-1.0, 1.0] {
    var loop = RulerLoop()
    for i in 0...30 {
      let angle = Double(i) * direction * Double.pi / 16
      loop.append(CGPoint(x: 120 + 90 * cos(angle), y: 120 + 82 * sin(angle)))
    }
    let raw = try #require(loop.enclosure(endingAt: CGPoint(x: 210, y: 120)))
    let fit = try #require(screen.enclosedObject(from: raw.origin, to: CGPoint(x: raw.maxX, y: raw.maxY)))
    #expect(fit.box == circle)
    #expect(loop.surrounds(fit.box))
    #expect(!loop.surrounds(CGRect(x: 32, y: 39, width: 12, height: 12)))
  }
}

@Test func aBacktrackIsNotARulerLoop() {
  var loop = RulerLoop()
  for i in Array(0...50) + Array((0...50).reversed()) {
    loop.append(CGPoint(x: i * 2, y: i * 3))
  }
  #expect(loop.enclosure(endingAt: .zero) == nil)
}
