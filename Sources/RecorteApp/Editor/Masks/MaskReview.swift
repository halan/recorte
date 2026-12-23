import AppKit

extension Editor {
  /// A dotted suggestion is still visible in the rendered image. Pause an
  /// outgoing action until the user decides what to do with sensitive repeats.
  func holdForMatches(in crop: CGRect? = nil, resume: @escaping (Editor) -> Void) -> Bool {
    if let privacy = state.privacy, privacy.pending || privacy.scan.running {
      NSSound.beep()
      return true
    }
    let targets = canvas.pendingTargets(in: crop)
    guard !targets.isEmpty else { return false }
    guard attachedSheet == nil else { return true }
    let index = canvas.unreviewedSensitiveMask
    let kind = index.map { canvas.marks[$0].tool } ?? .blackout
    choose(kind)
    canvas.selectMasks(index.map { [$0] } ?? [])
    var regions = [CGRect]()
    for target in targets where !regions.contains(target.region) { regions.append(target.region) }
    canvas.masks.matches = regions
    canvas.publishMasks()
    canvas.revealNextMatch()
    let prompt = NSAlert()
    prompt.messageText = L("Matching text is still visible")
    prompt.informativeText = L(
      "The orange outlines are suggestions. Mask those matches or leave them visible in the result."
    )
    prompt.addButton(withTitle: L("Mask %ld more", canvas.masks.matches.count))
    prompt.addButton(withTitle: L("Keep visible"))
    prompt.addButton(withTitle: L("Cancel")).keyEquivalent = "\u{1B}"
    prompt.beginSheetModal(for: self) { [weak self] choice in
      guard let self else { return }
      switch choice {
      case .alertFirstButtonReturn:
        guard
          self.canvas.applyMasks(
            regions, kind: kind, additive: true,
            sensitive: true, trackTargets: false)
        else { return }
      case .alertSecondButtonReturn:
        if crop == nil {
          self.canvas.coverage.dismiss(Set(targets.map(\.id)))
          self.canvas.skipMatches()
        } else {
          self.canvas.clearSelection()
        }
      default:
        return
      }
      resume(self)
    }
    return true
  }
}
