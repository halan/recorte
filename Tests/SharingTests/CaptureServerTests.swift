import Foundation
import Sharing
import Testing

private final class InMemoryTokens: CaptureTokenStore {
  private var grants = [String: Data]()

  func share(_ png: Data) -> String {
    let token = UUID().uuidString
    grants[token] = png
    return token
  }

  func consume(_ token: String) -> Data? { grants.removeValue(forKey: token) }
  func revoke(_ token: String) { grants[token] = nil }
  func clean() { grants.removeAll() }
}

@Test func captureServerReadsOnlyTheChosenImageOnce() throws {
  let store = InMemoryTokens()
  let server = CaptureServer(store: store, version: "test")
  let png = Data([137, 80, 78, 71])
  let token = store.share(png)
  let request = Data(
    """
    {"jsonrpc":"2.0","method":"tools/call","params":{"name":"read_capture","arguments":{"token":"\(token)"}},"id":1}
    """.utf8)
  let first = try #require(server.response(to: request))
  let reply = try #require(JSONSerialization.jsonObject(with: first) as? [String: Any])
  let result = try #require(reply["result"] as? [String: Any])
  let content = try #require(result["content"] as? [[String: String]])
  #expect(
    content == [["type": "image", "mimeType": "image/png", "data": png.base64EncodedString()]])
  let repeated = try #require(server.response(to: request))
  #expect(String(decoding: repeated, as: UTF8.self).contains("isError"))
}

@Test func notificationsDoNotProduceProtocolOutput() {
  let server = CaptureServer(store: InMemoryTokens(), version: "test")
  let notification = Data(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#.utf8)
  #expect(server.response(to: notification) == nil)
  #expect(!CaptureToken.isValid("../capture"))
  #expect(CaptureToken.lifetime == 600)
}

@Test func modernRequestsDiscoverToolsAndKeepLegacyResponsesCompatible() throws {
  typealias Object = [String: Any]
  let store = InMemoryTokens()
  let server = CaptureServer(store: store, version: "test")
  let token = store.share(Data([1, 2, 3, 4]))
  func send(_ method: String, _ params: Object = [:], version: String? = "2026-07-28") throws
    -> Object
  {
    var payload = params
    if let version {
      payload["_meta"] =
        [
          "io.modelcontextprotocol/protocolVersion": version,
          "io.modelcontextprotocol/clientInfo": ["name": "local-test", "version": "1"],
          "io.modelcontextprotocol/clientCapabilities": Object(),
        ] as Object
    }
    let line = try JSONSerialization.data(
      withJSONObject: [
        "jsonrpc": "2.0", "method": method, "params": payload, "id": 7,
      ] as Object)
    let response = try #require(server.response(to: line))
    return try #require(JSONSerialization.jsonObject(with: response) as? Object)
  }
  let discovery = try #require(try send("server/discover")["result"] as? Object)
  #expect(discovery["resultType"] as? String == "complete")
  #expect((discovery["supportedVersions"] as? [String])?.contains("2026-07-28") == true)
  let metadata = try #require(discovery["_meta"] as? Object)
  #expect(
    (metadata["io.modelcontextprotocol/serverInfo"] as? Object)?["name"] as? String == "recorte")
  let list = try #require(try send("tools/list")["result"] as? Object)
  #expect(list["cacheScope"] as? String == "public")
  #expect((list["tools"] as? [Object])?.compactMap { $0["name"] as? String } == ["read_capture"])
  let call: Object = ["name": "read_capture", "arguments": ["token": token]]
  let error = try #require(try send("tools/call", call, version: "2099-01-01")["error"] as? Object)
  #expect(error["code"] as? Int == -32022)
  let success = try #require(try send("tools/call", call)["result"] as? Object)
  #expect(success["resultType"] as? String == "complete")
  #expect(success["cacheScope"] == nil && success["ttlMs"] == nil)
  #expect(success["isError"] as? Bool == false)
  let used = try #require(try send("tools/call", call)["result"] as? Object)
  #expect(used["isError"] as? Bool == true)
  let legacy = try #require(
    try send("initialize", ["protocolVersion": "2025-06-18"], version: nil)["result"] as? Object)
  #expect(legacy["protocolVersion"] as? String == "2025-06-18")
  #expect(legacy["resultType"] == nil)
}

@Test func localTextAndImageShareOneGrantAndKeepOnlyFiveMinimalRows() throws {
  let domain = "recorte.mcp." + UUID().uuidString
  let defaults = UserDefaults(suiteName: domain)!
  defer { defaults.removePersistentDomain(forName: domain) }
  let audit = MCPActivity(defaults: defaults)
  let store = InMemoryTokens()
  let server = CaptureServer(
    store: store, version: "test", recognize: { _ in "Sample text" },
    audit: audit.record)
  let token = store.share(Data([1]))
  func call(_ name: String, model: String? = nil) throws -> String {
    let request: [String: Any] = [
      "jsonrpc": "2.0", "method": "tools/call", "id": 1,
      "params": [
        "name": name, "arguments": ["token": token],
        "_meta": model.map { ["recorte.app/model": $0] } ?? [:],
      ] as [String: Any],
    ]
    return try String(
      decoding: #require(server.response(to: JSONSerialization.data(withJSONObject: request))), as: UTF8.self)
  }
  let output = try call("read_capture_text", model: "Example-1")
  #expect(output.contains("Sample text") && !output.contains("image/png"))
  #expect(audit.latest.first?.model == "Example-1")
  #expect(try call("read_capture").contains("expired"))
  #expect(audit.latest.first?.model == nil)
  for i in 1...7 { _ = try call("read_capture", model: "Test-\(i)") }
  #expect(audit.latest.compactMap(\.model) == ["Test-7", "Test-6", "Test-5", "Test-4", "Test-3"])
  #expect(!String(decoding: try JSONEncoder().encode(audit.latest), as: UTF8.self).contains(token))
  defaults.set(true, forKey: "storeNothing")
  audit.clear()
  _ = try call("read_capture")
  defaults.set(false, forKey: "storeNothing")
  #expect(audit.latest.isEmpty)
}
