import AppKit
import ScreenCaptureKit

enum ScrollSourceError: LocalizedError {
  case unavailable

  var errorDescription: String? {
    L("Could not prepare scrolling capture. Select the area again.")
  }
}

@MainActor
enum ScrollSource {
  static func resolve<Value>(_ load: @MainActor () async throws -> Value?) async throws -> Value {
    for delay in [0, 80, 160, 320] {
      try Task.checkCancellation()
      if delay > 0 { try await Task.sleep(for: .milliseconds(delay)) }
      do {
        let candidate = try await load()
        try Task.checkCancellation()
        if let candidate { return candidate }
      } catch let error as CocoaError where error.code == .featureUnsupported {
        try Task.checkCancellation()
      }
    }
    throw ScrollSourceError.unavailable
  }

  static func canExcludeWindows(controls: Set<CGWindowID>, available: Set<CGWindowID>) -> Bool {
    controls.count == 2 && !controls.contains(kCGNullWindowID) && controls.isSubset(of: available)
  }

  static func filter(displayID: CGDirectDisplayID, controls: Set<CGWindowID>) async throws -> SCContentFilter?
  {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
    guard let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
    let pid = ProcessInfo.processInfo.processIdentifier
    if let app = content.applications.first(where: { $0.processID == pid })
      ?? content.windows.lazy.compactMap(\.owningApplication).first(where: { $0.processID == pid })
    {
      return SCContentFilter(display: display, excludingApplications: [app], exceptingWindows: [])
    }

    // A menu bar app can be missing from the application list while its windows are listed.
    guard canExcludeWindows(controls: controls, available: Set(content.windows.map(\.windowID))) else {
      return nil
    }
    let ids = Set(NSApp.windows.compactMap { CGWindowID(exactly: $0.windowNumber) }).union(controls)
    return SCContentFilter(
      display: display, excludingWindows: content.windows.filter { ids.contains($0.windowID) })
  }
}
