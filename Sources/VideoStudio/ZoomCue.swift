import CoreGraphics
import Foundation

package struct ZoomCue: Identifiable, Codable, Equatable {
  package var id = UUID()
  package var start: Double
  package var end: Double
  package var x = 0.5
  package var y = 0.5
  package var amount = 1.8
  package enum Transition: String, Codable, CaseIterable {
    case smooth, linear, quick
  }
  package var transition: Transition?

  package var ramp: Double { min(0.35, (end - start) / 2) }

  package func progress(at time: Double) -> Double {
    guard time > start && time < end else { return 0 }
    let progress = min(1, min(time - start, end - time) / ramp)
    switch transition ?? .smooth {
    case .smooth: return (1 - cos(.pi * progress)) / 2
    case .linear: return progress
    case .quick: return 1 - pow(1 - progress, 3)
    }
  }
}

package struct MovieClick: Codable, Equatable {
  package var time: Double
  package let x: Double
  package let y: Double

  package init?(time: Double, point: CGPoint, bounds: CGRect) {
    guard time.isFinite, time >= 0, !bounds.isEmpty, bounds.width.isFinite, bounds.height.isFinite,
      bounds.contains(point)
    else { return nil }
    self.time = time
    x = (point.x - bounds.minX) / bounds.width
    y = (point.y - bounds.minY) / bounds.height
  }
}
