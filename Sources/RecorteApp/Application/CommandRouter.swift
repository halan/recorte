import AppKit
import Capture

extension AppController {
  func perform(_ command: AppCommand) {
    GuidedTour.shared.dismiss()
    if command == .timer {
      CaptureTimer.toggle()
      refreshTimerItem()
      return
    }
    guard !busy else {
      NSSound.beep()
      return
    }
    // Preview commands and stop/quit must work even during an active selection.
    switch command {
    case .record where recorder != nil:
      stopRecording()
      return
    case .togglePins:
      togglePinnedWindows()
      return
    case .undoDismissal:
      undoDismissal()
      return
    case .restorePreviews:
      for screen in NSScreen.screens
      where previews.contains(where: { $0.hiddenByUser && $0.stackScreen == screen }) {
        restorePreviews(on: screen)
      }
      return
    case .saveOverlays:
      saveOverlays(previews.filter { !$0.pinned }, batch: true)
      return
    case .dismissOverlays:
      confirmDismissal()
      return
    case .restoreLast, .pinLast:
      guard let image = library.shots.first.flatMap({ library.image($0) }) else {
        NSSound.beep()
        return
      }
      preview(image, pinned: command == .pinLast)
      return
    case .quit:
      NSApp.terminate(nil)
      return
    default: break
    }

    shutter.cancelFlash()
    // Review windows can be restored explicitly from the Dock.
    guard scroll == nil, !screenPermission.isRequesting else { return }
    if let picker, picker.ruler {
      if command == .ruler {
        picker.toggleRulerBackground()
        return
      }
      if picker.inBackground { picker.windows.first?.dismiss?() }
    }
    guard picker == nil else { return }
    if command != .launcher { panel?.orderOut(nil) }

    switch command {
    case .area, .allInOne, .text: chooseArea(command)
    case .privateArea: choosePrivateArea()
    case .annotateArea: chooseArea(.area, action: .annotate)
    case .copyFullscreen: captureDisplay(.fullscreen, action: .copy)
    case .copyArea: chooseArea(.area, action: .copy)
    case .saveArea: chooseArea(.area, action: .save)
    case .pinArea: chooseArea(.area, action: .pin)
    case .previous:
      guard let lastRect else {
        chooseArea(.area)
        return
      }
      captureLive(.region(lastRect))
    case .fullscreen, .allDisplays, .window, .launcher: captureDisplay(command)
    case .ruler: startRuler()
    case .timer: break
    case .setup: chooseArea(.allInOne)
    case .open: openFiles()
    case .batch: batchEdit()
    case .livePin, .workflow: watchRegion(workflow: command == .workflow)
    case .desktopIcons: toggleDesktop()
    case .tour: GuidedTour.shared.replay()
    case .about: aboutApp()
    case .pinFile: pinFile()
    case .record: showRecordingOptions()
    case .videoStudio: openVideo()
    case .history:
      if let existing = collectionWindow, windows.openWindows.contains(existing) {
        windows.present(existing)
        return
      }
      let gallery = Gallery(
        library: library, edit: { [weak self] in self?.show($0) },
        overlay: { [weak self] in self?.preview($0) },
        pin: { [weak self] in self?.preview($0, pinned: true) })
      let window = host(gallery, L("Collection"))
      window.styleMask.insert(.resizable)
      window.contentMinSize = CGSize(width: 760, height: 440)
      window.setContentSize(CGSize(width: 934, height: 620))
      window.center()
      collectionWindow = presentWindow(window)
    case .clipboard:
      guard let image = NSImage(pasteboard: .general) else {
        info(L("Copy an image before pasting."))
        return
      }
      show(image)
    case .combine: combine()
    case .preferences:
      let settings = Preferences(
        library: library, privacyRules: privacyRules, screenPermission: screenPermission,
        restoreLast: { [weak self] in self?.perform(.restoreLast) },
        arrangePreviews: { [weak self] in self?.arrangePreviews() })
      presentWindow(host(settings, L("Recorte Settings")))
    case .colorPicker: sampleColor()
    case .repeatLast: perform(lastMode)
    case .scrolling: startScrolling()
    case .togglePins, .undoDismissal, .restorePreviews, .saveOverlays, .dismissOverlays, .restoreLast,
      .pinLast, .quit:
      break
    }
  }

  private func togglePinnedWindows() {
    let pins = previews.filter(\.pinned)
    let hide = pins.contains { $0.isVisible }
    for window in pins {
      if hide { window.orderOut(nil) } else { window.orderFrontRegardless() }
    }
  }

  private func confirmDismissal() {
    let items = previews.filter { !$0.pinned }
    guard !items.isEmpty else { return }
    let alert = NSAlert()
    alert.messageText = L("Close all unpinned previews?")
    alert.addButton(withTitle: L("Close"))
    alert.addButton(withTitle: L("Cancel"))
    if alert.runModal() == .alertFirstButtonReturn { items.forEach { closeOverlay($0) } }
  }
}
