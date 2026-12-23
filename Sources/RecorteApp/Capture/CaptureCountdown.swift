import SwiftUI

#if compiler(>=6.2)
  @available(macOS 26, *)
  private struct ClearTimerLens: NSViewRepresentable {
    let radius: CGFloat

    func makeNSView(context: Context) -> NSGlassEffectView {
      let glass = NSGlassEffectView()
      glass.style = .clear
      return glass
    }

    func updateNSView(_ glass: NSGlassEffectView, context: Context) {
      glass.cornerRadius = radius
    }
  }
#endif

private struct TimerGlass: ViewModifier {
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast

  @ViewBuilder func body(content: Content) -> some View {
    #if compiler(>=6.2)
      if #available(macOS 26, *) {
        if reduceTransparency || contrast == .increased {
          content.glassEffect(.regular, in: Capsule())
        } else {
          // Keep the center clear. The system refracts the backdrop at the curved edge.
          content
            .environment(\.colorScheme, .dark)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 1.25, y: 1)
            .background {
              GeometryReader { geometry in
                ClearTimerLens(radius: geometry.size.height / 2)
                  .overlay(Capsule().fill(.black.opacity(0.14)))
                  .allowsHitTesting(false)
              }
            }
            .overlay {
              Capsule().strokeBorder(
                LinearGradient(
                  colors: [
                    .white.opacity(0.28), .clear, .black.opacity(0.13), .clear,
                    .white.opacity(0.25),
                  ], startPoint: .top, endPoint: .bottom),
                lineWidth: 3
              )
              .allowsHitTesting(false)
              Capsule().strokeBorder(
                LinearGradient(
                  colors: [
                    .white.opacity(0.75), .white.opacity(0.08),
                    .black.opacity(0.12), .white.opacity(0.5),
                  ],
                  startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1
              )
              .allowsHitTesting(false)
            }
        }
      } else {
        content.background(.regularMaterial, in: Capsule())
      }
    #else
      content.background(.regularMaterial, in: Capsule())
    #endif
  }
}

extension View {
  func timerGlass() -> some View { modifier(TimerGlass()) }
}

@MainActor final class CaptureCountdown: ObservableObject {
  @Published private(set) var remaining = 0
  private(set) var panel: NSPanel?

  static func wait(_ seconds: Int, over target: CGRect?) async -> Bool {
    guard seconds > 0 else { return true }
    let countdown = CaptureCountdown()
    defer { countdown.hide() }
    do {
      for second in (1...seconds).reversed() {
        guard CaptureTimer().enabled else { return false }
        countdown.show(second, over: target)
        try await Task.sleep(for: .seconds(1))
      }
      countdown.hide()
      try await Task.sleep(for: .milliseconds(80))
      return CaptureTimer().enabled
    } catch { return false }
  }

  func show(_ seconds: Int, over target: CGRect?) {
    guard seconds > 0,
      let screen = target.flatMap({ frame in
        NSScreen.screens.first { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }
      }) ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
    else { hide(); return }
    remaining = seconds
    let area = target ?? screen.visibleFrame
    let bounds = screen.visibleFrame.insetBy(dx: 68, dy: 68)
    let center = CGPoint(
      x: min(max(area.midX, bounds.minX), bounds.maxX),
      y: min(max(area.midY, bounds.minY), bounds.maxY))
    let frame = CGRect(x: center.x - 60, y: center.y - 60, width: 120, height: 120)
    if panel == nil {
      let window = NSPanel(
        contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.isOpaque = false
      window.backgroundColor = .clear
      window.hasShadow = false
      window.hidesOnDeactivate = false
      window.ignoresMouseEvents = true
      window.animationBehavior = .none
      window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
      window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
      window.contentView = NSHostingView(rootView: CountdownNumber(timer: self))
      panel = window
    }
    panel?.setFrame(frame, display: true)
    panel?.orderFrontRegardless()
  }

  func hide() {
    panel?.close()
    panel = nil
    remaining = 0
  }
}

private struct CountdownNumber: View {
  @ObservedObject var timer: CaptureCountdown
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    Text(verbatim: String(timer.remaining))
      .font(.system(size: 60, weight: .semibold, design: .rounded).monospacedDigit())
      .contentTransition(.numericText(countsDown: true))
      .animation(reduced ? nil : .easeOut(duration: 0.16), value: timer.remaining)
      .frame(width: 108, height: 108).timerGlass()
      .accessibilityLabel(L("Countdown")).accessibilityValue(String(timer.remaining))
  }
}
