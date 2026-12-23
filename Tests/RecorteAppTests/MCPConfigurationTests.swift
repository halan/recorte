import Foundation
import Testing
@testable import RecorteApp

@Test func mcpStatusRecognizesEnabledEntriesOnly() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  func write(_ text: String, _ name: String) throws {
    let url = root.appendingPathComponent(name)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
  }
  try write(
    """
    [mcp_servers.recorte]
    command = "/Applications/Recorte.app/Contents/MacOS/Recorte"
    args = ["--mcp"]
    """, ".codex/config.toml")
  try write(#"{"mcpServers":{"x":{"command":"Recorte","args":["--mcp"]}}}"#, ".cursor/mcp.json")
  try write(#"{"mcpServers":{"x":{"command":"Other","args":["--mcp"]}}}"#, ".claude.json")
  #expect(MCPConfiguration.inspect(home: root).map(\.name) == ["Codex", "Cursor"])
}

@Test func codexConfigurationUsesCompleteArgumentsWithinEnabledSections() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let dir = root.appendingPathComponent(".codex")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  for (args, expected) in [
    ("[\"--mcp-test\"]", false), ("[] # --mcp", false),
    ("[\n  '--mcp', # comment\n]", true), ("['--mcp']\nenabled = false", false),
    ("[]\n[other]\nargs = ['--mcp']", false),
  ] {
    let data = "[mcp_servers.shots]\ncommand = '/Example/Recorte'\nargs = " + args
    try Data(data.utf8).write(to: dir.appendingPathComponent("config.toml"))
    #expect(MCPConfiguration.inspect(home: root).map(\.name).contains("Codex") == expected)
  }
}

@Test func configuredPathAndExecutableAvailabilityAreIndependent() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let dir = root.appendingPathComponent(".codex")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  let binary = root.appendingPathComponent("Recorte")
  let data = "[mcp_servers.shots]\ncommand = '\(binary.path)'\nargs = ['--mcp']"
  try Data(data.utf8).write(to: dir.appendingPathComponent("config.toml"))
  #expect(MCPConfiguration.inspect(home: root).first?.executable == false)
  try Data().write(to: binary)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
  #expect(MCPConfiguration.inspect(home: root).first?.executable == true)
}
