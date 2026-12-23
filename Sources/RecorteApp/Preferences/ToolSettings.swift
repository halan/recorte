import ImageEditing
import SwiftUI

struct EditorSettings: View {
  @AppStorage("defaultTool") var tool = "a"
  @AppStorage("shapeFill") var fill = ShapeFill.outline.rawValue
  @AppStorage("arrowStyle") var style = AnnotationStyle.standard.rawValue
  @AppStorage("doubleEndedArrow") var doubleEnded = false
  @AppStorage("objectSnap") var objectSnap = true
  @AppStorage("expandImageCanvas") var expandImages = true
  @AppStorage("invertArrows") var inverse = false
  @AppStorage("smoothStrokes") var smooth = false
  @AppStorage("arrowShadow") var shadow = true
  @AppStorage("editorFloating") var floating = false
  @AppStorage("showColorNames") var colorNames = false
  @AppStorage("editorPadding") var padding = 0.0
  var body: some View {
    Form {
      Section(L("Screenshot Editor")) {
        Picker(L("Default tool"), selection: $tool) {
          ForEach(AnnotationTool.openingTools, id: \.self) { tool in
            Text(tool.presentation.title).tag(tool.presentation.shortcut)
          }
        }
        Picker(L("Shape fill"), selection: $fill) {
          ForEach(ShapeFill.allCases, id: \.self) { style in
            Text(style.title).tag(style.rawValue)
          }
        }
        Picker(L("Arrow style"), selection: $style) {
          ForEach(AnnotationTool.arrow.options, id: \.label) { item in
            Text(item.label).tag(item.style.rawValue)
          }
        }
        Toggle(L("Double Arrow"), isOn: $doubleEnded)
        Toggle(L("Reverse direction"), isOn: $inverse)
        Toggle(L("Snap objects (G)"), isOn: $objectSnap)
        Toggle(L("Auto-expand canvas"), isOn: $expandImages)
        Toggle(L("Arrow shadow"), isOn: $shadow)
        Toggle(L("Smooth drawing"), isOn: $smooth)
        Toggle(L("Show color names"), isOn: $colorNames)
        Toggle(L("Always on top"), isOn: $floating)
        Slider(value: $padding, in: 0...25, step: 1) { Text(L("Padding") + " · \(Int(padding))%") }
        Button(L("Restore defaults")) {
          tool = "a"
          fill = ShapeFill.outline.rawValue
          style = AnnotationStyle.standard.rawValue
          inverse = false
          objectSnap = true
          expandImages = true
          doubleEnded = false
          shadow = true
          smooth = false
          floating = false
          colorNames = false
          padding = 0
        }
      }
    }.formStyle(.grouped)
  }
}

struct StudioSettings: View {
  @AppStorage("recordFolder") var folder = ""
  @AppStorage("studioMode") var studio = false
  @AppStorage("clicks") var clicks = true
  @AppStorage(RecordingTiming.stopKey) var seconds = 0
  @AppStorage("recordCountdown") var countdown = 0
  @AppStorage("rememberRecordingArea") var remember = false
  @AppStorage("studioFPS") var fps = 0
  @AppStorage("studioGIF") var gif = 15
  @AppStorage("studioWidth") var width = 0
  @AppStorage("studioMute") var mute = false
  var body: some View {
    Form {
      Section(L("Recording")) {
        ExportFolder(key: "recordFolder", placeholder: "~/Movies/Recorte")
        if !folder.isEmpty { Button(L("Restore defaults")) { folder = "" } }
        Toggle(L("Click zooms"), isOn: $studio)
        if studio {
          Text(
            L(
              "Click zooms are editable. Saved projects include click positions and times."
            )
          ).font(.caption)
        }
        Toggle(L("Show mouse clicks"), isOn: $clicks)
        Toggle(L("Remember recording area"), isOn: $remember).onChange(of: remember) { _, on in
          if !on { UserDefaults.standard.removeObject(forKey: "lastRecordingArea") }
        }
        Picker(L("Countdown"), selection: $countdown) {
          Text(L("None")).tag(0)
          ForEach([3, 5, 10], id: \.self) { Text(L("%ld seconds", $0)).tag($0) }
        }
        Picker(L("Stop after"), selection: $seconds) {
          Text(L("Stop manually")).tag(0)
          ForEach([5, 10, 15, 30, 60, 120, 300], id: \.self) { Text(verbatim: "\($0) s").tag($0) }
        }
      }
      Section(L("Export")) {
        Picker("MP4 · " + L("Frame rate"), selection: $fps) {
          Text(L("Original")).tag(0)
          ForEach([24, 30, 60], id: \.self) { Text(verbatim: "\($0) fps").tag($0) }
        }
        Picker("GIF · " + L("Frame rate"), selection: $gif) {
          ForEach([10, 15, 24], id: \.self) { Text(verbatim: "\($0) fps").tag($0) }
        }
        Picker(L("Width"), selection: $width) {
          Text(L("Original")).tag(0)
          ForEach([640, 960, 1280, 1920], id: \.self) { Text(verbatim: "\($0) px").tag($0) }
        }
        Toggle(L("Mute"), isOn: $mute)
        Button(L("Restore defaults")) {
          fps = 0
          gif = 15
          width = 0
          mute = false
        }
      }
    }.formStyle(.grouped)
  }
}

struct HandoffSettings: View {
  var path = Bundle.main.executableURL?.path ?? ""
  var configuredClients: [MCPConfiguration.Client]?
  @AppStorage("preferMCP") var mcp = false
  @AppStorage("handoffApp") var destination = ""
  @AppStorage("handoffPrompt") var prompt = ""
  var body: some View {
    Form {
      Section(L("Send to AI")) {
        Picker(L("Send as"), selection: $mcp) {
          Text(L("Image")).tag(false)
          Text(L("MCP token")).tag(true)
        }
        if mcp {
          TextField(L("Optional instruction"), text: $prompt)
          Text(
            L("Paste into a chat with Recorte MCP enabled. The token works once for 10 minutes.")
          ).foregroundStyle(.secondary)
        }
        Picker(L("App"), selection: $destination) {
          Text(L("Clipboard only")).tag("")
          let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != nil
              && $0.bundleIdentifier != Bundle.main.bundleIdentifier
          }
          ForEach(
            Set(apps.compactMap(\.bundleIdentifier)).union(destination.isEmpty ? [] : [destination])
              .sorted(), id: \.self
          ) { id in
            Text(apps.first { $0.bundleIdentifier == id }?.localizedName ?? id).tag(id)
          }
        }
      }
      MCPStatus(configuredClients: configuredClients)
      Section("MCP") {
        Text(verbatim: "\"\(path)\" --mcp").font(.system(.callout, design: .monospaced))
          .textSelection(.enabled)
        Button(L("Copy")) {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString("\"\(path)\" --mcp", forType: .string)
        }
      }
    }.formStyle(.grouped)
  }
}
