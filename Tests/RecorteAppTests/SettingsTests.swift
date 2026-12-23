import AppKit
import Capture
import SwiftUI
import Testing

@testable import RecorteApp

@Test @MainActor func shortcutIdentityUsesThePhysicalKey() throws {
  let shortcut = try #require(Shortcut.standard(.area))
  #expect(shortcut.title == "⌃⌥4")
  #expect(shortcut.conflicts(with: Shortcut(key: shortcut.key, symbol: "$", flags: shortcut.flags)))
  #expect(
    !shortcut.conflicts(
      with: Shortcut(key: shortcut.key, symbol: "4", flags: NSEvent.ModifierFlags.command.rawValue))
  )
  let entries = ShortcutCenter.commands.map(\.id)
  #expect(entries.count == Set(entries).count)
  #expect(Set(shortcutsByCommand.keys).isSubset(of: Set(entries)))
}
@Test @MainActor func previousRecordingMustFitOneConnectedDisplay() {
  let screens = [
    CGRect(x: -800, y: -100, width: 800, height: 600), CGRect(x: 0, y: 0, width: 1440, height: 900),
  ]
  let area = CGRect(x: -780, y: -40, width: 720, height: 480)
  #expect(RecordingOptions.validArea(NSStringFromRect(area), screens: screens) == area)
  #expect(RecordingOptions.validArea(NSStringFromRect(area), screens: [screens[1]]) == nil)
  #expect(RecordingOptions.validArea(NSStringFromRect(.zero), screens: screens) == nil)
}
@Test @MainActor func rulerContrastAndColors() {
  let a = NSColor.black
  let b = NSColor.white
  #expect(RulerPreferences.contrast(a, b, on: .black) == b)
  #expect(RulerPreferences.contrast(a, b, on: .white) == a)
  let color = RulerPreferences.color(0x0b85ff)
  #expect(RulerPreferences.packed(Color(nsColor: color)) == 0x0b85ff)
}

@Test func screenshotPresetUsesPhysicalNumberKeysAndPreservesCustomBindings() {
  let keys = ScreenshotShortcuts.keys
  #expect(
    keys.mapValues(\.title) == [
      .fullscreen: "⇧⌘3", .area: "⇧⌘4", .allInOne: "⇧⌘5",
      .copyFullscreen: "⌃⇧⌘3", .copyArea: "⌃⇧⌘4",
    ])
  #expect(ScreenshotShortcuts.conflicts(in: [.area: keys[.fullscreen]!]).isEmpty)
  #expect(ScreenshotShortcuts.conflicts(in: [.window: keys[.area]!]) == [.area])
  #expect(Shortcut.standard(.area)?.title == "⌃⌥4")
}

@Test func shutterFeedbackIsIndependentAndPlaysOncePerCapture() {
  let suite = UUID().uuidString
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  for flash in [true, false] {
    for sound in [true, false] {
      defaults.set(flash, forKey: "captureFlash")
      defaults.set(sound, forKey: "sound")
      let shot = CaptureFeedback(defaults: defaults, reduceMotion: false)
      #expect(shot.sound == sound && shot.flash == flash)
      let other = CaptureFeedback(defaults: defaults, reduceMotion: false, firstImage: false)
      #expect(!other.sound && other.flash == flash)
      let reduced = CaptureFeedback(defaults: defaults, reduceMotion: true)
      #expect(!reduced.flash && reduced.sound == sound)
    }
  }
}

@Test func floatingRecorderStaysOutsideAndFallsBackOnlyWhenExcluded() throws {
  let display = CGRect(x: -1400, y: 100, width: 1400, height: 900)
  for area in [
    CGRect(x: -1400, y: 100, width: 300, height: 180),
    CGRect(x: -110, y: 850, width: 110, height: 150),
    CGRect(x: -700, y: 100, width: 200, height: 900),
  ] {
    let bar = try #require(RecordingBarLayout.frame(near: area, visible: display, allowInside: false))
    #expect(display.contains(bar) && !area.intersects(bar))
  }
  #expect(RecordingBarLayout.frame(near: display, visible: display, allowInside: false) == nil)
  let bar = try #require(RecordingBarLayout.frame(near: display, visible: display, allowInside: true))
  #expect(display.contains(bar))
}

@Test func timerKeepsItsDurationAndOverridesTheVideoDefaultOnlyWhileEnabled() {
  let suite = UUID().uuidString
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  func videoDelay() -> Int {
    RecordingTarget(.zero, display: 1, window: nil, mode: .video, defaults: defaults).countdown
  }
  defaults.set(3, forKey: "recordCountdown")
  #expect(CaptureTimer(defaults).delay == 0)
  #expect(videoDelay() == 3)
  CaptureTimer.toggle(defaults)
  #expect(CaptureTimer(defaults).delay == 5)
  for (value, expected) in [(-1, 1), (0, 1), (100, 99), (17, 17)] {
    defaults.set(value, forKey: CaptureTimer.secondsKey)
    #expect(CaptureTimer(defaults).delay == expected)
    #expect(videoDelay() == expected)
  }
  CaptureTimer.toggle(defaults)
  #expect(CaptureTimer(defaults).delay == 0)
  #expect(videoDelay() == 3)
  CaptureTimer.toggle(defaults)
  #expect(CaptureTimer(defaults).delay == 17)
  #expect(!AppCommand.timer.acceptsSelection)
}
