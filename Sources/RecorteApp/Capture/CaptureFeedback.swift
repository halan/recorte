import AppKit

/// The sound belongs to the completed shot, including when several displays were captured.
struct CaptureFeedback {
  let flash: Bool
  let sound: Bool

  init(defaults: UserDefaults, reduceMotion: Bool, firstImage: Bool = true) {
    flash = defaults.bool(forKey: "captureFlash") && !reduceMotion
    sound = firstImage && defaults.bool(forKey: "sound")
  }
}

@MainActor final class Shutter {
  private var panels = [NSPanel]()
  private lazy var sound = NSSound(
    contentsOfFile:
      "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Grab.aif",
    byReference: true)

  func cancelFlash() {
    for panel in panels { panel.orderOut(nil) }
    panels.removeAll()
  }

  func play(in rect: CGRect?, firstImage: Bool = true) {
    let feedback = CaptureFeedback(
      defaults: .standard, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
      firstImage: firstImage)
    if feedback.sound {
      sound?.stop()
      sound?.play()
    }
    guard feedback.flash, let box = rect ?? NSScreen.main?.frame, !box.isEmpty else { return }
    let panel = NSPanel(
      contentRect: box, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.hidesOnDeactivate = false
    panel.ignoresMouseEvents = true
    panel.isOpaque = false
    panel.backgroundColor = .white
    panel.hasShadow = false
    panel.alphaValue = 0.23
    panel.level = .screenSaver
    panel.sharingType = .none
    panel.animationBehavior = .none
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panels.append(panel)
    panel.orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.14
      panel.animator().alphaValue = 0
    } completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        panel.orderOut(nil)
        self?.panels.removeAll { $0 === panel }
      }
    }
  }
}
