import Capture
import Foundation
import Testing

@Test func textCaptureSkipsClipboardAndAutomaticSaving() {
  let plan = CaptureDelivery(
    action: .standard, ocr: true, preview: true, autoSave: true, autoCopy: true)
  #expect(plan.destination == .text)
  #expect(!plan.saveAutomatically && !plan.copyToClipboard)
}

@Test func explicitDestinationOverridesPreviewPreferences() {
  let plan = CaptureDelivery(
    action: .pin, ocr: false, preview: false, autoSave: true, autoCopy: true)
  #expect(plan.destination == .pin)
  #expect(!plan.saveAutomatically && plan.copyToClipboard)
  let copy = CaptureDelivery(
    action: .copy, ocr: false, preview: true, autoSave: true, autoCopy: false)
  #expect(copy.destination == .clipboard && copy.copyToClipboard && !copy.saveAutomatically)
}

@Test func historyKeepsRecentShotsWithinBothLimits() throws {
  var history = CaptureHistory(byteLimit: 5)
  history.record(Data([1, 2, 3]), capacity: 2)
  history.record(Data([4, 5]), capacity: 2)
  history.record(Data([6]), capacity: 2)
  #expect(history.shots.map(\.data) == [Data([6]), Data([4, 5])])
  history.record(Data(count: 6), capacity: 2)
  #expect(history.shots.count == 2)
  let latest = try #require(history.shots.first?.id)
  history.remove(latest)
  history.record(Data(count: 3), capacity: 4)
  #expect(history.shots.count == 2)
  history.record(Data(count: 4), capacity: 4)
  #expect(history.shots.map(\.data) == [Data(count: 4)])
}

@Test func frozenCaptureExcludesLiveEffects() {
  for delay in [0, 1] {
    for allInOne in [false, true] {
      for pointer in [false, true] {
        for hideDesktop in [false, true] {
          let frozen = CaptureRequest.canUseSnapshot(
            allInOne: allInOne, delay: delay, showPointer: pointer, hideDesktop: hideDesktop)
          #expect(frozen == (allInOne && delay == 0 && !pointer && !hideDesktop))
        }
      }
    }
  }
}
