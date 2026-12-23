import MacAdapters
import Sharing
import SwiftUI

struct AIShare: View {
  let transfer: AITransfer
  var image: CGImage { transfer.image }
  @State private var mcp: Bool

  init(
    image: CGImage, scale: CGFloat = 1, mcp: Bool = false, store: any CaptureTokenStore = FileCaptureStore()
  ) {
    transfer = AITransfer(image: image, store: store, scale: scale)
    _mcp = State(initialValue: mcp)
    _prompt = State(initialValue: UserDefaults.standard.string(forKey: "handoffPrompt") ?? "")
  }
  @State private var prompt = ""
  @State private var token: String?
  @State private var status = ""
  @AppStorage("handoffApp") private var destination = ""
  @State private var apps = [NSRunningApplication]()

  private func refreshApps() {
    var seen = Set<String>()
    apps = NSWorkspace.shared.runningApplications.filter {
      guard $0.activationPolicy == .regular, let id = $0.bundleIdentifier,
        id != Bundle.main.bundleIdentifier
      else { return false }
      return seen.insert(id).inserted
    }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    if !seen.contains(destination) { destination = "" }
  }

  private func deliver() {
    do {
      if let next = try transfer.copy(to: .general, instruction: mcp ? prompt : nil) {
        if let token { transfer.store.revoke(token) }
        token = next
      }
      status = L("Copied. Paste with ⌘V.")
      if !destination.isEmpty {
        NSRunningApplication.runningApplications(withBundleIdentifier: destination).first?.activate(
          options: [])
      }
    } catch { status = L("Copy failed") }
  }

  private var actionTitle: String {
    if !destination.isEmpty { return L("Copy & switch") }
    return mcp ? L("Copy token") : L("Copy PNG")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Image(decorative: image, scale: 1).resizable().scaledToFit()
        .padding(12).frame(maxWidth: .infinity).frame(height: 214)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 10))
      HStack {
        Label(L("Screenshot"), systemImage: "photo")
        Spacer()
        Text("\(image.width) × \(image.height) px").monospacedDigit().foregroundStyle(.secondary)
      }.font(.callout)
      Picker(L("Send as"), selection: $mcp) {
        Text(L("Image")).tag(false)
        Text(L("MCP token")).tag(true)
      }.pickerStyle(.segmented).guide(.sendAs)
      Picker(L("App"), selection: $destination) {
        Text(L("Clipboard only")).tag("")
        ForEach(apps, id: \.bundleIdentifier) { app in
          Text(app.localizedName ?? "").tag(app.bundleIdentifier ?? "")
        }
      }.guide(.destination)
      if mcp {
        TextField(L("Optional instruction"), text: $prompt)
        Text(L("Paste into a chat with Recorte MCP enabled. The token works once for 10 minutes."))
          .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      } else {
        Text(L("Copy the image shown above, then paste it into your chat with ⌘V."))
          .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      Divider()
      HStack {
        if let token {
          Button(L("Revoke token")) {
            transfer.store.revoke(token)
            self.token = nil
            status = L("Token revoked")
          }.buttonStyle(.link)
        }
        if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
        Spacer()
        Button(action: deliver) {
          Label(actionTitle, systemImage: "paperplane")
        }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
      }
    }
    .padding(20).frame(width: 470, height: 510)
    .onAppear { refreshApps() }
    .onChange(of: mcp) { status = "" }
    .onChange(of: destination) { status = "" }
    .onReceive(
      NSWorkspace.shared.notificationCenter.publisher(
        for: NSWorkspace.didLaunchApplicationNotification)
    ) { _ in refreshApps() }
    .onReceive(
      NSWorkspace.shared.notificationCenter.publisher(
        for: NSWorkspace.didTerminateApplicationNotification)
    ) { _ in refreshApps() }
  }
}
