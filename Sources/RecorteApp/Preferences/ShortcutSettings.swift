import SwiftUI

struct ShortcutSettings: View {
  @ObservedObject var center = ShortcutCenter.shared
  @AppStorage("shortcutExceptionsPage") var apps = false
  @State private var query = ""
  @State private var recording: AppCommand?
  @State private var monitor: Any?
  @State private var error: String?
  @State private var reset = false
  private var entries: [MenuCommand] {
    ShortcutCenter.commands.filter {
      query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Picker(L("Shortcuts"), selection: $apps) {
        Text(L("Commands")).tag(false)
        Text(L("Disable in apps")).tag(true)
      }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.bottom, 10)
        .onChange(of: apps) { _, _ in
          stop()
          error = nil
        }
      if !apps {
        TextField(L("Search shortcuts"), text: $query).textFieldStyle(.roundedBorder).padding(
          .horizontal, 20)
      }
      if let error { Text(error).foregroundStyle(.red).padding(.horizontal, 20) }
      Form {
        if !apps {
          if query.isEmpty {
            Section {
              Toggle(
                L("Use macOS screenshot shortcuts"),
                isOn: Binding(
                  get: { center.useSystemKeys },
                  set: {
                    stop(); error = nil; center.setSystemKeys($0)
                  }
                ))
              Text(L("⇧⌘3 full screen · ⇧⌘4 area · ⇧⌘5 Capture Tools. Add ⌃ to 3 or 4 to copy."))
                .font(.caption).foregroundStyle(.secondary)
              if !center.blocked.isEmpty {
                let keys = center.blocked.compactMap { ScreenshotShortcuts.keys[$0]?.title }
                  .sorted().joined(separator: ", ")
                Text(L("In use: %@. Your previous shortcuts remain active.", keys))
                  .foregroundStyle(.orange)
                Text(
                  L(
                    "Free these shortcuts in Keyboard → Keyboard Shortcuts → Screenshots or quit the other capture app."
                  )
                )
                .font(.caption)
                HStack {
                  Button(L("Open Settings")) {
                    if let url = URL(
                      string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                    {
                      NSWorkspace.shared.open(url)
                    }
                  }
                  Button(L("Retry")) { center.refresh() }
                }
              }
            }
          }
          Section {
            ForEach(entries) { entry in
              HStack {
                Text(entry.title)
                Spacer()
                if center.unavailable.contains(entry.id) {
                  Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(
                    L("Shortcut unavailable"))
                }
                Button(
                  recording == entry.id
                    ? L("Press shortcut…") : center.assigned[entry.id]?.title ?? L("None")
                ) {
                  if recording == entry.id { stop() } else { begin(entry.id) }
                }.frame(minWidth: 88)
                Button {
                  stop()
                  error = center.change(entry.id, to: nil)
                } label: {
                  Image(systemName: "xmark.circle")
                }.help(L("Clear")).disabled(center.assigned[entry.id] == nil)
                Button {
                  stop()
                  error = center.change(entry.id, to: Shortcut.standard(entry.id))
                } label: {
                  Image(systemName: "arrow.counterclockwise")
                }.help(L("Reset"))
              }.disabled(
                center.useSystemKeys && center.blocked.isEmpty
                  && ScreenshotShortcuts.keys[entry.id] != nil)
            }
            Button(L("Restore defaults")) {
              stop()
              reset = true
            }
          } footer: {
            Text(L("Use ⌃, ⌥ or ⌘ with a letter or number. Esc cancels."))
          }
        } else {
          Section {
            ForEach(center.exceptions, id: \.self) { id in
              HStack {
                Text(
                  NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?
                    .deletingPathExtension().lastPathComponent ?? id)
                Spacer()
                Button {
                  center.exclude(id, false)
                } label: {
                  Image(systemName: "minus.circle")
                }.help(L("Remove"))
              }
            }
            Button(L("Add app…")) {
              stop()
              let panel = NSOpenPanel()
              panel.directoryURL = URL(fileURLWithPath: "/Applications")
              panel.allowedContentTypes = [.application]
              if panel.runModal() == .OK, let url = panel.url,
                let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier
              {
                center.exclude(id, true)
              }
            }
          }
        }
      }.formStyle(.grouped).id(apps)
    }
    .confirmationDialog(L("Restore defaults"), isPresented: $reset) {
      Button(L("Reset"), role: .destructive) {
        center.restore()
        error = nil
      }
    }
    .onDisappear { stop() }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
      stop()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
      stop()
    }
  }
  private func stop() {
    if let monitor {
      NSEvent.removeMonitor(monitor)
      self.monitor = nil
      center.refresh()
    }
    recording = nil
  }
  private func begin(_ id: AppCommand) {
    stop()
    recording = id
    error = nil
    center.refresh(recording: true)
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      if event.isARepeat { return nil }
      if event.keyCode == 53 {
        stop()
        return nil
      }
      guard let binding = Shortcut.recorded(event) else {
        NSSound.beep()
        return nil
      }
      stop()
      error = center.change(id, to: binding)
      return nil
    }
  }
}
