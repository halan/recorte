import Foundation

/// Local grants expire after ten minutes and can only be redeemed once.
package enum CaptureToken {
  package static let lifetime: TimeInterval = 600

  package static func isValid(_ value: String) -> Bool {
    UUID(uuidString: value)?.uuidString == value
  }
}

package protocol CaptureTokenStore {
  func share(_ png: Data) throws -> String
  func consume(_ token: String) -> Data?
  func revoke(_ token: String)
  func clean()
}
