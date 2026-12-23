import Foundation

package struct MCPInvocation: Codable, Equatable {
  package let tool: String
  package let client: String?
  package let model: String?
  package let timestamp: Date

  package init(tool: String, client: String?, model: String?, timestamp: Date = Date()) {
    self.tool = tool
    self.client = Self.label(client)
    self.model = Self.label(model)
    self.timestamp = timestamp
  }

  private static func label(_ value: String?) -> String? {
    guard let value, !value.isEmpty, value.utf8.count <= 80,
      !CaptureToken.isValid(value),
      value.allSatisfy({ $0.isLetter || $0.isNumber || " -_./:".contains($0) })
    else { return nil }
    return value
  }
}

/// Shared by the menu app and its stdio process. Never store request bodies,
/// arguments, tokens, recognized text or server responses.
package struct MCPActivity {
  private let defaults: UserDefaults
  private let key = "recentMCPCalls"
  package init(defaults: UserDefaults = .standard) { self.defaults = defaults }
  package var enabled: Bool {
    !defaults.bool(forKey: "storeNothing") && !defaults.bool(forKey: "omitMCPActivity")
  }
  package var latest: [MCPInvocation] {
    guard enabled, let data = defaults.data(forKey: key),
      let rows = try? JSONDecoder().decode([MCPInvocation].self, from: data)
    else { return [] }
    return Array(rows.prefix(5))
  }
  package func record(_ row: MCPInvocation) {
    guard enabled, ["read_capture", "read_capture_text"].contains(row.tool) else { return }
    let rows = [row] + latest.prefix(4)
    defaults.set(try? JSONEncoder().encode(rows), forKey: key)
  }
  package func clear() { defaults.removeObject(forKey: key) }
}
