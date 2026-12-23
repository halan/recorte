import AppKit

/// A short vertical hop above the app icon. Keep the entire flight in a
/// separate click-through window so the card's rounded edge cannot clip it.
@MainActor
final class PermissionArrow: NSView {
  nonisolated static let size = CGSize(width: 48, height: 84)
  nonisolated static let cardOverlap: CGFloat = 40
  nonisolated static let baseInset: CGFloat = 8
  nonisolated private static let tipHeight: CGFloat = 27
  nonisolated static var peakAboveCard: CGFloat {
    baseInset + tipHeight + height(at: 0.39, reduceMotion: false) - cardOverlap
  }
  var pointsRight = false
  private(set) var offset: CGFloat = 0
  private var animation: Task<Void, Never>?

  nonisolated static func height(at seconds: Double, reduceMotion: Bool) -> CGFloat {
    if reduceMotion { return 12 }
    let t = seconds.truncatingRemainder(dividingBy: 1.65)
    if t < 0.78 {
      let phase = t / 0.78
      return 34 * 4 * phase * (1 - phase)
    }
    if t < 1.06 {
      let phase = (t - 0.78) / 0.28
      return 5 * 4 * phase * (1 - phase)
    }
    return 0
  }

  func animate() {
    animation?.cancel()
    let start = ProcessInfo.processInfo.systemUptime
    animation = Task { @MainActor [weak self] in
      while let self, !Task.isCancelled, self.window?.isVisible == true {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let next = Self.height(at: elapsed, reduceMotion: reduced)
        if self.offset != next {
          self.offset = next
          self.needsDisplay = true
        }
        try? await Task.sleep(for: .milliseconds(reduced ? 250 : 16))
      }
    }
  }

  func stop() {
    animation?.cancel()
    animation = nil
  }

  override func draw(_ dirtyRect: NSRect) {
    drawArrow(offset: offset)
  }

  func drawArrow(offset: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    if pointsRight {
      let transform = NSAffineTransform()
      transform.translateX(by: 0, yBy: bounds.height)
      transform.rotate(byDegrees: -90)
      transform.concat()
    }
    Self.draw(at: CGPoint(x: Self.size.width / 2, y: Self.baseInset + offset))
  }

  static func draw(at base: CGPoint) {
    let path = NSBezierPath()
    path.move(to: CGPoint(x: base.x - 4, y: base.y))
    for (x, y): (CGFloat, CGFloat) in [(4, 0), (4, 14), (12, 14), (0, tipHeight), (-12, 14), (-4, 14)] {
      path.line(to: CGPoint(x: base.x + x, y: base.y + y))
    }
    path.close()
    path.lineJoinStyle = .round
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowOffset = CGSize(width: 0, height: -2)
    shadow.shadowBlurRadius = 5
    shadow.set()
    NSColor.white.setStroke()
    path.lineWidth = 6
    path.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let blue = NSColor(srgbRed: 0.02, green: 0.48, blue: 1, alpha: 1)
    blue.setFill()
    blue.setStroke()
    path.lineWidth = 1.5
    path.fill()
    path.stroke()
  }
}
