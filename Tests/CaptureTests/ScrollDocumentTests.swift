import Capture
import CoreGraphics
import Foundation
import Testing

/// A top-down message raster with antialias-free strokes, a signature, a gap
/// and the beginning of a reply. Each line has a distinct combination of runs.
private func messageFrame(
  start: Int, rows: Int, top: Int = 0, bottom: Int = 0, scale: Int = 1,
  repeated: Bool = false, badge: UInt8? = nil, narrow: Bool = false
) throws -> CGImage {
  let w = 192 * scale
  let h = (top + rows + bottom) * scale
  let context = try #require(
    CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8,
      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
  for y in 0..<h {
    let inFrame = y / scale - top
    let line = start + inFrame
    for x in 0..<w {
      var ink: UInt8 = 255
      let column = x / scale
      let row = repeated ? line % 24 : line
      if inFrame < 0 || inFrame >= rows {
        ink = inFrame < 0 ? 32 : 92
        if let badge, inFrame >= rows {
          let y = inFrame - rows
          ink = badge == 0 ? 255 : (y < 2 ? 45 : 235)
          if y >= (badge == 0 ? 16 : 6) && y < bottom - 4 {
            if (12..<105).contains(column) { ink = 115 }
            if (145..<171).contains(column) { ink = badge }
          }
        }
      } else if row >= 12 && (row < 886 || row >= 926) {
        let n = (row - 12) / 24
        let within = (row - 12) % 24
        if within < 10, column >= 8, column < 160 - n * 19 % 53,
          ((column + n * 7) % (11 + n % 5)) < 7
        {
          ink = UInt8(12 + (n * 53 + within * 4 + column) % 65)
        }
      }
      if narrow && column > 31 { ink = column < 45 ? 225 : 255 }
      let i = (y * w + x) * 4
      bytes[i] = ink
      bytes[i + 1] = ink
      bytes[i + 2] = ink
      bytes[i + 3] = 255
    }
  }
  return try #require(context.makeImage())
}

private func rgba(_ image: CGImage) throws -> Data {
  let width = image.width
  let height = image.height
  let ctx = try #require(
    CGContext(
      data: nil, width: width, height: height,
      bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
  return Data(bytes: try #require(ctx.data), count: width * height * 4)
}

@Test(arguments: [1, 2])
func manualScrollKeepsFixedChromeOnceAndStopsBeforeReplyAtNativeResolution(scale: Int) throws {
  var document = ScrollDocument()
  var prior: CGImage?
  let offsets = [0, 77, 172, 264, 351, 437, 528, 616, 706, 772]
  var previous = 0
  for offset in offsets {
    let next = try messageFrame(start: offset, rows: 208, top: 24, bottom: 8, scale: scale)
    let alignment = prior.flatMap { alignFrames($0, next) }
    if prior != nil {
      let match = try #require(alignment)
      #expect(
        match
          == FrameAlignment(
            overlap: (240 - offset + previous) * scale,
            fixedTop: 24 * scale, fixedBottom: 8 * scale))
    }
    try #require(document.append(next, alignment: alignment) == .added)
    previous = offset
    prior = next
  }
  #expect(document.width == 192 * scale && document.height == 1012 * scale)
  #expect(document.joins.count == offsets.count - 1)
  var cuts = ScrollCuts(empty: document.emptyRows, scale: CGFloat(scale))
  let full = try #require(document.render(rows: 0..<document.height))
  let page = try messageFrame(start: 0, rows: 980, top: 24, bottom: 8, scale: scale)
  let identical = try rgba(full) == rgba(page)
  #expect(identical)
  cuts.set(24 * scale, boundary: .start)
  #expect(cuts.firstMargin == 12 * scale)
  let end = cuts.propose(930 * scale, boundary: .end, snapping: true)
  #expect(end.mirrored && end.margin == 12 * scale)
  #expect(end.row == 922 * scale)
  cuts.set(end.row, boundary: .end)
  let actual = try #require(document.render(rows: cuts.range))
  let expected = try messageFrame(start: 0, rows: 898, scale: scale)
  let same = try rgba(actual) == rgba(expected)
  #expect(same, "No row is repeated, lost, interpolated or taken from the reply.")
}

@Test func ambiguousRepeatedParagraphsCannotAdvanceTheCapture() throws {
  let a = try messageFrame(start: 0, rows: 224, repeated: true)
  let b = try messageFrame(start: 7, rows: 224, repeated: true)
  #expect(alignFrames(a, b) == nil)
  var document = ScrollDocument()
  #expect(document.append(a, alignment: nil) == .added)
  #expect(document.append(b, alignment: nil) == .uncertain)
  #expect(document.append(a, alignment: alignFrames(a, a)) == .noMovement)
  #expect(document.height == 224 && document.count == 1)
}

@Test func manualScrollKeepsTheOriginalTopMarginWhenTheLastGapIsShort() {
  var rows = [Bool](repeating: false, count: 180)
  for i in 0..<12 { rows[i] = true }
  for i in 140..<148 { rows[i] = true }
  let cut = ScrollCuts(empty: rows, scale: 2)
  let result = cut.propose(145, boundary: .end, snapping: true)
  #expect(result.available == 8 && result.margin == 12)
  #expect(!result.mirrored && result.row == 145)
  #expect(cut.propose(145, boundary: .end, snapping: false).available == nil)
}

@Test func adjustingAJoinAtOrBeyondTheFinalCutLeavesTheBodyAlone() {
  let original = [Bool](repeating: false, count: 1400)
  for join in [510, 1273, 1334] {
    var cuts = ScrollCuts(empty: original, scale: 2)
    cuts.set(1273, boundary: .end)
    for _ in 0..<3 {
      cuts.realign(empty: Array(original.dropLast()), at: join)
      #expect(cuts.end == (join == 510 ? 1272 : 1273))
      cuts.realign(empty: original, at: join)
      #expect(cuts.end == 1273)
    }
  }
}

@Test func oneBadJoinCanBeRepairedWithoutTouchingTheNeighbors() throws {
  var document = ScrollDocument()
  let frames = try [0, 80, 160, 240].map { try messageFrame(start: $0, rows: 240) }
  for (index, frame) in frames.enumerated() {
    let offset = index == 2 ? 155 : 160
    #expect(document.append(frame, alignment: index == 0 ? nil : .init(overlap: offset)) == .added)
  }
  #expect(document.height == 485)
  let before = document.joins
  var cuts = ScrollCuts(empty: document.emptyRows, scale: 1)
  cuts.set(457, boundary: .end)
  #expect(document.adjust(join: 1, by: 5) == true)
  cuts.realign(empty: document.emptyRows, at: before[1].row)
  #expect(cuts.end == 452 && document.height == 480)
  #expect(document.joins.map(\.adjustment) == [0, 5, 0])
  #expect(document.adjust(join: 1, by: -997) == false)
  #expect(document.adjust(join: 4, by: 1) == false)
  let result = try #require(document.render(rows: cuts.range))
  let expected = try messageFrame(start: 0, rows: 452)
  let same = try rgba(result) == rgba(expected)
  #expect(same)
  #expect(document.adjust(join: 1, by: 0) && document.height == 485)
  #expect(document.render(rows: 485..<486) == nil)
  #expect(document.render(rows: 0..<0) == nil)
}

@Test func repairRestoresMissingRowsFromTheRetainedOverlap() throws {
  let a = try messageFrame(start: 0, rows: 180)
  let b = try messageFrame(start: 80, rows: 180)
  var document = ScrollDocument()
  #expect(document.append(a, alignment: nil) == .added)
  #expect(document.append(b, alignment: .init(overlap: 104)) == .added)
  #expect(document.height == 256)
  #expect(document.adjust(join: 0, by: -4) == true)
  let join = try #require(document.render(rows: 174..<194))
  let same = try rgba(join) == rgba(messageFrame(start: 174, rows: 20))
  #expect(same && document.height == 260)
}

@Test func scrollingRejectsMismatchedBoundsAndInvalidAlignment() throws {
  let frame = try messageFrame(start: 0, rows: 120)
  let other = try messageFrame(start: 1, rows: 119)
  var d = ScrollDocument()
  #expect(d.append(frame, alignment: nil) == .added)
  #expect(d.append(other, alignment: .init(overlap: 60)) == .uncertain)
  #expect(d.append(frame, alignment: .init(overlap: 50, fixedTop: 50)) == .uncertain)
  #expect(d.append(frame, alignment: .init(overlap: -10)) == .uncertain)
  #expect(d.height == 120 && d.count == 1 && d.joins.isEmpty)
}

@Test func localRetakeRequiresUniqueAnchorsOnBothSides() throws {
  var d = ScrollDocument()
  for offset in [0, 80, 160, 240] {
    let frame = try messageFrame(start: offset, rows: 240)
    #expect(
      d.append(frame, alignment: offset == 0 ? nil : .init(overlap: offset == 160 ? 155 : 160))
        == .added)
  }
  let wrong = try messageFrame(start: 0, rows: 240)
  let ambiguous = try messageFrame(start: 190, rows: 240, repeated: true)
  let before = d.joins
  #expect(d.retake(join: 1, using: wrong) == false)
  #expect(d.retake(join: 1, using: ambiguous) == false)
  #expect(d.joins == before && d.height == 485)
  let replacement = try messageFrame(start: 194, rows: 240)
  try #require(d.retake(join: 1, using: replacement) == true)
  #expect(d.height == 480 && d.joins.map(\.row) == [240, 320, 400])
  let image = try #require(d.render(rows: 0..<480))
  let same = try rgba(image) == rgba(messageFrame(start: 0, rows: 480))
  #expect(same)
}

@Test(arguments: [1, 2], [48, 104])
func stickyFooterWithChangingButtonKeepsEveryBodyRow(scale: Int, footer: Int) throws {
  var document = ScrollDocument()
  var previous: CGImage?
  let body = 240 - footer
  let offsets = [0, 47, 94, 141, 178, 181, 181]
  for (index, offset) in offsets.enumerated() {
    let frame = try messageFrame(
      start: offset, rows: body, bottom: footer, scale: scale, badge: index.isMultiple(of: 2) ? 15 : 210)
    let match = previous.flatMap { alignFrames($0, frame) }
    let result = document.append(frame, alignment: match)
    try #require(result == (index == offsets.count - 1 ? .noMovement : .added))
    previous = frame
  }
  let output = try #require(document.render(rows: 0..<document.height))
  let expected = try messageFrame(start: 0, rows: body + 181, bottom: footer, scale: scale, badge: 210)
  #expect(document.height == expected.height)
  let same = try rgba(output) == rgba(expected)
  #expect(same)
}

@Test(arguments: [1, 2])
func whiteFooterPaddingRevealedByLaterText(scale: Int) throws {
  var document = ScrollDocument()
  var previous: CGImage?
  for offset in [0, 47, 94, 141, 181] {
    let frame = try messageFrame(start: offset, rows: 192, bottom: 48, scale: scale, badge: 0)
    let match = previous.flatMap { alignFrames($0, frame) }
    try #require(document.append(frame, alignment: match) == .added)
    previous = frame
  }
  let output = try #require(document.render(rows: 0..<document.height))
  let expected = try messageFrame(start: 0, rows: 373, bottom: 48, scale: scale, badge: 0)
  let same = try rgba(output) == rgba(expected)
  #expect(same)
}

@Test func footerRefinementNeverRemovesText() throws {
  var document = ScrollDocument()
  let frame = try messageFrame(start: 0, rows: 192, bottom: 48)
  try #require(document.append(frame, alignment: nil) == .added)
  try #require(document.append(frame, alignment: .init(overlap: 180, fixedBottom: 48)) == .added)
  let before = try #require(document.render(rows: 0..<document.height))
  #expect(document.append(frame, alignment: .init(overlap: 180, fixedBottom: 72)) == .uncertain)
  let after = try #require(document.render(rows: 0..<document.height))
  let same = try rgba(before) == rgba(after)
  #expect(same && document.count == 2)
}

@Test func verticalDividerBesideNarrowTextIsNotAFooter() throws {
  let a = try messageFrame(start: 0, rows: 240, narrow: true)
  let b = try messageFrame(start: 59, rows: 240, narrow: true)
  #expect(alignFrames(a, b) == FrameAlignment(overlap: 181))
}

@Test(arguments: [1, 2], [1, 2, 3])
func floatingMenusAppearOnceAtTheirOwnEdges(scale: Int, edges: Int) throws {
  let width = 320, height = 360
  func frame(_ offset: Int, rows: Int, newText: Bool = false) throws -> CGImage {
    let context = try #require(
      CGContext(
        data: nil, width: width * scale, height: rows * scale,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ gray: CGFloat) {
      context.setFillColor(gray: gray, alpha: 1)
      context.fill(CGRect(x: x, y: rows - y - h, width: w, height: h))
    }
    box(0, 0, width, rows, 1)
    for y in 0..<rows {
      let line = offset + y
      box(8, y, 48 + line * 37 % 237, 1, CGFloat(line * 41 % 199) / 255)
    }
    if newText {
      box(12, 10, 130, 54, 0.13)
      box(188, rows - 74, 106, 50, 0.23)
    }
    for (x, y, flag) in [(182, 0, 1), (38, rows - 86, 2)] where edges & flag != 0 {
      box(x - 4, y - 3, 112, 94, 0.8)
      box(x, y, 104, 86, 1)
      box(x + 12, y + 18, 61, 12, 0.5)
      box(x + 12, y + 52, 74, 12, 0.1)
    }
    return try #require(context.makeImage())
  }
  var document = ScrollDocument()
  var previous: CGImage?
  for offset in [0, 42, 83, 116, 159, 160] {
    let image = try frame(offset, rows: height)
    let match = previous.flatMap { alignFrames($0, image) }
    try #require(document.append(image, alignment: match) == .added)
    previous = image
  }
  if edges == 3 {
    let changed = try frame(160, rows: height, newText: true)
    let current = try #require(previous)
    let result = alignFrames(current, changed, lastJoin: document.lastJoin)
    #expect(result?.overlap != current.height, "Text next to menus is still page content")
    let repair = try frame(60, rows: height)
    let repaired = document.retake(join: 0, using: repair)
    #expect(repaired)
  }
  let result = try #require(document.render(rows: 0..<document.height))
  let expected = try frame(0, rows: height + 160)
  let identical = try rgba(result) == rgba(expected)
  #expect(identical)
}
