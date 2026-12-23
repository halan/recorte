import MacAdapters
import Sharing
import SwiftUI

enum MCPConfiguration {
  struct Client {
    let name: String
    let executable: Bool
  }

  static func inspect(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [Client] {
    let files = [
      ("Codex", ".codex/config.toml"),
      ("Claude Desktop", "Library/Application Support/Claude/claude_desktop_config.json"),
      ("Claude Code", ".claude.json"), ("Cursor", ".cursor/mcp.json"),
      ("VS Code", "Library/Application Support/Code/User/mcp.json"),
      ("Windsurf", ".codeium/windsurf/mcp_config.json"), ("Gemini CLI", ".gemini/settings.json"),
    ]
    func entry(_ name: String, commands: [String]) -> Client? {
      guard !commands.isEmpty else { return nil }
      let verified = commands.contains { path in
        guard path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path),
          let info = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isRegularFileKey])
        else { return false }
        return info.isRegularFile == true
      }
      return Client(name: name, executable: verified)
    }

    return files.compactMap { name, file in
      let url = home.appendingPathComponent(file)
      guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 2_000_000,
        let data = try? Data(contentsOf: url)
      else { return nil }
      if url.pathExtension == "toml" {
        let contents = String(decoding: data, as: UTF8.self)
        return entry(name, commands: CodexServerConfiguration.commands(contents))
      }
      guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let servers = (json["mcpServers"] ?? json["servers"]) as? [String: [String: Any]]
      else { return nil }
      let commands = servers.values.compactMap { server -> String? in
        guard let command = server["command"] as? String,
          let args = server["args"] as? [String], server["disabled"] as? Bool != true,
          server["enabled"] as? Bool != false,
          URL(fileURLWithPath: command).lastPathComponent.lowercased() == "recorte",
          args.contains("--mcp")
        else { return nil }
        return command
      }
      return entry(name, commands: commands)
    }
  }
}

struct MCPStatus: View {
  var configuredClients: [MCPConfiguration.Client]?
  @State private var detected = [MCPConfiguration.Client]()
  private var clients: [MCPConfiguration.Client] { configuredClients ?? detected }
  @State private var rows = [MCPInvocation]()
  @AppStorage("omitMCPActivity") var omitActivity = false
  @AppStorage("storeNothing") var privateMode = false
  private let activity = MCPActivity()

  var body: some View {
    Section {
      HStack {
        Label(
          clients.isEmpty ? L("No configuration detected") : L("%ld detected", clients.count),
          systemImage: clients.isEmpty ? "questionmark.circle" : "doc.text.magnifyingglass"
        )
        .foregroundStyle(.secondary)
        Spacer()
        Button {
          refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }
        .help(L("Scan again")).accessibilityLabel(L("Scan again"))
      }
      ForEach(clients, id: \.name) { client in
        HStack {
          Text(verbatim: client.name)
          Spacer()
          Text(client.executable ? L("Executable found") : L("Executable unverified"))
            .foregroundStyle(client.executable ? Color.green : Color.secondary)
        }.font(.caption)
      }
      Toggle(
        L("Keep the last five calls"),
        isOn: Binding(
          get: { !omitActivity && !privateMode },
          set: { enabled in
            omitActivity = !enabled
            if !enabled { activity.clear(); rows = [] }
          })
      ).disabled(privateMode)
      if rows.isEmpty {
        Text(L("No recent calls")).foregroundStyle(.secondary)
      } else {
        ForEach(rows.indices, id: \.self) { i in
          let row = rows[i]
          VStack(alignment: .leading, spacing: 3) {
            HStack {
              Text(verbatim: row.tool).font(.system(.callout, design: .monospaced))
              Spacer()
              Text(row.timestamp.formatted(date: .numeric, time: .standard)).monospacedDigit()
            }
            Text(
              verbatim: (row.client ?? L("Unknown")) + "  ·  " + L("Model") + " — "
                + (row.model ?? L("Not reported"))
            ).font(.caption).foregroundStyle(.secondary)
          }
        }
        Button(L("Clear")) {
          activity.clear(); rows = []
        }
      }
    } header: {
      Text(L("MCP configuration"))
    }
    .onAppear { refresh() }
    .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
      if configuredClients == nil && rows != activity.latest { rows = activity.latest }
    }
  }
  private func refresh() {
    guard configuredClients == nil else { return }
    rows = activity.latest
    if Bundle.main.bundleIdentifier == "local.halan.Recorte.studio" {
      detected = MCPConfiguration.inspect()
    }
  }
}
