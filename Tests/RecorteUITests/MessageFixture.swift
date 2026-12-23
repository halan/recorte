#if DEBUG
  import AppKit
  import Capture
  @testable import RecorteApp

  /// Everything in this thread is painted locally. Only the visible viewport
  /// changes between inputs. The capture engine receives neither text nor offsets.
  @MainActor
  struct MessageFixture {
    let body: CGImage
    let thread: CGImage
    let origin: Int
    static let width = 568
    static let screen = CGRect(x: 0, y: 0, width: 900, height: 568)
    static let viewport = CGRect(x: 226, y: 164, width: width, height: 362)
    private static let ink = NSColor(srgbRed: 0.12, green: 0.17, blue: 0.24, alpha: 1)
    private static let muted = NSColor(srgbRed: 0.31, green: 0.36, blue: 0.46, alpha: 1)
    private static let blue = NSColor(srgbRed: 0.12, green: 0.31, blue: 0.75, alpha: 1)
    private static let wash = NSColor(srgbRed: 0.93, green: 0.95, blue: 0.99, alpha: 1)

    private static func raster(_ w: Int, _ h: Int, paint: (CGContext) -> Void) -> CGImage {
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: w * 4, bitsPerPixel: 32)!
      NSGraphicsContext.saveGraphicsState()
      let graphics = NSGraphicsContext(bitmapImageRep: rep)!
      NSGraphicsContext.current = graphics
      NSColor.white.setFill()
      CGRect(x: 0, y: 0, width: w, height: h).fill()
      graphics.cgContext.interpolationQuality = .none
      paint(graphics.cgContext)
      NSGraphicsContext.restoreGraphicsState()
      return rep.cgImage!
    }

    private static func label(
      _ string: String, at x: Int, _ y: Int,
      size: CGFloat = 15, color: NSColor? = nil, bold: Bool = false
    ) {
      (string as NSString).draw(
        at: CGPoint(x: x, y: y),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
          .foregroundColor: color ?? ink,
        ])
    }

    static func withMenu(_ image: CGImage) -> CGImage {
      let h = image.height
      return raster(image.width, h) { context in
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: h))
        context.saveGState()
        context.setShadow(
          offset: CGSize(width: 0, height: -2), blur: 8,
          color: NSColor.black.withAlphaComponent(0.32).cgColor)
        NSColor.white.setFill()
        NSBezierPath(
          roundedRect: CGRect(x: 404, y: h - 84, width: 148, height: 80),
          xRadius: 9, yRadius: 9
        ).fill()
        context.restoreGState()
        label("Newest first", at: 422, h - 36, size: 14, color: blue, bold: true)
        label("Oldest first", at: 422, h - 68, size: 14)
      }
    }

    private static func message(earlier: Bool) -> CGImage {
      let h = 1420
      let raw = raster(width, h) { _ in
        label(
          earlier ? "Initial itinerary" : "Field notes for the coastal trail", at: 12, h - 62,
          size: 22, bold: true)
        label(earlier ? "Hello Morgan," : "Hello Alex,", at: 12, h - 112)
        label(
          earlier
            ? "Here is the first plan for next week."
            : "I walked the new route yesterday. Here are the changes for the guide.",
          at: 12, h - 144)
        let sections = [
          (
            "Trailhead", "Meet by the blue gate beside the visitor center.",
            "Look for a wooden sign with a map of the bay."
          ),
          (
            "North path", "Stay on the gravel path until the first wooden bridge.",
            "The short route to the left is still closed."
          ),
          (
            "Viewpoint", "The cliffs are easiest to photograph early in the morning.",
            "The second bench has the clearest view of the lighthouse."
          ),
          (
            "Old orchard", "Follow the stone wall along the eastern edge of the field.",
            "A small gate leads into the orchard near the end of the wall."
          ),
          (
            "River crossing", "Take the new bridge near the bend in the river.",
            "Mark the west ramp on the updated map."
          ),
          (
            "Lunch stop", "The picnic tables near the inlet have room for the whole group.",
            "There is a water fountain behind the information desk."
          ),
          (
            "Return route", "Follow the green markers back to the station.",
            "The last section runs alongside the old railway."
          ),
          (
            "Next steps", "Please update the map and send me the print proof on Thursday.",
            "I will bring the new photographs to the review."
          ),
        ]
        var y = h - 220
        for (i, section) in sections.enumerated() {
          label("\(i+1).  " + section.0, at: 12, y, size: 17, color: blue, bold: true)
          label(section.1, at: 12, y - 32)
          label(section.2, at: 12, y - 57)
          y -= 126
        }
        label("Thanks,", at: 12, y - 10)
        label(earlier ? "Alex" : "Morgan", at: 12, y - 36, bold: true)
        label(
          earlier ? "Earlier message" : "Walking Club  /  Field team", at: 12, y - 61, size: 14,
          color: muted)
      }
      var profile = ScrollDocument()
      precondition(profile.append(raw, alignment: nil) == .added)
      let first = profile.emptyRows.firstIndex(of: false)!
      let last = profile.emptyRows.lastIndex(of: false)!
      return raw.cropping(to: CGRect(x: 0, y: first - 12, width: width, height: last - first + 25))!
    }

    init() {
      let prior = Self.message(earlier: true)
      let target = Self.message(earlier: false)
      body = target
      let top = prior.height + 74
      origin = top
      let h = top + target.height + 260
      thread = Self.raster(900, h) { context in
        let x = Int(Self.viewport.minX)
        context.draw(
          prior, in: CGRect(x: x, y: h - prior.height, width: prior.width, height: prior.height))
        Self.label("Morgan   ·   to me", at: x + 12, h - top + 28, size: 14, bold: true)
        Self.label("Second message", at: x + 390, h - top + 28, size: 13, color: Self.muted)
        Self.muted.setFill()
        CGRect(x: x + 12, y: h - top + 12, width: 108, height: 1).fill()
        context.draw(
          target,
          in: CGRect(x: x, y: h - top - target.height, width: target.width, height: target.height))
        let reply = h - top - target.height - 28
        Self.muted.setFill()
        CGRect(x: x + 12, y: reply - 1, width: target.width - 24, height: 1).fill()
        Self.label("Reply", at: x + 12, reply - 44, color: Self.muted, bold: true)
        Self.label("Write a reply…", at: x + 12, reply - 83, color: Self.muted)
      }
    }

    func screenshot(offset: Int) -> CGImage {
      let h = Int(Self.screen.height)
      let region = CGRect(
        x: 0, y: origin - Int(Self.viewport.minY) + offset,
        width: Int(Self.screen.width), height: h)
      let slice = thread.cropping(to: region)!
      return Self.raster(Int(Self.screen.width), h) { context in
        context.draw(
          slice, in: CGRect(x: 0, y: h - slice.height, width: slice.width, height: slice.height))
        Self.wash.setFill()
        CGRect(x: 0, y: 0, width: 176, height: h).fill()
        CGRect(x: 0, y: h - 58, width: 900, height: 58).fill()
        Self.label("Mail", at: 30, h - 39, size: 19, bold: true)
        Self.label("Trip planning", at: 236, h - 39, size: 19, bold: true)
        Self.label("Inbox", at: 30, h - 97, color: Self.blue, bold: true)
        Self.label("Starred", at: 30, h - 133)
        Self.label("Drafts", at: 30, h - 169)
        Self.label("Sent", at: 30, h - 205)
        Self.label("1 of 8", at: 818, h - 36, size: 13, color: Self.muted)
      }
    }
  }
#endif
