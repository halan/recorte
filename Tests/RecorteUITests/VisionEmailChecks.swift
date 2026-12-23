#if DEBUG
  import CoreGraphics
  import CoreText
  import Foundation
  import ImageEditing
  import MacAdapters
  import AppKit
  @testable import RecorteApp

  @MainActor
  func verifyVisionEmail() throws {
    let context = CGContext(
      data: nil, width: 720, height: 240, bitsPerComponent: 8,
      bytesPerRow: 2880, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 720, height: 240))
    let attributes: [NSAttributedString.Key: Any] = [
      .init(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 27, nil),
      .init(kCTForegroundColorAttributeName as String): CGColor(gray: 0.1, alpha: 1),
    ]
    for y in [64, 162] {
      context.textPosition = CGPoint(x: 72, y: y)
      CTLineDraw(
        CTLineCreateWithAttributedString(
          NSAttributedString(string: "alex@example.org", attributes: attributes)), context)
    }
    let image = context.makeImage()!
    for scale in [CGFloat(1), CGFloat(2)] {
      let hits = try VisionMaskTargets().detect(
        in: image, displayedAt: CGSize(width: 720 / scale, height: 240 / scale))
      func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x / scale, y: y / scale)
      }
      guard let first = hits.hit(at: point(88, 72)) else {
        checkUI(false, "No email target at the beginning of the address")
        return
      }
      checkUI(first.sensitive)
      checkUI(first.box.width >= 200 / scale && first.box.width < 320 / scale)
      checkUI(first == hits.hit(at: point(272, 72)))
      checkUI(first.matches.count == 1)
      checkUI(first.matches.first?.contains(point(272, 170)) == true)
    }
    logQA("Local Vision groups repeated email addresses at 1x and 2x")
  }
#endif
