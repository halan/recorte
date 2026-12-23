import AppKit
import MacAdapters
import ScreenCaptureKit
import SwiftUI
import Testing

@testable import RecorteApp

private let area = CGRect(x: -1300, y: -100, width: 314, height: 181)

@Test func savedStopAfterFromAnEarlierTakeDoesNotEndNewRecordings() throws {
  let id = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: id))
  defer { defaults.removePersistentDomain(forName: id) }
  defaults.set(5, forKey: "seconds")
  for mode in [RecordingMode.video, .studio, .gif] {
    let target = RecordingTarget(area, display: 1, window: nil, mode: mode, defaults: defaults)
    #expect(target.duration == 0)
  }
}

@Test func recordingScalesOnceAndTranslatesFromTheDisplayOrigin() throws {
  let target = RecordingTarget(area, display: 2, window: nil, mode: .video)
  let screen = CGRect(x: -1440, y: -200, width: 1440, height: 900)
  let rect = try target.localRect(in: screen)
  #expect(rect == CGRect(x: 140, y: 100, width: 314, height: 181))
  #expect(RecordingTarget.pixels(rect.size, scale: 2) == CGSize(width: 628, height: 362))
  #expect(RecordingTarget.pixels(rect.size, scale: 1) == CGSize(width: 314, height: 180))
  #expect(throws: RecordingFailure.self) {
    try target.localRect(in: CGRect(x: 0, y: 0, width: 1440, height: 900))
  }
}

@Test func recordingAudioIsOptInAndDisabledForGIFs() throws {
  let id = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: id))
  defer { defaults.removePersistentDomain(forName: id) }
  func target(_ mode: RecordingMode) -> RecordingTarget {
    RecordingTarget(area, display: 1, window: nil, mode: mode, defaults: defaults)
  }
  #expect(!target(.video).microphone && !target(.studio).audio)
  defaults.set(true, forKey: "mic")
  defaults.set(true, forKey: "recordAudio")
  #expect(target(.video).microphone && target(.studio).audio)
  #expect(!target(.gif).microphone && !target(.gif).audio)
  #expect(RecordingMode.shortcut(.option, studio: true) == .gif)
  #expect(RecordingMode.shortcut([], studio: true) == .studio)
  #expect(RecordingMode.shortcut([], studio: false) == .video)
}

@Test @MainActor func recordingDoesNotOverwriteAnotherFile() throws {
  let id = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: id))
  let fm = FileManager.default
  let folder = fm.temporaryDirectory.appendingPathComponent(id)
  defaults.set(folder.path, forKey: "recordFolder")
  defer {
    defaults.removePersistentDomain(forName: id)
    try? fm.removeItem(at: folder)
  }
  let actual = try RecordingSession.destination(defaults: defaults)
  let temp = actual.appendingPathComponent(".staging.mp4")
  try Data([1]).write(to: temp)
  let first = try RecordingFiles.saveUnique(temp, name: "Example")
  try Data([2]).write(to: temp)
  let second = try RecordingFiles.saveUnique(temp, name: "Example")
  #expect(first.lastPathComponent == "Example.mp4")
  #expect(second.lastPathComponent == "Example (2).mp4")
  #expect(try Data(contentsOf: first) == Data([1]))
  #expect(try Data(contentsOf: second) == Data([2]))
}

@Test @MainActor func nativeRecorderImplementsAllOptionalCallbacks() {
  if #available(macOS 15, *) {
    #expect(
      NativeRecordingSource.instancesRespond(
        to: #selector(SCRecordingOutputDelegate.recordingOutputDidStartRecording(_:))))
    #expect(
      NativeRecordingSource.instancesRespond(
        to: #selector(SCRecordingOutputDelegate.recordingOutputDidFinishRecording(_:))))
    #expect(
      NativeRecordingSource.instancesRespond(
        to: #selector(SCRecordingOutputDelegate.recordingOutput(_:didFailWithError:))))
  }
}

@Test func recordingOpeningUsesScreenPointsAndClipsAtDisplayBoundaries() {
  let left = CGRect(x: -1440, y: 282, width: 1440, height: 900)
  let right = CGRect(x: 0, y: 0, width: 1512, height: 982)
  let frame = RecordingGeometry.appKitFrame(area, mainTop: 982)
  #expect(
    RecordingGeometry.opening(frame, on: left) == CGRect(x: 140, y: 619, width: 314, height: 181))
  #expect(RecordingGeometry.opening(frame, on: right) == nil)
  #expect(RecordingGeometry.opening(right, on: right) == nil)
  let spanning = CGRect(x: -50.5, y: 400, width: 120, height: 60)
  #expect(
    RecordingGeometry.opening(spanning, on: left)
      == CGRect(x: 1389.5, y: 118, width: 50.5, height: 60))
  #expect(
    RecordingGeometry.opening(spanning, on: right) == CGRect(x: 0, y: 400, width: 69.5, height: 60))
}

@Test func cameraRequiresExplicitMovieSelection() {
  #expect(!RecordingTarget(area, display: 1, window: nil, mode: .video).camera)
  #expect(RecordingTarget(area, display: 1, window: nil, mode: .studio, camera: true).camera)
  #expect(!RecordingTarget(area, display: 1, window: 9, mode: .video, camera: true).camera)
  #expect(!RecordingTarget(area, display: 1, window: nil, mode: .gif, camera: true).camera)
}

@Test @MainActor func cameraConsentOnlyAuthorizesANewAttempt() throws {
  let gate = ScreenCapturePermission()
  var answer: (@MainActor @Sendable () -> Void)?
  let first = try gate.ensureCamera(status: .notDetermined) { answer = $0 }
  #expect(!first && gate.isRequesting)
  answer?()
  #expect(!gate.isRequesting)
  #expect(try gate.ensureCamera(status: .authorized))
  #expect(throws: CameraFailure.self) { try gate.ensureCamera(status: .denied) }
}

@Test func recordingPaletteOffersBothVideoModesWithoutChangingPreferences() {
  #expect(RecordingMode.shortcut(.shift, studio: false) == .studio)
  #expect(RecordingMode.shortcut(.shift, studio: true) == .video)
  #expect(RecordingMode.shortcut([.option, .shift], studio: true) == .gif)
}

@Test func recordingPaletteOnlyInsertsVideoIntoAnExistingProject() {
  for studio in [false, true] {
    for flags: NSEvent.ModifierFlags in [[], .option, .shift, [.option, .shift]] {
      #expect(RecordingMode.shortcut(flags, studio: studio, insertion: true) == .video)
    }
  }
}

@Test @MainActor func recordingPaletteFitsCompactAndFullWidthDisplays() {
  for width: CGFloat in [320, 408, 1440] {
    for insertion in [false, true] {
      let panel = RecordingOptions(
        width: "1920", height: "1080", limit: CGSize(width: 1920, height: 1080),
        insertion: insertion, availableWidth: width
      ) { _, _ in Issue.record("Layout must never start recording") }
      let size = NSHostingView(rootView: panel).fittingSize
      #expect(size.width <= width)
      #expect(size.height <= (insertion ? 170 : 205))
    }
  }
}

@Test @MainActor func recordingPaletteReviewsAreaBeforeLosingWindowIsolation() throws {
  let view = RegionView(frame: CGRect(x: 0, y: 0, width: 800, height: 620))
  view.box = CGRect(x: 120, y: 340, width: 314, height: 181)
  view.selectedRecordingWindow = 42
  var started: [RecordingMode] = []
  view.recordAction = { started.append($0) }
  view.review()
  let panel = try #require(view.subviews.last as? NSHostingView<RecordingOptions>)
  let size = CGSize(width: 400, height: 181)
  panel.rootView.apply(size, .studio)
  #expect(started.isEmpty)
  #expect(view.selectedRecordingWindow == nil && view.box.size == size)
  let area = try #require(view.subviews.last as? NSHostingView<RecordingOptions>)
  #expect(!area.rootView.isolated)
  area.rootView.apply(size, .studio)
  #expect(started == [.studio])
}
