import AppKit
import ImageEditing

extension Canvas {
  /// Frontmost eligible annotation wins. Mask handles have their own gesture path.
  func markIndex(at point: CGPoint) -> Int? {
    marks.indices.reversed().first { index in
      let mark = marks[index]
      guard !mark.tool.isMask, tool == .select || mark.tool == .arrow else { return false }
      if mark.tool == .arrow {
        return mark.arrow(baseStroke).contains(point, tolerance: 6 / zoom)
      }
      if mark.tool == .ellipse {
        let box = mark.extent.insetBy(dx: -4 / zoom, dy: -4 / zoom)
        return NSBezierPath(ovalIn: box).contains(point)
      }
      if !mark.textRegions.isEmpty {
        return mark.textRegions.contains { $0.insetBy(dx: -2, dy: -2).contains(point) }
      }
      return hitBox(mark).contains(point)
    }
  }

  func hitBox(_ mark: Mark) -> CGRect {
    let unit = max(3, source.size.width / 320) * mark.weight
    if mark.tool == .text || mark.tool == .counter {
      let size = (mark.text as NSString).size(withAttributes: [.font: mark.labelFont(unit)])
      if mark.tool == .counter {
        let radius = max(size.width, size.height) / 2 + unit
        return CGRect(x: mark.a.x - radius, y: mark.a.y - radius, width: radius * 2, height: radius * 2)
      }
      let box = CGRect(x: mark.a.x, y: mark.a.y - size.height / 2, width: size.width, height: size.height)
      return mark.style == .boxedText ? box.insetBy(dx: -2 * unit, dy: -unit) : box
    }
    if mark.tool == .highlighter && mark.textRegions.isEmpty {
      return mark.extent.insetBy(dx: -unit * 3, dy: -unit * 3)
    }
    let margin = max(unit, 5 * source.size.width / area.width)
    return mark.extent.insetBy(dx: -margin, dy: -margin)
  }
}
