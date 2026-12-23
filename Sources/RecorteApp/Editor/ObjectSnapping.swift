import AppKit
import ImageEditing

extension Canvas {
  var objectSnapEnabled: Bool { UserDefaults.standard.object(forKey: "objectSnap") as? Bool ?? true }

  func objectBounds(_ mark: Mark) -> CGRect {
    switch mark.tool {
    case .arrow: return mark.arrow(baseStroke).outline.boundingBoxOfPath
    case .text, .counter: return hitBox(mark)
    default: return mark.extent
    }
  }

  func attraction(_ box: CGRect, ignoring index: Int?, modifiers: NSEvent.ModifierFlags) -> CGPoint {
    guard objectSnapEnabled, !modifiers.contains(.option), !box.isNull else {
      alignment = ObjectAlignment()
      return .zero
    }
    var targets = [CGRect(origin: .zero, size: source.size)]
    if let originalFrame { targets.append(originalFrame) }
    for (i, other) in marks.enumerated() where i != index && !other.tool.isMask {
      let bounds = objectBounds(other)
      if !bounds.isNull { targets.append(bounds) }
      if other.tool == .arrow || other.tool == .line {
        for point in [other.a, other.b] { targets.append(CGRect(origin: point, size: .zero)) }
      }
    }
    return alignment.align(box, to: targets, zoom: zoom)
  }

  func snapped(_ point: CGPoint, ignoring index: Int?, modifiers: NSEvent.ModifierFlags) -> CGPoint {
    let delta = attraction(CGRect(origin: point, size: .zero), ignoring: index, modifiers: modifiers)
    return CGPoint(x: point.x + delta.x, y: point.y + delta.y)
  }

  func drawAlignment() {
    guard dragging, objectSnapEnabled else { return }
    let path = NSBezierPath()
    if let x = alignment.x?.guide {
      path.move(to: CGPoint(x: x, y: 0))
      path.line(to: CGPoint(x: x, y: source.size.height))
    }
    if let y = alignment.y?.guide {
      path.move(to: CGPoint(x: 0, y: y))
      path.line(to: CGPoint(x: source.size.width, y: y))
    }
    path.lineWidth = 1 / zoom
    NSColor.systemPink.setStroke()
    path.stroke()
  }
}
