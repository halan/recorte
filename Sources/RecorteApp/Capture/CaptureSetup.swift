import SwiftUI

/// A capture modifier shared by the menu, shortcuts and selectors.
struct CaptureTimer {
  static let enabledKey = "captureTimerEnabled"
  static let secondsKey = "captureTimerSeconds"
  static let range = 1...99
  static let initial = 5
  let enabled: Bool
  let seconds: Int
  var delay: Int { enabled ? seconds : 0 }

  init(_ defaults: UserDefaults = .standard) {
    enabled = defaults.bool(forKey: Self.enabledKey)
    let saved = defaults.object(forKey: Self.secondsKey) as? Int ?? Self.initial
    seconds = min(Self.range.upperBound, max(Self.range.lowerBound, saved))
  }

  static func toggle(_ defaults: UserDefaults = .standard) {
    defaults.set(!defaults.bool(forKey: enabledKey), forKey: enabledKey)
  }
}

struct CaptureTimerSettings: View {
  @AppStorage(CaptureTimer.enabledKey) private var enabled = false
  @AppStorage(CaptureTimer.secondsKey) private var seconds = CaptureTimer.initial
  var body: some View {
    Toggle(isOn: $enabled) {
      Label(L("Self-Timer"), systemImage: "timer")
    }
    Stepper(L("Delay · %ld s", seconds), value: $seconds, in: CaptureTimer.range)
  }
}
