import CoreGraphics
import Foundation

/// Core Graphics can still report an earlier grant after removal in Settings.
/// Confirm positive results in a fresh invocation of this same signed executable.
/// Neither process requests consent or reads screen content.
package struct ScreenAccessProbe {
  private static let argument = "--preflight-screen-access"
  private static let granted: Int32 = 20
  private static let denied: Int32 = 21

  let current: () -> Bool
  let fresh: () -> Bool?

  func allowed() -> Bool {
    current() && fresh() == true
  }

  static func checkAsync() async -> Bool {
    guard !Task.isCancelled else { return false }
    let granted = await Task.detached(priority: .userInitiated) { check() }.value
    return granted && !Task.isCancelled
  }

  static func check() -> Bool {
    let allowed = ScreenAccessProbe(current: CGPreflightScreenCaptureAccess, fresh: readFreshDecision)
      .allowed()
    if allowed { ScreenGrantHistory.rememberGrant() }
    return allowed
  }

  // Dispatch before initializing AppKit, the status item or the test harness.
  package static func handleCommandLine() {
    guard CommandLine.arguments.dropFirst().first == argument else { return }
    exit(CGPreflightScreenCaptureAccess() ? granted : denied)
  }

  static func readFreshDecision() -> Bool? {
    guard Bundle.main.bundleURL.pathExtension == "app",
      let executable = Bundle.main.executableURL
    else { return nil }
    let child = Process()
    child.executableURL = executable
    child.arguments = [argument]
    child.standardInput = FileHandle.nullDevice
    child.standardOutput = FileHandle.nullDevice
    child.standardError = FileHandle.nullDevice
    let finished = DispatchSemaphore(value: 0)
    child.terminationHandler = { _ in finished.signal() }
    do { try child.run() } catch { return nil }
    guard finished.wait(timeout: .now() + .milliseconds(500)) == .success else {
      if child.isRunning { child.terminate() }
      return nil
    }
    guard child.terminationReason == .exit else { return nil }
    switch child.terminationStatus {
    case granted: return true
    case denied: return false
    default: return nil
    }
  }
}
