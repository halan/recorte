import AppKit
import AVFoundation
import Combine

/// Screen authorization is passive. A blocked action ends at the permission
/// hub before any capture backend can trigger a system prompt.
@MainActor
final class ScreenCapturePermission: ObservableObject {
  enum Status { case notRequested, blocked, authorized }
  @Published private(set) var status: Status = .notRequested
  private let preflight: () -> Bool
  var willRequest: (() -> Void)?
  var guide: (([PermissionPane]) -> Void)?
  var accessibilityAllowed = { PermissionPane.accessibility.allowed }
  var mediaAllowed: (PermissionPane) -> Bool = { $0.allowed }
  private var requested = false
  private var requestedAccessibility = false
  private(set) var isRequesting = false

  let checksAsynchronously: Bool
  private let recheck: () async -> Bool

  init(preflight: (() -> Bool)? = nil, asyncProbe: (() async -> Bool)? = nil) {
    checksAsynchronously = asyncProbe != nil || preflight == nil
    self.preflight = preflight ?? ScreenAccessProbe.check
    if let asyncProbe {
      recheck = asyncProbe
    } else if let preflight {
      recheck = { preflight() }
    } else {
      recheck = ScreenAccessProbe.checkAsync
    }
  }

  func revalidate() async -> Bool {
    guard !isRequesting, !Task.isCancelled else { return false }
    let granted = await recheck()
    guard !isRequesting, !Task.isCancelled else { return false }
    return apply(granted)
  }

  // Recheck without opening a permission guide or restarting a capture.
  func allowsDelivery() -> Bool {
    !isRequesting && preflight()
  }

  func refresh() {
    let next: Status = preflight() ? .authorized : (requested ? .blocked : .notRequested)
    if status != next { status = next }
  }

  func ensureAccess() -> Bool {
    guard !isRequesting else { return false }
    return apply(preflight())
  }

  private func apply(_ granted: Bool) -> Bool {
    guard granted else {
      showBlockedScreenGuide()
      return false
    }
    if status != .authorized { status = .authorized }
    return true
  }

  func showBlockedScreenGuide() {
    guard !isRequesting else { return }
    requested = true
    if status != .blocked { status = .blocked }
    isRequesting = true
    defer { isRequesting = false }
    willRequest?()
    guide?([.screen])
  }

  // Present the selected inputs together. No permission is requested by this check.
  func reviewRecordingInputs(camera: Bool, microphone: Bool) -> Bool {
    guard let guide else { return true }
    let panes = PermissionPane.recording(camera: camera, microphone: microphone)
    guard panes.contains(where: { $0.media != nil && !mediaAllowed($0) }) else { return true }
    willRequest?()
    guide(panes)
    return false
  }

  // A response can authorize the next attempt, never the attempt that asked.
  func ensureMicrophone(
    status: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .audio),
    request: (@escaping @MainActor @Sendable () -> Void) -> Void = { finished in
      AVCaptureDevice.requestAccess(for: .audio) { _ in
        Task { @MainActor in finished() }
      }
    }
  ) throws -> Bool {
    try ensureMedia(status, request, denied: RecordingFailure.microphone)
  }

  func ensureCamera(
    status: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video),
    request: (@escaping @MainActor @Sendable () -> Void) -> Void = { finished in
      AVCaptureDevice.requestAccess(for: .video) { _ in
        Task { @MainActor in finished() }
      }
    }
  ) throws -> Bool {
    try ensureMedia(status, request, denied: CameraFailure.unavailable)
  }

  private func ensureMedia(
    _ status: AVAuthorizationStatus,
    _ request: (@escaping @MainActor @Sendable () -> Void) -> Void,
    denied: Error
  ) throws -> Bool {
    guard !isRequesting else { return false }
    switch status {
    case .authorized: return true
    case .notDetermined:
      isRequesting = true
      willRequest?()
      request { [weak self] in self?.isRequesting = false }
      return false
    default: throw denied
    }
  }

  @discardableResult
  func requestScrollingAccess(_ request: () -> Bool = CGRequestPostEventAccess) -> Bool {
    guard !isRequesting else { return false }
    if let guide {
      willRequest?()
      guide([.screen, .accessibility])
      return true
    }
    guard !requestedAccessibility else { return false }
    requestedAccessibility = true
    isRequesting = true
    defer { isRequesting = false }
    willRequest?()
    _ = request()
    return true
  }

  func openAccessibilityPreferences(open: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }) {
    if accessibilityAllowed() {
      open(PermissionPane.accessibility.url)
    } else {
      requestScrollingAccess()
    }
  }

  static func openSettings() {
    PermissionGuide.shared.open(.screen)
  }
}

extension AppController {
  func screenAccessLost() {
    screenPermission.showBlockedScreenGuide()
    if let menu = item.menu { updateAccessHint(in: menu) }
  }

  func presentPendingReview() -> Bool {
    // All capture entry points, including editor insertions, must respect an open review.
    if let review = windows.openWindows.first(where: { $0 is PrivateAreaWindow }) {
      windows.present(review)
      return true
    }
    return false
  }

  func ensureScreenAccess() -> Bool {
    guard !presentPendingReview() else { return false }
    let allowed = screenPermission.ensureAccess()
    if allowed { PermissionGuide.shared.dismiss() }
    if let menu = item.menu { updateAccessHint(in: menu) }
    return allowed
  }

  func refreshAccessHint(in menu: NSMenu) {
    if let entry = menu.items.first(where: { $0.action == #selector(openAccessibilitySettings) }),
      PermissionPane.accessibility.allowed
    {
      menu.removeItem(entry)
    }
    guard menu.items.contains(where: { $0.action == #selector(openScreenSettings) }) else { return }
    screenPermission.refresh()
    updateAccessHint(in: menu)
  }

  func updateAccessHint(in menu: NSMenu) {
    let action = #selector(openScreenSettings)
    let hint = menu.items.first { $0.action == action }
    if screenPermission.status != .blocked {
      guard let hint else { return }
      menu.removeItem(hint)
      item.button?.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Recorte")
      item.button?.toolTip = "Recorte"
    } else if hint == nil {
      let title = L("Enable screen recording for Recorte.")
      item.button?.image = NSImage(
        systemSymbolName: "exclamationmark.triangle", accessibilityDescription: title)
      item.button?.toolTip = title
      let entry = menu.insertItem(
        withTitle: title,
        action: action, keyEquivalent: "", at: 0)
      entry.image = NSImage(
        systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
      entry.target = self
    }
  }

  func guidePermission(_ panes: [PermissionPane]) {
    if panes.contains(.accessibility) { addAccessibilityHint() }
    PermissionGuide.shared.show(panes)
  }

  func addAccessibilityHint() {
    if let menu = item.menu,
      !menu.items.contains(where: { $0.action == #selector(openAccessibilitySettings) })
    {
      let entry = menu.insertItem(
        withTitle: L("Accessibility"),
        action: #selector(openAccessibilitySettings), keyEquivalent: "", at: 0)
      entry.image = NSImage(systemSymbolName: "accessibility", accessibilityDescription: nil)
      entry.target = self
    }
  }

  @objc private func openAccessibilitySettings() {
    screenPermission.requestScrollingAccess()
  }
  @objc private func openScreenSettings() { ScreenCapturePermission.openSettings() }
}
