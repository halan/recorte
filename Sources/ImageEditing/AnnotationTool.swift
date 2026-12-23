import Foundation

/// Input and rendering behavior are independent of the order of toolbar buttons.
package enum AnnotationTool: String, Codable, CaseIterable, Sendable {
  case arrow, rectangle, ellipse, highlight, draw, line, counter, text
  case crop, pixelate, blur, spotlight, blackout, select, highlighter, image, copyArea

  package var isMask: Bool { self == .blur || self == .pixelate || self == .blackout }

  package var group: Self {
    switch self {
    case .ellipse: return .rectangle
    case .blur, .blackout: return .pixelate
    case .spotlight: return .highlight
    default: return self
    }
  }

  package func constrainedEndpoint(from start: CGPoint, to point: CGPoint) -> CGPoint {
    let dx = point.x - start.x
    let dy = point.y - start.y
    switch self {
    case .arrow, .line:
      let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
      let distance = hypot(dx, dy)
      return CGPoint(x: start.x + distance * cos(angle), y: start.y + distance * sin(angle))
    case .rectangle, .ellipse, .crop, .copyArea:
      let side = max(abs(dx), abs(dy))
      return CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
    default: return point
    }
  }
}

package enum AnnotationStyle: String, Codable, Sendable {
  case standard, openArrow, solidArrow, boxedText, monospacedText
}
