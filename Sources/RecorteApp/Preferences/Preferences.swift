import SwiftUI

enum SettingsPage: Int, CaseIterable, Identifiable {
  case general, shortcuts, capture, ruler, quick, editor, recording, privacy, ai, collection = 10
  var id: Int { rawValue }
  var item: (String, String, Color) {
    switch self {
    case .general: return (L("General"), "gearshape.fill", .gray)
    case .shortcuts: return (L("Shortcuts"), "command", .indigo)
    case .capture: return (L("Capture"), "camera.fill", .blue)
    case .ruler: return (L("Screen Ruler"), "ruler", .pink)
    case .quick: return (L("Previews"), PreviewStack.symbol, .teal)
    case .editor: return (L("Screenshot Editor"), "pencil.tip", .orange)
    case .recording: return (L("Video Editor"), "video.fill", .red)
    case .privacy: return (L("Privacy"), "shield.fill", .green)
    case .ai: return (L("AI / MCP"), "paperplane.fill", .purple)
    case .collection: return (L("Collection"), "rectangle.stack.fill", .indigo)
    }
  }
}

struct Preferences: View {
  let library: HistoryModel
  let privacyRules: PrivacyRuleBook
  let screenPermission: ScreenCapturePermission
  let restoreLast: () -> Void
  var arrangePreviews: () -> Void = {}
  var handoff = HandoffSettings()
  @AppStorage("settingsPage") var selected = SettingsPage.general.rawValue
  @AppStorage("scanPreview") var scanPreview = true
  var page: SettingsPage { SettingsPage(rawValue: selected) ?? .general }
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(
            width: 38, height: 38)
          VStack(alignment: .leading) {
            Text("Recorte").font(.headline)
            Text(
              verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            ).font(.caption).foregroundStyle(.secondary)
          }
        }.padding(.bottom, 14).padding(.leading, 7)
        ForEach(SettingsPage.allCases) { section in
          let (label, icon, color) = section.item
          Button {
            selected = section.rawValue
          } label: {
            HStack(spacing: 9) {
              Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(
                .white
              ).frame(width: 25, height: 25).background(
                color.gradient, in: RoundedRectangle(cornerRadius: 7))
              Text(verbatim: label).lineLimit(1).minimumScaleFactor(0.8)
              Spacer(minLength: 0)
            }.padding(.horizontal, 8).frame(height: 36).contentShape(Rectangle())
              .background(
                page == section ? Color.primary.opacity(0.1) : Color.clear,
                in: RoundedRectangle(cornerRadius: 9))
          }.buttonStyle(.plain).accessibilityAddTraits(page == section ? .isSelected : [])
        }
        Spacer(minLength: 0)
      }.padding(12).frame(width: 216).background(.regularMaterial)
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        Text(verbatim: page.item.0).font(.title2.bold()).padding(.leading, 21).padding(
          .vertical, 14)
        pageView.frame(maxWidth: .infinity, maxHeight: .infinity).id(page)
      }.background(Color(nsColor: .windowBackgroundColor))
    }.frame(
      width: min(810, (NSScreen.main?.visibleFrame.width ?? 830) - 20),
      height: min(654, max(510, (NSScreen.main?.visibleFrame.height ?? 710) - 60)))
  }

  @ViewBuilder private var pageView: some View {
    switch page {
    case .general: GeneralSettings()
    case .shortcuts: ShortcutSettings()
    case .capture: CaptureSettings(permission: screenPermission)
    case .ruler: RulerSettings()
    case .quick: QuickSettings(restoreLast: restoreLast, arrangePreviews: arrangePreviews)
    case .editor: EditorSettings()
    case .recording: StudioSettings()
    case .privacy:
      VStack(alignment: .leading, spacing: 0) {
        Toggle(L("Scan previews and editor images for sensitive data"), isOn: $scanPreview).padding(
          .horizontal, 20
        )
        .padding(.bottom, 12)
        RuleManager(book: privacyRules)
      }
    case .ai: handoff
    case .collection: CollectionSettings(library: library)
    }
  }
}

private struct GeneralSettings: View {
  @AppStorage("preview") var preview = true
  @AppStorage("alsoEdit") var edit = false
  @AppStorage("autoCopy") var copy = false
  @AppStorage("autoSave") var save = false
  @AppStorage("exportFolder") var folder = ""
  @AppStorage("studioMode") var studioMode = false
  @AppStorage("openStudio") var studio = true
  @AppStorage("showRecording") var reveal = false
  @AppStorage("copyRecording") var copyRecording = false
  var body: some View {
    Form {
      Section { LoginSetting() }
      Section(L("After capture")) {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
          GridRow {
            Text(L("Action")).gridColumnAlignment(.leading)
            Text(L("Screenshot")).gridColumnAlignment(.center)
            Text(L("Recording")).gridColumnAlignment(.center)
          }.font(.subheadline.bold()).foregroundStyle(.secondary)
          row(L("Show floating preview"), $preview, nil)
          row(L("Copy automatically"), $copy, $copyRecording)
          row(L("Automatically save"), $save, nil, locked: folder.isEmpty)
          row(
            L("Open in the editor"), Binding(get: { edit || !preview }, set: { edit = $0 }), nil,
            locked: !preview)
          row(
            L("Video Editor"), nil, Binding(get: { studioMode || studio }, set: { studio = $0 }),
            locked: studioMode)
          if studioMode {
            Text(L("Click zooms open the video editor automatically.")).font(.caption)
              .foregroundStyle(
                .secondary
              ).gridCellColumns(3)
          }
          row(L("Show in Finder"), nil, $reveal)
        }.toggleStyle(.checkbox).frame(maxWidth: .infinity)
        Text(L("Choose the recording folder in Video Editor. Copying a recording copies the file."))
          .font(.caption).foregroundStyle(.secondary)
      }
      Section(L("Files")) {
        ExportFolder()
        if folder.isEmpty {
          Text(L("Choose a folder to enable automatic saving.")).font(.caption).foregroundStyle(
            .secondary)
        }
      }
    }.formStyle(.grouped)
  }
  private func row(
    _ label: String, _ image: Binding<Bool>?, _ video: Binding<Bool>?, locked: Bool = false
  ) -> some View {
    GridRow {
      Text(verbatim: label).frame(maxWidth: .infinity, alignment: .leading)
      if let image {
        Toggle(label, isOn: image).labelsHidden().disabled(locked).accessibilityLabel(
          L("Screenshot") + " · " + label)
      } else {
        Text("—").foregroundStyle(.tertiary)
      }
      if let video {
        Toggle(label, isOn: video).labelsHidden().disabled(locked).accessibilityLabel(
          L("Recording") + " · " + label)
      } else {
        Text("—").foregroundStyle(.tertiary)
      }
    }
  }
}

struct ExportFolder: View {
  @AppStorage var folder: String
  let placeholder: String
  init(key: String = "exportFolder", placeholder: String = L("No folder selected")) {
    _folder = AppStorage(wrappedValue: "", key)
    self.placeholder = placeholder
  }
  var body: some View {
    HStack {
      Button(L("Choose folder…")) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { folder = url.path }
      }
      Text(folder.isEmpty ? placeholder : folder).lineLimit(1).truncationMode(.middle)
        .help(folder)
    }
  }
}

private struct ScreenAccessSettings: View {
  @ObservedObject var permission: ScreenCapturePermission
  @State private var copied = false
  @State private var trusted = false

  var body: some View {
    Section {
      switch permission.status {
      case .notRequested:
        Button(L("Enable screen recording for Recorte.")) {
          _ = permission.ensureAccess()
        }
      case .authorized:
        HStack {
          Label(L("Screen recording allowed"), systemImage: "checkmark.circle.fill")
            .foregroundStyle(.green)
          Spacer()
          Button(L("Open Settings")) { ScreenCapturePermission.openSettings() }
        }
      case .blocked:
        Label(L("Screen Recording permission is required."), systemImage: "exclamationmark.triangle")
        Text(L("If Recorte is missing, click + in System Settings, press ⇧⌘G and paste the copied app path."))
          .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        HStack {
          Button(L("Open Settings")) { ScreenCapturePermission.openSettings() }
          Button(copied ? L("Copied") : L("Copy app path")) {
            NSPasteboard.general.clearContents()
            copied = NSPasteboard.general.setString(Bundle.main.bundleURL.path, forType: .string)
          }
          Button(L("Show in Finder")) {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
          }
        }.controlSize(.small)
      }
      HStack {
        VStack(alignment: .leading, spacing: 3) {
          Label(L("Accessibility"), systemImage: "accessibility")
          Text(PermissionPane.accessibility.reason).font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        if trusted {
          Label(L("Allowed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        }
        Button(trusted ? L("Open Settings") : L("Allow")) {
          permission.openAccessibilityPreferences()
        }.accessibilityHint(Text(PermissionPane.accessibility.reason))
      }
    }
    .onAppear { refresh() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      refresh()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
      trusted = permission.accessibilityAllowed()
    }
  }

  private func refresh() {
    permission.refresh()
    trusted = permission.accessibilityAllowed()
  }
}

private struct CaptureSettings: View {
  let permission: ScreenCapturePermission
  @AppStorage("captureSettingsPage") var capturePage = 0
  @AppStorage("display") var display = 1
  @AppStorage("guides") var guides = true
  @AppStorage("captureSnap") var snap = true
  @AppStorage("scrollSnap") var scrollSnap = true
  @AppStorage("magnifier") var magnifier = false
  @AppStorage("hideIconsOnCapture") var hide = false
  @AppStorage("pointer") var pointer = false
  @AppStorage("flat") var flat = false
  @AppStorage("sound") var sound = true
  @AppStorage("captureFlash") var flash = true
  @AppStorage("prefix") var prefix = "Recorte"
  @AppStorage("quality") var quality = 0.9
  @AppStorage("captureJPEG") var jpeg = false
  @AppStorage("exportSRGB") var srgb = false
  @AppStorage("export1x") var one = false
  @AppStorage("freezeArea") var freeze = false
  var body: some View {
    VStack(spacing: 0) {
      Picker(L("Capture"), selection: $capturePage) {
        Text(L("Capture")).tag(0)
        Text(L("Files")).tag(1)
      }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20)
      Form {
        if capturePage == 1 {
          Section {
            TextField(L("Filename prefix"), text: $prefix)
            Picker(L("File format"), selection: $jpeg) {
              Text("PNG").tag(false)
              Text("JPEG").tag(true)
            }
            if jpeg {
              Slider(value: $quality, in: 0.2...1, step: 0.05) {
                Text(L("JPEG quality · %ld%%", Int((quality * 100).rounded())))
              }
            }
            Toggle(L("Convert to sRGB"), isOn: $srgb)
            Toggle(L("Scale Retina screenshots to 1×"), isOn: $one)
            Text(
              L(
                "Applies to automatic saves and previews. Clipboard images keep their original resolution."
              )
            ).font(.caption).foregroundStyle(.secondary)
          }
        } else {
          ScreenAccessSettings(permission: permission)
          Section {
            Picker(L("Full-screen display"), selection: $display) {
              ForEach(1...max(1, NSScreen.screens.count), id: \.self) { i in
                Text(i == 1 ? L("Main display") : L("Display %ld", i)).tag(i)
              }
            }
            CaptureTimerSettings()
            Toggle(L("Selection guides"), isOn: $guides)
            Toggle(L("Snap to edges (G)"), isOn: $snap)
            Toggle(L("Snap while scrolling"), isOn: $scrollSnap)
            Toggle(L("Magnify while selecting"), isOn: $magnifier)
            Toggle(L("Freeze area selection"), isOn: $freeze).disabled(pointer || hide)
            Toggle(L("Hide desktop icons during capture"), isOn: $hide)
            Toggle(L("Include pointer"), isOn: $pointer)
            Toggle(L("Remove window shadows"), isOn: $flat)
          }
          Section {
            Toggle(L("Flash the captured area"), isOn: $flash)
            Toggle(L("Play a shutter sound"), isOn: $sound)
          }
        }
      }.formStyle(.grouped).id(capturePage)
    }
  }
}

private struct QuickSettings: View {
  let restoreLast: () -> Void
  @ObservedObject var shortcuts = ShortcutCenter.shared
  let arrangePreviews: () -> Void
  @AppStorage("previewOverlapDisabled") var separated = false
  @AppStorage("previewOverlapPercent") var percent = PreviewStack.maximumOverlap
  @AppStorage("previewScale") var scale = 1.0
  @AppStorage("previewRight") var right = false
  @AppStorage("activeScreen") var active = true
  @AppStorage("closeAfterDrag") var close = true
  @AppStorage("previewTimeout") var timeout = 0
  @AppStorage("preview") var preview = true
  @AppStorage("storeNothing") var privateMode = false
  @AppStorage("history") var history = true
  @AppStorage("saveBeforeClose") var save = false
  @AppStorage("quickSave") var direct = false
  @AppStorage("exportFolder") var folder = ""
  var body: some View {
    Form {
      let layout = PreviewStack(scale: scale, right: right, overlap: separated ? 0 : percent)
      Section {
        PreviewExample(layout: layout, enabled: preview).guide(.example)
        Toggle(L("Show after capture"), isOn: $preview)
        Picker(L("Position"), selection: $right) {
          Text(L("Bottom left")).tag(false)
          Text(L("Bottom right")).tag(true)
        }
        Toggle(L("Use the display under the pointer"), isOn: $active)
        LabeledContent(L("Fixed thumbnail size")) {
          Slider(
            value: Binding(
              get: { Double(layout.size.width) }, set: { scale = $0 / PreviewStack.defaultWidth }),
            in: PreviewStack.widths, step: 1
          ).frame(width: 124).accessibilityLabel(L("Fixed thumbnail size")).guide(.size)
          Text(verbatim: "\(Int(layout.size.width)) × \(Int(layout.size.height)) pt")
            .monospacedDigit().frame(width: 110, alignment: .trailing)
        }
        Toggle(
          L("Overlap thumbnails"), isOn: Binding(get: { !separated }, set: { separated = !$0 }))
        LabeledContent(L("Overlap")) {
          Slider(
            value: Binding(get: { Double(percent) }, set: { percent = Int($0) }),
            in: 1...Double(PreviewStack.maximumOverlap),
            step: 1
          )
          .frame(width: 124).accessibilityLabel(L("Overlap")).guide(separated ? nil : .overlap)
          .accessibilityValue(Text(verbatim: "\(layout.overlap)%"))
          Text(verbatim: "\(layout.overlap)%").monospacedDigit().frame(
            width: 110, alignment: .trailing)
        }.disabled(separated)
          .onChange(of: layout) { arrangePreviews() }
        Toggle(L("Dismiss after drop"), isOn: $close)
        Picker(L("Close after"), selection: $timeout) {
          Text(L("Never")).tag(0)
          ForEach([3, 5, 10, 15, 30], id: \.self) { i in Text(L("%ld seconds", i)).tag(i) }
        }
        Toggle(L("Save before closing"), isOn: $save).disabled(timeout == 0 || folder.isEmpty)
        Text(L("The timer pauses while you hover over the preview or pin it.")).font(.caption)
          .foregroundStyle(.secondary)
      }
      Section {
        ExportFolder()
        Toggle(L("Save directly to folder"), isOn: $direct).disabled(folder.isEmpty)
        Text(L("Hold ⌥ to reverse the save or drag behavior.")).font(.caption).foregroundStyle(
          .secondary)
      }
      Section {
        Button(L("Reopen Last Capture")) { restoreLast() }.disabled(!history || privateMode)
        if let key = shortcuts.assigned[.restoreLast], !shortcuts.unavailable.contains(.restoreLast) {
          Text(verbatim: key.title).foregroundStyle(.secondary)
        }
      }
    }.formStyle(.grouped)
  }
}
