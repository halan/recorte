import AppKit

/// Only animate the transient outline. The pinned geometry, clipboard and
/// exported pixels are final immediately, even during the first frame.
@MainActor
final class RulerContraction: NSView {
  private var animation: Task<Void, Never>?
  private var progress: CGFloat = 0
  private var target: CGRect = .zero
  private var color: NSColor = .controlAccentColor

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  nonisolated static func frame(
    from raw: CGRect, to fitted: CGRect, progress: CGFloat,
    reduced: Bool
  ) -> CGRect {
    guard !reduced, progress < 1 else { return fitted }
    let t = 1 - max(progress, 0)
    let remaining = t * t * t
    return CGRect(
      x: fitted.minX + (raw.minX - fitted.minX) * remaining,
      y: fitted.minY + (raw.minY - fitted.minY) * remaining,
      width: fitted.width + (raw.width - fitted.width) * remaining,
      height: fitted.height + (raw.height - fitted.height) * remaining)
  }

  func play(over parent: NSView, from raw: CGRect, to fitted: CGRect, ink: NSColor) {
    stop()
    guard raw != fitted, raw.contains(fitted), parent.window?.isVisible == true,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    else { return }
    frame = raw.insetBy(dx: -3, dy: -3)
    target = fitted.offsetBy(dx: -frame.minX, dy: -frame.minY)
    color = ink
    progress = 0
    parent.addSubview(self)
    let start = ProcessInfo.processInfo.systemUptime
    animation = Task { @MainActor [weak self] in
      while let self, !Task.isCancelled {
        progress = (ProcessInfo.processInfo.systemUptime - start) / 0.21
        if progress >= 1 || window?.isVisible != true
          || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        {
          stop()
          return
        }
        needsDisplay = true
        try? await Task.sleep(for: .milliseconds(12))
      }
    }
  }

  func stop() {
    animation?.cancel()
    animation = nil
    removeFromSuperview()
  }

  override func draw(_ dirtyRect: NSRect) {
    let raw = bounds.insetBy(dx: 3, dy: 3)
    let box = Self.frame(from: raw, to: target, progress: progress, reduced: false)
    let outline = NSBezierPath(rect: box)
    NSColor.white.withAlphaComponent(0.9).setStroke()
    outline.lineWidth = 3
    outline.stroke()
    color.setStroke()
    outline.lineWidth = 1.5
    outline.stroke()
  }
}
