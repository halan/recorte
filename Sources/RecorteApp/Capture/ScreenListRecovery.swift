import Capture
import AppKit
import MacAdapters
import Observation

/// An incomplete or unfamiliar Settings layout produces no sample.
/// Never retain other app names or treat a row change as an authorization.
struct ScreenListSample: Equatable, Sendable {
  let rows: Int
  let containsRecorte: Bool
  let depth: CGFloat

  static func read(pid: pid_t, bounds: CGRect) async -> Self? {
    guard AXIsProcessTrusted(), !Task.isCancelled else { return nil }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.05)
    func item(_ x: CGFloat, _ y: CGFloat) -> AXUIElement? {
      var element: AXUIElement?
      guard AXUIElementCopyElementAtPosition(app, Float(bounds.minX + x), Float(y), &element) == .success,
        let element
      else { return nil }
      AXUIElementSetMessagingTimeout(element, 0.05)
      return element
    }
    func attribute(_ item: AXUIElement, _ key: String) -> CFTypeRef? {
      var value: CFTypeRef?
      guard AXUIElementCopyAttributeValue(item, key as CFString, &value) == .success else { return nil }
      return value
    }
    func centerY(_ item: AXUIElement) -> CGFloat? {
      var point = CGPoint.zero
      var size = CGSize.zero
      guard let p = attribute(item, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
        let s = attribute(item, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(),
        AXValueGetValue(p as! AXValue, .cgPoint, &point),
        AXValueGetValue(s as! AXValue, .cgSize, &size), size.height > 0
      else { return nil }
      return point.y + size.height / 2
    }
    let point = CGPoint(x: bounds.maxX - 80, y: bounds.minY + PermissionPane.firstRowDepth)
    let frames = await SelectionGeometryReader.ancestors(pid: pid, point: point, display: bounds)
    return interpret(
      bounds: bounds, frames: frames, item: item,
      string: { attribute($0, $1) as? String }, centerY: centerY, same: { CFEqual($0, $1) })
  }

  // Use the same hit tests and AX attribute selection for live and synthetic panes.
  static func interpret<Element>(
    bounds: CGRect, frames: [CGRect],
    item: (CGFloat, CGFloat) -> Element?, string: (Element, String) -> String?,
    centerY: (Element) -> CGFloat?, same: (Element, Element) -> Bool
  ) -> Self? {
    func hasFooter(_ rect: CGRect) -> Bool {
      let y = bounds.maxY - rect.minY - 12
      guard let plus = item(rect.minX + 12, y), let minus = item(rect.minX + 37, y) else { return false }
      return !same(plus, minus) && string(plus, kAXRoleAttribute) == kAXButtonRole
        && string(minus, kAXRoleAttribute) == kAXButtonRole
    }
    // When the last row vanishes the normal probe no longer hits a row.
    // Require a distinct pair of footer buttons at the expected new location.
    if let footer = frames.first(where: {
      $0.width >= 300 && (22...26).contains($0.height) && (0...40).contains(bounds.width - $0.maxX)
        && (60...PermissionPane.firstRowDepth).contains(bounds.height - $0.maxY)
    }) {
      guard hasFooter(footer) else { return nil }
      return Self(rows: 0, containsRecorte: false, depth: bounds.height - footer.minY)
    }
    guard let list = PermissionPane.firstList(frames, in: bounds.size), hasFooter(list) else { return nil }
    // Recognize whole rows and the +/- footer only. Avoid inferring removal
    // from scrolling, a clipped list or a different row height.
    let rows = Int((list.height - 24) / 40 + 0.5)
    guard (1...24).contains(rows), abs(list.height - CGFloat(rows * 40 + 24)) <= 2 else { return nil }
    let deadline = ContinuousClock.now + .milliseconds(300)
    var found = false
    for index in 0..<rows {
      guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
      let y = bounds.maxY - list.maxY + CGFloat(index * 40 + 20)
      // Different row counts can produce identical list heights. Verify every
      // switch center so a fixed sampling stride cannot skip or repeat an app.
      guard let toggle = item(list.maxX - 28, y), let observedY = centerY(toggle),
        abs(observedY - y) <= 3, let role = string(toggle, kAXRoleAttribute),
        role == kAXCheckBoxRole || role == "AXSwitch"
      else { return nil }
      let name: String?
      if let label = item(list.minX + 46, y), string(label, kAXRoleAttribute) == kAXStaticTextRole {
        name = string(label, kAXValueAttribute)
      } else {
        name = string(toggle, kAXTitleAttribute) ?? string(toggle, kAXDescriptionAttribute)
      }
      guard let name, !name.isEmpty else { return nil }
      if name == "Recorte" { found = true }
    }
    return Self(rows: rows, containsRecorte: found, depth: bounds.height - list.minY)
  }
}

@MainActor @Observable
final class ScreenListRecovery {
  let hint: ScreenGrantHistory.Hint
  private var progress = RemovalProgress()
  var adding: Bool { progress.adding }

  init(_ hint: ScreenGrantHistory.Hint) { self.hint = hint }

  var watching: Bool { hint != .normal && progress.watching }

  func toggleStep() { progress.toggleStep() }

  func update(_ sample: ScreenListSample?) {
    guard watching else { return }
    progress.update(
      sample.map {
        RemovalProgress.Sample(rows: $0.rows, containsRecorte: $0.containsRecorte, depth: $0.depth)
      })
  }
}
