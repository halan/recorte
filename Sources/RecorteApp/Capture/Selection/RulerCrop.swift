import AppKit
import Capture

/// The frozen source has no transient drawing, pinned labels or composition grid.
struct RulerCrop {
  let rect: CGRect
  let scale: CGFloat
  let png: Data

  static func encode(_ rects: [CGRect], from image: CGImage, display: CGSize) -> [Self]? {
    guard !rects.isEmpty, display.width > 0 else { return nil }
    let scale = CGFloat(image.width) / display.width
    var crops = [Self]()
    for rect in rects {
      guard let pixels = frozenSelection(image, box: rect, display: display),
        let data = pixels.pngData(scale: scale)
      else { return nil }
      crops.append(Self(rect: rect, scale: scale, png: data))
    }
    return crops
  }
}

extension RegionView {
  func cleanRects(all: Bool) -> [CGRect] {
    board.captureRects(at: pointer, all: all, padding: objectPadding, in: bounds)
  }

  func captureCleanObjects(all: Bool = false, copy: Bool = false) {
    guard ruler, !cropping, !dragging, !rulerInBackground, let snapshot,
      let crops = RulerCrop.encode(cleanRects(all: all), from: snapshot, display: bounds.size)
    else {
      NSSound.beep()
      return
    }
    guard confirmRulerAccess() else { return }
    if copy, let crop = crops.first {
      NSPasteboard.general.clearContents()
      guard NSPasteboard.general.setData(crop.png, forType: .png) else {
        NSSound.beep()
        return
      }
      NSAccessibility.post(
        element: self, notification: .announcementRequested,
        userInfo: [.announcement: L("Copied"), .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    } else {
      captureObjects?(crops)
    }
  }

  @objc func selectObjectPadding(_ item: NSMenuItem) {
    objectPadding = CGFloat(item.tag)
    needsDisplay = true
  }

  func drawCleanTarget() {
    guard let point = pointer, let object = board.object(at: point), let rect = cleanRects(all: false).first
    else { return }
    if rect != object {
      let outline = NSBezierPath(rect: rect)
      outline.lineWidth = 1.5
      outline.setLineDash([5, 3], count: 2, phase: 0)
      rulerInk(at: object.origin).setStroke()
      outline.stroke()
    }
    if object.contains(point), !showingCrosshair, !showRulerHints {
      let hint = L("Capture object") + "  ↩    ·    " + L("Copy PNG") + "  ⇧⌘C"
      badge(hint, at: CGPoint(x: bounds.midX, y: point.y < 72 ? bounds.maxY - 36 : 36))
    }
  }
}
