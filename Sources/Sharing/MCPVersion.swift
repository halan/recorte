import Foundation

/// Older clients negotiate once. Newer clients describe their capabilities on each request.
enum MCPVersion {
  static let current = "2026-07-28"
  static let legacy = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
  static let supported = [current] + legacy
  static let protocolKey = "io.modelcontextprotocol/protocolVersion"
  static let serverKey = "io.modelcontextprotocol/serverInfo"

  static func hasClientContext(_ metadata: [String: Any]) -> Bool {
    guard let info = metadata["io.modelcontextprotocol/clientInfo"] as? [String: Any],
      info["name"] is String, info["version"] is String,
      metadata["io.modelcontextprotocol/clientCapabilities"] is [String: Any]
    else { return false }
    return true
  }
}
