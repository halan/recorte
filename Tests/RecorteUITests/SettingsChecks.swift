#if DEBUG
  import AppKit
  import Capture
  @testable import RecorteApp

  @MainActor func verifySettings(_ controller: AppController) {
    let defaults = UserDefaults.standard
    let keys = [
      "captureSnap", "settingsPage", "captureSettingsPage", "rulerSettingsPage", "shortcutExceptionsPage",
      "rulerGuideSnap", "rulerAreaSnap", "rulerTolerance", "exportFolder", "quickSave",
      "rulerDarkPreview", RegionView.letterBoundsKey, "rulerContrast", "rulerCopy", "rulerRatio",
      "region", "lastRecordingArea", "rememberRecordingArea", "studioMode", "recordCountdown",
      "saveBeforeClose", "captureJPEG", "export1x", "scanPreview",
    ]
    let snapshot = keys.map { ($0, defaults.object(forKey: $0)) }
    defer { for (key, value) in snapshot { defaults.set(value, forKey: key) } }
    func document(
      _ page: SettingsPage, _ filename: String? = nil,
      permission: ScreenCapturePermission? = nil
    ) {
      defaults.set(page.rawValue, forKey: "settingsPage")
      let settings = host(
        Preferences(
          library: controller.library, privacyRules: controller.privacyRules,
          screenPermission: permission ?? controller.screenPermission, restoreLast: {},
          handoff: HandoffSettings(
            path: "/Applications/Recorte.app/Contents/MacOS/Recorte",
            configuredClients: [
              .init(name: "Codex", executable: true),
              .init(name: "Cursor", executable: false),
            ])),
        L("Recorte Settings"))
      settings.contentView?.layoutSubtreeIfNeeded()
      let name = filename ?? (page == .ruler ? "ruler-settings" : "settings-\(page)")
      documentWindow(settings, name)
      checkUI(
        FileManager.default.fileExists(atPath: dir.appendingPathComponent(name + ".png").path), name
      )
      settings.close()
    }
    defaults.set(true, forKey: "captureSnap")
    defaults.set(0, forKey: "rulerSettingsPage")
    defaults.set(0, forKey: "captureSettingsPage")
    defaults.set(false, forKey: "shortcutExceptionsPage")
    let denied = ScreenCapturePermission(preflight: { false })
    denied.accessibilityAllowed = { false }
    denied.refresh()
    checkUI(denied.status == .notRequested)
    document(.capture, "settings-request", permission: denied)
    checkUI(!denied.ensureAccess() && denied.status == .blocked)
    document(.capture, "settings-access", permission: denied)
    let originalProbe = controller.screenPermission.accessibilityAllowed
    defer { controller.screenPermission.accessibilityAllowed = originalProbe }
    controller.screenPermission.accessibilityAllowed = { false }
    controller.screenPermission.refresh()
    if FileManager.default.fileExists(atPath: dir.appendingPathComponent("access-only").path) {
      document(.capture)
      controller.screenPermission.accessibilityAllowed = { true }
      document(.capture, "settings-trusted")
      return
    }
    for page in SettingsPage.allCases { document(page) }
    defaults.set(false, forKey: RegionView.letterBoundsKey)
    defaults.set(true, forKey: "rulerDarkPreview")
    defaults.set(true, forKey: "rulerContrast")
    document(.ruler, "settings-contour")
    defaults.set(true, forKey: RegionView.letterBoundsKey)
    defaults.set(false, forKey: "rulerDarkPreview")
    defaults.set(false, forKey: "rulerContrast")
    defaults.set(RulerFormat.Copy.css.rawValue, forKey: "rulerCopy")
    defaults.set(true, forKey: "rulerRatio")
    defaults.set(1, forKey: "rulerSettingsPage")
    document(.ruler, "settings-units")
    defaults.set(2, forKey: "rulerSettingsPage")
    document(.ruler, "settings-colors")
    defaults.set(1, forKey: "captureSettingsPage")
    defaults.set(true, forKey: "captureJPEG")
    document(.capture, "settings-files")
    defaults.set(true, forKey: "shortcutExceptionsPage")
    document(.shortcuts, "settings-exceptions")
    defaults.set(true, forKey: "region")
    defaults.set(true, forKey: "rememberRecordingArea")
    defaults.set(true, forKey: "studioMode")
    defaults.set(3, forKey: "recordCountdown")
    defaults.set(
      NSStringFromRect(CGRect(x: 80, y: 90, width: 600, height: 320)), forKey: "lastRecordingArea")
    let options = host(
      RecordingOptions(width: "600", height: "320", limit: CGSize(width: 900, height: 600)) {
        _, _ in
        checkUI(false, "No recording during settings QA")
      }, L("Recording"))
    documentWindow(options, "settings-previous-area")
    options.close()
    let old = RegionView(frame: .zero)
    old.snapToAreas = false
    old.snapToGuides = false
    old.tolerance = .low
    let fresh = RegionView(frame: .zero)
    checkUI(!fresh.snapToAreas && !fresh.snapToGuides && fresh.tolerance == .low)
    let center = ShortcutCenter.shared
    let saved = center.assigned
    if let binding = saved[.area] {
      checkUI(center.change(.window, to: binding) != nil && center.assigned == saved)
    }
    let requested = center.useSystemKeys
    center.setSystemKeys(true)
    if center.blocked.isEmpty {
      checkUI(ScreenshotShortcuts.keys.allSatisfy { center.assigned[$0.key] == $0.value })
      checkUI(ScreenshotShortcuts.keys.keys.allSatisfy { controller.shortcuts.contains($0) })
      logQA("All five macOS bindings registered")
    } else {
      checkUI(center.assigned == saved, "Partial screenshot preset")
      logQA("Occupied screenshot shortcut, preserved the previous bindings")
    }
    center.setSystemKeys(requested)
    checkUI(center.assigned == saved, "Screenshot shortcuts did not restore")
    let folder = dir.appendingPathComponent(UUID().uuidString)
    let fm = FileManager.default
    try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: folder) }
    defaults.set(folder.path, forKey: "exportFolder")
    defaults.set(true, forKey: "saveBeforeClose")
    defaults.set(true, forKey: "captureJPEG")
    defaults.set(true, forKey: "export1x")
    defaults.set(false, forKey: "quickSave")
    defaults.set(false, forKey: "scanPreview")
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 40, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
    let image = NSImage(data: bitmap.representation(using: .png, properties: [:])!)!
    func preview() -> OverlayPanel { controller.makePreview(image, scale: 2)! }
    let first = preview()
    controller.saveOverlays([first], option: true)
    checkUI(!controller.previews.contains(first))
    let second = preview()
    second.automaticSavePending = true
    controller.expirePreview(second)
    checkUI(controller.previews.contains(second))
    second.automaticSavePending = false
    second.savedAutomatically = true
    controller.expirePreview(second)
    checkUI(!controller.previews.contains(second))
    let third = preview()
    third.saveFailed = true
    controller.expirePreview(third)
    checkUI(controller.previews.contains(third))
    third.saveFailed = false
    controller.expirePreview(third)
    let files = try! fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    checkUI(files.count == 2)
    for file in files {
      let output = NSBitmapImageRep(data: try! Data(contentsOf: file))
      checkUI(file.pathExtension == "jpg" && output?.pixelsWide == 50 && output?.pixelsHigh == 20)
    }
    logQA(
      "Settings pages, ruler persistence, shortcut collision, Option save and preview timeout OK")
  }
#endif
