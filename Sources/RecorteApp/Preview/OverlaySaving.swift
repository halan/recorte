import MacAdapters
import SwiftUI
import UniformTypeIdentifiers

extension AppController {
  func closeOverlay(_ panel: OverlayPanel, animated: Bool = false) {
    if panel.tucked { restorePreviews(on: panel.screen) }
    if hoveredPreview === panel { hoveredPreview = nil }
    panel.finishFlight()
    panel.slideTimer?.invalidate()
    panel.expiryTimer?.invalidate()
    previews.removeAll { $0 === panel }
    panel.close()
    arrangePreviews(animated: animated)
  }
  func expirePreview(_ panel: OverlayPanel) {
    guard !panel.pinned, !panel.queued, !panel.saveFailed, !panel.automaticSavePending else { return }
    if !panel.savedAutomatically && UserDefaults.standard.bool(forKey: "saveBeforeClose") {
      saveOverlays([panel], automatic: true)
    } else {
      closeOverlay(panel)
    }
  }

  func saveOverlays(
    _ panels: [OverlayPanel], batch: Bool = false, option: Bool = false, automatic: Bool = false
  ) {
    guard !panels.isEmpty else {
      NSSound.beep()
      return
    }
    let defaults = UserDefaults.standard
    let path = defaults.string(forKey: "exportFolder") ?? ""
    let direct =
      automatic || (!batch && !path.isEmpty && (defaults.bool(forKey: "quickSave") != option))
    let format = ScreenshotExport()
    let destination: URL
    let prefix = baseName()
    if direct {
      guard !path.isEmpty else {
        for panel in panels { panel.saveFailed = true }
        NSApp.presentError(CocoaError(.fileNoSuchFile))
        return
      }
      destination = URL(fileURLWithPath: path, isDirectory: true)
    } else {
      NSApp.activate(ignoringOtherApps: true)
      if batch {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.canCreateDirectories = true
        guard picker.runModal() == .OK, let url = picker.url else { return }
        destination = url
      } else {
        let picker = NSSavePanel()
        picker.allowedContentTypes = [format.type]
        picker.nameFieldStringValue = prefix + "." + format.fileExtension
        if !path.isEmpty { picker.directoryURL = URL(fileURLWithPath: path, isDirectory: true) }
        guard picker.runModal() == .OK, let url = picker.url else { return }
        destination = url
      }
    }
    for (i, panel) in panels.enumerated() {
      do {
        if let recording = panel.recordingURL {
          // Recordings already exist on disk. A batch export copies the actual movie.
          let url = destination.appendingPathComponent(recording.lastPathComponent)
          if url.standardizedFileURL != recording.standardizedFileURL {
            try FileManager.default.copyItem(at: recording, to: url)
          }
          closeOverlay(panel)
          continue
        }
        guard let cg = panel.shot.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
          throw CocoaError(.fileWriteUnknown)
        }
        if batch || direct {
          try format.save(
            cg, scale: panel.captureScale, folder: destination,
            name: batch ? "\(prefix) - \(i+1)" : prefix)
        } else {
          try format.encode(cg, scale: panel.captureScale).write(to: destination, options: .atomic)
        }
        if !panel.pinned { closeOverlay(panel) }
      } catch {
        panel.saveFailed = true
        NSApp.presentError(error)
        return
      }
    }
  }
}
