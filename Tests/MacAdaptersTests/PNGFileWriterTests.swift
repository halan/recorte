import Foundation
import MacAdapters
import Testing

@Test func saveAvoidsClobbering() throws {
  let fm = FileManager.default
  let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: dir) }
  let first = try saveUniquePNG(Data([1]), folder: dir, name: "a/b")
  let second = try saveUniquePNG(Data([2]), folder: dir, name: "a/b")
  #expect(first.lastPathComponent == "a-b.png")
  #expect(second.lastPathComponent == "a-b (2).png")
  let bytes = try Data(contentsOf: first)
  #expect(bytes == Data([1]))
}
