import Foundation

/// Read only direct server tables, string commands and argument arrays.
/// Unknown TOML syntax is not evidence of an active Recorte configuration.
package enum CodexServerConfiguration {
  package static func commands(_ text: String) -> [String] {
    var server = false
    var fields = [String: String]()
    var readingArguments = false

    var commands = [String]()
    func collect() {
      guard server, fields["enabled"] != "false", let command = fields["command"],
        let path = quoted(command), URL(fileURLWithPath: path).lastPathComponent.lowercased() == "recorte",
        let args = fields["args"], args.first == "[", args.last == "]"
      else { return }
      if args.dropFirst().dropLast().split(separator: ",").contains(where: {
        quoted(String($0).trimmingCharacters(in: .whitespaces)) == "--mcp"
      }) {
        commands.append(path)
      }
    }

    for raw in text.split(whereSeparator: \.isNewline) {
      let line = uncomment(raw).trimmingCharacters(in: .whitespaces)
      guard !line.isEmpty else { continue }
      if line.first == "[" {
        collect()
        fields.removeAll()
        server =
          line.range(
            of: #"^\[mcp_servers\.(?:[\w-]+|"[^"]+"|'[^']+')\]$"#,
            options: .regularExpression) != nil
        readingArguments = false
      } else if server && readingArguments {
        fields["args", default: ""] += line
        readingArguments = line.last != "]"
      } else if server, let equal = line.firstIndex(of: "=") {
        let key = line[..<equal].trimmingCharacters(in: .whitespaces)
        guard ["command", "args", "enabled"].contains(key) else { continue }
        let value = line[line.index(after: equal)...].trimmingCharacters(in: .whitespaces)
        fields[key] = value
        readingArguments = key == "args" && value.first == "[" && value.last != "]"
      }
    }
    collect()
    return commands
  }

  private static func quoted(_ value: String) -> String? {
    guard value.count >= 2, value.first == value.last,
      value.first == "'" || value.first == "\""
    else { return nil }
    return String(value.dropFirst().dropLast())
  }

  private static func uncomment(_ line: Substring) -> String {
    var quote: Character?
    var escaped = false
    for index in line.indices {
      let char = line[index]
      if escaped { escaped = false; continue }
      if quote == "\"" && char == "\\" { escaped = true; continue }
      if let current = quote {
        if char == current { quote = nil }
      } else if char == "#" {
        return String(line[..<index])
      } else if char == "'" || char == "\"" {
        quote = char
      }
    }
    return String(line)
  }
}
