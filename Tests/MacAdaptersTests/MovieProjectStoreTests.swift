import Foundation
import MacAdapters
import Testing
import VideoStudio

@Test func storePreservesTheOriginalAndReopensTheTimeline() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  let original = folder.appendingPathComponent("Demo.mov")
  try Data("movie".utf8).write(to: original)
  let document = folder.appendingPathComponent("Demo.recortevideo")
  var settings = RenderSettings(start: 1, end: 6)
  _ = settings.addZoom(at: 3)
  try MovieProjectStore.save(settings, source: original, to: document)
  let reopened = try MovieProjectStore.load(document)
  #expect(reopened.source == original)
  #expect(reopened.settings?.cues == settings.cues)
  #expect(throws: MovieProjectStore.Failure.self) {
    try MovieProjectStore.save(settings, source: original, to: original)
  }
  #expect(throws: MovieProjectStore.Failure.self) {
    try MovieProjectStore.save(
      settings, source: original, to: folder.appendingPathComponent("sub/Other.recortevideo"))
  }
  #expect(try Data(contentsOf: original) == Data("movie".utf8))
}
