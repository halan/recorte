import Foundation
import MacAdapters
import Sharing
import Testing

@Test func handoffLifecycle() throws {
  let store = FileCaptureStore(
    directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
  defer { try? FileManager.default.removeItem(at: store.directory) }
  let payload = Data([1, 2, 3])
  let token = try store.share(payload)
  #expect(store.consume("../" + token) == nil)
  #expect(store.consume(token) == payload)
  #expect(store.consume(token) == nil)
  let revoked = try store.share(payload)
  store.revoke(revoked)
  #expect(store.consume(revoked) == nil)
  let stale = try store.share(payload)
  try FileManager.default.setAttributes(
    [.modificationDate: Date(timeIntervalSinceNow: -601)],
    ofItemAtPath: store.directory.appendingPathComponent(stale).path)
  #expect(store.consume(stale) == nil)
}

@Test func abandonedClaimsExpireWithoutTouchingCurrentReadsOrUnrelatedFiles() throws {
  let fm = FileManager.default
  let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? fm.removeItem(at: dir) }
  try fm.createDirectory(at: dir, withIntermediateDirectories: true)
  let expired = dir.appendingPathComponent("." + UUID().uuidString)
  let active = dir.appendingPathComponent("." + UUID().uuidString)
  let other = dir.appendingPathComponent(".unrelated")
  for file in [expired, active, other] {
    try Data([42]).write(to: file)
    let age: TimeInterval = file == active ? 605 : 7200
    try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: file.path)
  }
  FileCaptureStore(directory: dir).clean()
  #expect(!fm.fileExists(atPath: expired.path))
  #expect(fm.fileExists(atPath: active.path))
  #expect(fm.fileExists(atPath: other.path))
}
