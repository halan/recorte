import AppKit
import MacAdapters

extension CaptureDetails {
  /// Attribute only a window covering the capture center. Do not inspect window
  /// titles, clipboard contents or browser history to infer a missing address.
  static func detect(region: CGRect?, policy: CollectionPolicy) -> Self {
    guard policy.application || policy.address, let region, let top = NSScreen.screens.first?.frame.maxY,
      let windows = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements],
        kCGNullWindowID) as? [[String: Any]]
    else { return Self() }
    let point = CGPoint(x: region.midX, y: top - region.midY)
    for info in windows {
      guard info[kCGWindowLayer as String] as? Int == 0,
        let pid = info[kCGWindowOwnerPID as String] as? Int32,
        let bounds = info[kCGWindowBounds as String] as? NSDictionary,
        let rect = CGRect(dictionaryRepresentation: bounds), rect.contains(point),
        let app = NSRunningApplication(processIdentifier: pid)
      else { continue }
      let name = policy.application ? app.localizedName : nil
      let browsers = [
        "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox",
        "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser", "org.chromium.Chromium",
      ]
      guard policy.address, browsers.contains(app.bundleIdentifier ?? ""), AXIsProcessTrusted()
      else { return Self(application: name) }
      let element = AXUIElementCreateApplication(pid)
      AXUIElementSetMessagingTimeout(element, 0.15)
      func value(_ source: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(source, key as CFString, &result) == .success else { return nil }
        return result
      }
      guard let candidate = value(element, kAXFocusedWindowAttribute),
        CFGetTypeID(candidate) == AXUIElementGetTypeID()
      else { return Self(application: name) }
      let window = candidate as! AXUIElement
      var origin = CGPoint.zero, size = CGSize.zero
      guard let position = value(window, kAXPositionAttribute),
        let dimensions = value(window, kAXSizeAttribute),
        CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID(),
        AXValueGetValue(position as! AXValue, .cgPoint, &origin),
        AXValueGetValue(dimensions as! AXValue, .cgSize, &size),
        CGRect(origin: origin, size: size).integral == rect.integral
      else { return Self(application: name) }
      return Self(application: name, address: webAddress(value(window, kAXDocumentAttribute) as? String))
    }
    return Self()
  }
}
