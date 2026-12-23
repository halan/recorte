#if DEBUG
  import AppKit
  import MacAdapters
  @testable import RecorteApp

  @MainActor
  func verifyTextHandoff() {
    let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/RecorteTextTest")
    guard FileManager.default.isExecutableFile(atPath: helper.path) else {
      logQA("Release MCP subprocess skipped without a packaged build")
      return
    }
    do {
      let store = FileCaptureStore()
      let png = contactCard().cgImage(forProposedRect: nil, context: nil, hints: nil)!.pngData()!
      let token = try store.share(png)
      defer { store.revoke(token) }
      let client = Process()
      client.executableURL = helper
      client.arguments = ["--mcp", "-storeNothing", "YES"]
      let input = Pipe(), output = Pipe()
      client.standardInput = input
      client.standardOutput = output
      let request = """
        {"id":1,"jsonrpc":"2.0","method":"tools/call","params":{"name":"read_capture_text","arguments":{"token":"\(token)"}}}
        """
      try client.run()
      try input.fileHandleForWriting.write(contentsOf: Data((request + "\n" + request + "\n").utf8))
      try input.fileHandleForWriting.close()
      let bytes = try output.fileHandleForReading.readToEnd() ?? Data()
      client.waitUntilExit()
      let lines = String(decoding: bytes, as: UTF8.self).split(separator: "\n")
      checkUI(client.terminationStatus == 0 && lines.count == 2, "MCP framing")
      checkUI(!lines[0].contains("expired"), "MCP subprocess could not find token")
      checkUI(!lines[0].contains("Recognition failed"), "MCP Vision failed")
      checkUI(
        lines[0].localizedCaseInsensitiveContains("workspace") && !lines[0].contains("image/png"),
        "OCR must return only recognized text")
      checkUI(lines[1].contains("expired") && store.consume(token) == nil)
      logQA("Release MCP text-only OCR and single-use enforcement OK")
    } catch { checkUI(false, "MCP subprocess failure") }
  }
#endif
