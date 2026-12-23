import SwiftUI
import Testing
@testable import RecorteApp

@Test func tipsCoverEachStepExactlyOnce() {
  let all = GuideFeature.allCases.flatMap(\.steps)
  #expect(Set(all) == Set(GuideStep.allCases))
  #expect(all.count == GuideStep.allCases.count)
  for feature in GuideFeature.allCases {
    #expect(!feature.steps.isEmpty)
    #expect(feature.steps.allSatisfy { $0.feature == feature && !$0.message.isEmpty && !$0.title.isEmpty })
  }
}

@Test func firstUseIsIndependentAndPersistent() throws {
  let suite = "tips-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let history = GuideHistory(defaults: defaults)
  #expect(history.shouldShow(.area))
  history.markShown(.area)
  history.markShown(.area)
  let reopened = GuideHistory(defaults: try #require(UserDefaults(suiteName: suite)))
  #expect(!reopened.shouldShow(.area))
  #expect(reopened.shouldShow(.ruler))
  reopened.disable()
  #expect(!GuideFeature.allCases.contains(where: history.shouldShow))
  history.reset()
  #expect(GuideFeature.allCases.allSatisfy(reopened.shouldShow))
}

@Test func tipsPreserveSelectionTextAndOtherWindowKeys() {
  #expect(GuideKeys.action(key: 48, modifiers: [], inOwner: true, selecting: true, editing: false) == .next)
  #expect(
    GuideKeys.action(key: 48, modifiers: .shift, inOwner: true, selecting: true, editing: false) == .back)
  #expect(
    GuideKeys.action(key: 48, modifiers: .command, inOwner: true, selecting: true, editing: false) == nil)
  #expect(GuideKeys.action(key: 48, modifiers: [], inOwner: true, selecting: false, editing: false) == nil)
  for key: UInt16 in [53, 123, 124, 36] {
    #expect(
      GuideKeys.action(key: key, modifiers: [], inOwner: false, selecting: false, editing: false) == nil)
    #expect(GuideKeys.action(key: key, modifiers: [], inOwner: true, selecting: true, editing: false) == nil)
    #expect(GuideKeys.action(key: key, modifiers: [], inOwner: true, selecting: false, editing: true) == nil)
    #expect(
      GuideKeys.action(key: key, modifiers: .command, inOwner: true, selecting: false, editing: false) == nil)
  }
  #expect(GuideKeys.action(key: 36, modifiers: [], inOwner: true, selecting: false, editing: false) == nil)
  #expect(GuideKeys.action(key: 124, modifiers: [], inOwner: true, selecting: false, editing: false) == .next)
  #expect(GuideKeys.action(key: 123, modifiers: [], inOwner: true, selecting: false, editing: false) == .back)
  #expect(GuideKeys.action(key: 53, modifiers: [], inOwner: true, selecting: false, editing: false) == .skip)
}

@Test func tipsAvoidTargetsOnOffsetDisplays() throws {
  let display = CGRect(x: -1440, y: -320, width: 1440, height: 860)
  for x in [-1440, -720, -50] {
    for y in [-320, 18, 500] {
      let target = CGRect(x: x, y: y, width: 50, height: 40)
      let location = try #require(TipPlacement(target: target, visible: display))
      #expect(display.contains(location.frame))
      #expect(!location.frame.intersects(target))
      #expect(location.pointer >= 26)
    }
  }
  let tall = CGRect(x: -420, y: -260, width: 370, height: 760)
  #expect(TipPlacement(target: tall, visible: display)?.side == .left)
  #expect(TipPlacement(target: display, visible: display) == nil)
  #expect(TipPlacement(target: .zero, visible: display) == nil)
}

@MainActor @Test func guidedTourRendersWithSyntheticContent() throws {
  // Only the fixture supplies positions. Live tips read the final AppKit bounds.
  let controls: [(CGFloat, CGFloat)] = [
    (158, 86), (247, 43), (293, 43), (339, 43), (385, 43), (431, 43), (481, 60),
  ]
  #expect(controls.count == GuideFeature.tools.steps.count)
  for (index, step) in GuideFeature.tools.steps.enumerated() {
    try renderToolbar(step, index: index, x: controls[index].0, width: controls[index].1)
  }
}

@MainActor private func renderToolbar(_ step: GuideStep, index: Int, x: CGFloat, width: CGFloat) throws {
  let desktop = CGRect(x: 0, y: 0, width: 700, height: 436)
  let target = CGRect(x: x, y: 26, width: width, height: 38)
  let placement = try #require(TipPlacement(target: target, visible: desktop))
  let hole = CGRect(
    x: target.minX, y: desktop.height - target.maxY, width: target.width, height: target.height)
  let view = ZStack {
    PreviewExample(layout: PreviewStack(scale: 1, right: true, overlap: 20), enabled: false)
      .frame(width: 300).scaleEffect(2.7)
    CaptureStrip { _ in }.environment(\.tracksGuideTargets, false).position(
      x: desktop.midX, y: desktop.height - target.midY)
    Spotlight(hole: hole.insetBy(dx: -4, dy: -4))
    TipCard(step: step, index: index, count: GuideFeature.tools.steps.count, placement: placement) { _ in }
      .position(x: placement.frame.midX, y: desktop.height - placement.frame.midY)
  }.frame(width: desktop.width, height: desktop.height).clipped()
  let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light).background(Color.white))
  renderer.scale = 2
  let pixels = try #require(renderer.cgImage)
  #expect(pixels.width == 1400 && pixels.height == 872)
  if let folder = ProcessInfo.processInfo.environment["RECORTE_RENDER_COMPONENTS"] {
    let url = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    try #require(pixels.pngData(scale: 2)).write(
      to: url.appendingPathComponent(index == 0 ? "guided-tour.png" : "tip-\(index).png"))
  }
}
