import Foundation

package struct Shot: Identifiable {
  package let id = UUID()
  package let data: Data
  package let scale: CGFloat
  package let date = Date()
}

/// Retain the newest captures within both the configured count and the byte budget.
package struct CaptureHistory {
  private let byteLimit: Int
  private var size = 0
  package private(set) var shots = [Shot]()

  package init(byteLimit: Int = 100_000_000) {
    self.byteLimit = max(0, byteLimit)
  }

  package mutating func record(_ data: Data, capacity: Int, scale: CGFloat = 1) {
    guard data.count <= byteLimit else { return }
    shots.insert(Shot(data: data, scale: scale), at: 0)
    size += data.count
    trim(capacity)
  }

  package mutating func remove(_ id: UUID) {
    guard let index = shots.firstIndex(where: { $0.id == id }) else { return }
    size -= shots.remove(at: index).data.count
  }

  package mutating func trim(_ capacity: Int) {
    while shots.count > max(1, capacity) || size > byteLimit {
      size -= shots.removeLast().data.count
    }
  }
}
