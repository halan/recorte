import Capture
import Foundation
import MacAdapters
import Testing
@testable import RecorteApp

@Test func collectionGroupsEvaluateEachCaptureOnce() {
  var history = CaptureHistory()
  for n in 0..<100 { history.record(Data([UInt8(n)]), capacity: 100) }
  var calls = 0
  let sections = CollectionSections(history.shots) { shot in
    calls += 1
    return String(shot.data[0] % 3)
  }
  #expect(calls == 100)
  #expect(sections.order == ["0", "2", "1"])
  #expect(sections.shots["0"]?.first?.data == Data([99]))
}

@Test func browserAddressRequiresOptInAndActiveMetadata() throws {
  let id = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: id))
  defer { defaults.removePersistentDomain(forName: id) }
  #expect(!CollectionPolicy(defaults).address)
  defaults.set(true, forKey: "saveBrowserAddress")
  #expect(CollectionPolicy(defaults).address)
  for key in ["storeNothing", "omitMetadata", "history"] {
    defaults.set(key != "history", forKey: key)
    #expect(!CollectionPolicy(defaults).address)
    defaults.removeObject(forKey: key)
  }
}

@Test @MainActor func captureDetailsReadOnlyAvailableMetadata() {
  let text = String(repeating: "Résumé • notas de campo\n", count: 400)
  var entry = CaptureDetails(address: "https://example.org/notes", text: text)
  let ocr = CaptureInfo.Field.text
  let link = CaptureInfo.Field.address
  #expect(ocr.value(in: entry) == text)
  #expect(link.value(in: entry) == entry.address)
  entry.text = nil
  #expect(ocr.value(in: entry) == nil)
  #expect(link.value(in: entry) == entry.address)
  for field in CaptureInfo.Field.allCases {
    #expect(field.value(in: nil) == nil)
    #expect(field.value(in: CaptureDetails(address: "", text: "")) == nil)
    #expect(field.value(in: CaptureDetails(pending: true)) == nil)
    #expect(field.value(in: CaptureDetails(failed: true)) == nil)
  }
}
