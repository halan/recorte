import SwiftUI

enum RecordingBarLayout {
  static let size = CGSize(width: 216, height: 48)

  static func frame(near area: CGRect, visible: CGRect, allowInside: Bool) -> CGRect? {
    let bounds = visible.insetBy(dx: 6, dy: 6)
    let w = size.width, h = size.height
    guard bounds.width >= w, bounds.height >= h, visible.intersects(area) else { return nil }
    let x = min(max(area.midX - w / 2, bounds.minX), bounds.maxX - w)
    let y = min(max(area.midY - h / 2, bounds.minY), bounds.maxY - h)
    for point in [
      CGPoint(x: x, y: area.minY - h - 12), CGPoint(x: x, y: area.maxY + 12),
      CGPoint(x: area.maxX + 12, y: y), CGPoint(x: area.minX - w - 12, y: y),
    ] {
      let frame = CGRect(origin: point, size: size)
      if bounds.contains(frame) { return frame }
    }
    guard allowInside else { return nil }
    return CGRect(x: x, y: bounds.minY + 8, width: w, height: h)
  }
}

@MainActor final class RecordingBar: ObservableObject {
  weak var session: RecordingSession?
  @Published var elapsed = 0
  @Published var paused = false
  @Published var ready = false
  @Published var confirming = false
  private(set) var panel: NSPanel?
  var allowInside = false

  func position(_ area: CGRect) {
    let screen = NSScreen.screens.max {
      $0.frame.intersection(area).areaSize < $1.frame.intersection(area).areaSize
    }
    guard let screen,
      let frame = RecordingBarLayout.frame(
        near: area, visible: screen.visibleFrame, allowInside: allowInside)
    else { panel?.orderOut(nil); return }
    if panel == nil {
      let window = NSPanel(
        contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.isOpaque = false
      window.hidesOnDeactivate = false
      window.backgroundColor = .clear
      window.hasShadow = false
      window.animationBehavior = .none
      window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
      window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
      window.contentView = NSHostingView(rootView: RecordingButtons(bar: self))
      panel = window
    }
    if panel?.frame != frame { panel?.setFrame(frame, display: true) }
    if panel?.isVisible != true { panel?.orderFrontRegardless() }
  }

  func close() {
    panel?.close()
    panel = nil
    confirming = false
  }
}

private extension CGRect {
  var areaSize: CGFloat { isNull ? 0 : width * height }
}

private struct RecordingButtons: View {
  @ObservedObject var bar: RecordingBar
  var body: some View {
    HStack(spacing: 6) {
      if bar.confirming {
        Button(L("Cancel")) { bar.confirming = false }
          .buttonStyle(.bordered)
        Button(L("Discard & Restart")) {
          bar.confirming = false
          bar.session?.restart()
        }.buttonStyle(.borderedProminent).tint(.red)
      } else {
        Image(systemName: bar.paused ? "pause.fill" : "circle.fill")
          .font(.system(size: 10)).foregroundStyle(bar.paused ? Color.orange : .red)
        Text(String(format: "%02d:%02d", bar.elapsed / 60, bar.elapsed % 60))
          .font(.system(size: 14, weight: .medium).monospacedDigit()).frame(width: 54)
        Divider().frame(height: 20)
        control(bar.paused ? "play.fill" : "pause.fill", bar.paused ? L("Resume") : L("Pause")) {
          if bar.paused { bar.session?.resume() } else { bar.session?.pause() }
        }
        control("arrow.counterclockwise", L("Restart")) { bar.confirming = true }
        control("stop.fill", L("Stop"), stop: true) { bar.session?.stop() }
      }
    }
    .font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
    .padding(.horizontal, 8).frame(
      width: RecordingBarLayout.size.width, height: RecordingBarLayout.size.height
    )
    .timerGlass()
    .disabled(!bar.ready)
  }
  private func control(
    _ icon: String, _ title: String, stop: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon).font(.system(size: 14, weight: .semibold))
        .frame(width: 31, height: 31).foregroundStyle(stop ? Color.white : .primary)
        .background(stop ? Color.red : Color.primary.opacity(0.08), in: Circle())
    }.buttonStyle(.plain).help(title).accessibilityLabel(title)
  }
}
