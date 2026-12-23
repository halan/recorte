import AppKit
import Capture
import MacAdapters

@MainActor
final class AppController: NSObject, NSApplicationDelegate {
  let screenPermission: ScreenCapturePermission
  let screenshots: any ScreenCapturing
  let privacyRules: PrivacyRuleBook
  let shutter = Shutter()
  let windows = WindowCoordinator()
  let library = HistoryModel()
  weak var collectionWindow: NSWindow?
  lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var shortcuts = Set<AppCommand>()
  var panel: NSWindow?
  var previews = [OverlayPanel]()
  let dismissal = PreviewDismissal()
  var dismissedPreview: OverlayPanel? { dismissal.panel }
  weak var hoveredPreview: OverlayPanel?
  var desktop = [NSWindow]()
  lazy var sampler = NSColorSampler()

  var lastMode = AppCommand.area
  let captureWork: CaptureWork
  var busy: Bool { captureWork.phase != .idle }
  var lastRect: CGRect?
  var lastSelection: CGRect?
  var picker: AreaPicker?
  var scroll: ScrollSession?

  var recorder: RecordingSession?

  init(
    screenshots: any ScreenCapturing = SystemScreenCapture(),
    screenPermission: ScreenCapturePermission? = nil,
    captureWork: CaptureWork = CaptureWork(),
    privacyRules: PrivacyRuleBook = PrivacyRuleBook(repository: PreferencesRuleRepository())
  ) {
    self.screenPermission = screenPermission ?? ScreenCapturePermission()
    self.captureWork = captureWork
    self.screenshots = screenshots
    self.privacyRules = privacyRules
    super.init()
    if screenPermission == nil {
      self.screenPermission.guide = { [weak self] panes in self?.guidePermission(panes) }
    }
    self.screenPermission.willRequest = { [weak self] in
      PermissionGuide.shared.dismiss()
      GuidedTour.shared.dismiss()
      guard let self else { return }
      self.captureWork.cancel()
      self.windows.openWindows.first(where: { $0 is PrivateAreaWindow })?.close()
      self.picker?.windows.first?.dismiss?()
      self.scroll?.picker?.windows.first?.dismiss?()
      self.scroll?.close()
      if self.recorder?.phase == .preparing { self.recorder?.stop() }
    }
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if recorder != nil {
      info(L("Stop recording before quitting."))
      return .terminateCancel
    }
    return .terminateNow
  }

  func application(_ sender: NSApplication, open urls: [URL]) {
    for url in urls {
      if url.pathExtension.lowercased() == "recorteimage" { openImageProject(url); continue }
      if url.pathExtension.lowercased() == "recortevideo" {
        editVideo(url)
      }
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    guard !busy, !screenPermission.isRequesting, scroll?.picker == nil,
      picker == nil || picker?.inBackground == true
    else { return false }
    if windows.reopen() { return false }
    if let button = item.button, button.window != nil {
      button.performClick(nil)
    } else {
      presentPanel()
    }
    return false
  }

  func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    windows.dockMenu()
  }

  func show(_ image: NSImage) {
    presentWindow(Editor(image, router: self))
  }

  @discardableResult
  func presentWindow(_ window: NSWindow) -> NSWindow {
    windows.present(window)
    return window
  }
}
