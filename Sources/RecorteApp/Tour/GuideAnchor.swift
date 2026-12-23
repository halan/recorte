import SwiftUI

extension View {
  /// Observe the final control bounds without changing layout, hit tests or focus.
  func guide(_ step: GuideStep?) -> some View {
    background { GuideTarget(step: step) }
  }
}

private enum TracksGuideTargets: EnvironmentKey {
  static let defaultValue = true
}

extension EnvironmentValues {
  var tracksGuideTargets: Bool {
    get { self[TracksGuideTargets.self] }
    set { self[TracksGuideTargets.self] = newValue }
  }
}

private struct GuideTarget: View {
  @Environment(\.tracksGuideTargets) private var tracksTargets
  let step: GuideStep?
  var body: some View {
    if tracksTargets, let step {
      GuideMarker(step: step).allowsHitTesting(false).accessibilityHidden(true)
    }
  }
}

private struct GuideMarker: NSViewRepresentable {
  let step: GuideStep
  func makeNSView(context: Context) -> GuideAnchor { GuideAnchor(step) }
  func updateNSView(_ view: GuideAnchor, context: Context) {
    if view.step != step {
      view.step = step
      GuidedTour.shared.register(view)
    }
  }
}

final class GuideAnchor: NSView {
  var step: GuideStep

  init(_ step: GuideStep, frame: CGRect = .zero) {
    self.step = step
    super.init(frame: frame)
    setAccessibilityElement(false)
  }

  required init?(coder: NSCoder) { nil }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil { GuidedTour.shared.register(self) }
  }

  var target: CGRect? {
    // An unclipped SwiftUI host may report the entire window as visibleRect.
    let visible = visibleRect.intersection(bounds)
    guard let window, !isHiddenOrHasHiddenAncestor, !visible.isEmpty,
      visible.width >= bounds.width * 0.8, visible.height >= bounds.height * 0.8
    else {
      return nil
    }
    return window.convertToScreen(convert(visible, to: nil))
  }
}

extension RegionView {
  /// The snap and timer badges are drawn directly in RegionView.
  func installGuideTargets() {
    guard !reviewing, recordAction == nil, !choosingWindow, strip == nil, !scrolling,
      !dragging, fixed == nil, !subviews.contains(where: { $0 is GuideAnchor })
    else { return }
    func badge(_ step: GuideStep, _ center: CGPoint) {
      addSubview(
        GuideAnchor(
          step,
          frame: CGRect(
            x: center.x - 58, y: center.y - 15, width: 116, height: 30)))
    }
    badge(ruler ? .measure : .area, snapPosition)
    if showsTimer { badge(.timer, timerPosition) }
  }
}
