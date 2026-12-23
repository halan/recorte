import AppKit

extension RegionView {
  /// Leave shortcuts to the active drag until its mouse-up.
  func handleRecordingKey(_ e: NSEvent) -> Bool {
    guard let recordAction, !dragging else { return false }
    if e.keyCode == 49 && !e.isARepeat {
      beginSelection?()
      let enable = !choosingWindow
      resetSelection()
      choosingWindow = enable
      if enable, let window {
        highlightWindow(at: convert(window.mouseLocationOutsideOfEventStream, from: nil))
      }
      return true
    }
    if e.charactersIgnoringModifiers?.lowercased() == "c", selectedRecordingWindow == nil,
      e.modifierFlags.intersection([.command, .control, .option]).isEmpty
    {
      if !e.isARepeat { setCamera(!cameraChoice.enabled) }
      return true
    }
    if e.charactersIgnoringModifiers?.lowercased() == "f" {
      beginSelection?()
      resetSelection(keepCamera: true)
      box = bounds
      review()
      return true
    }
    if reviewing && [36, 76].contains(e.keyCode) {
      recordAction(
        .shortcut(
          e.modifierFlags, studio: UserDefaults.standard.bool(forKey: "studioMode"),
          insertion: recordingInsertion))
      return true
    }
    return false
  }
}
