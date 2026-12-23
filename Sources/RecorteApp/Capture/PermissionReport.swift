import AVFoundation
import SwiftUI

enum PermissionPane: Hashable {
  case screen, accessibility, camera, microphone

  static func recording(camera: Bool, microphone: Bool) -> [Self] {
    [.screen] + (camera ? [.camera] : []) + (microphone ? [.microphone] : [])
  }

  var title: String {
    switch self {
    case .screen: L("Screen Recording")
    case .accessibility: L("Accessibility")
    case .camera: L("Camera")
    case .microphone: L("Microphone")
    }
  }

  var reason: String {
    switch self {
    case .screen: L("Capture the part of the screen you choose.")
    case .accessibility: L("Scroll the selected window automatically.")
    case .camera: L("Add your camera image to the video.")
    case .microphone: L("Record your voice with the video.")
    }
  }

  var symbol: String {
    switch self {
    case .screen: "display"
    case .accessibility: "accessibility"
    case .camera: "video.fill"
    case .microphone: "mic.fill"
    }
  }

  var media: AVMediaType? {
    switch self {
    case .screen, .accessibility: nil
    case .camera: .video
    case .microphone: .audio
    }
  }

  var url: URL {
    let key =
      switch self {
      case .screen: "ScreenCapture"
      case .accessibility: "Accessibility"
      case .camera: "Camera"
      case .microphone: "Microphone"
      }
    return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(key)")!
  }

  var allowed: Bool {
    if let media { return AVCaptureDevice.authorizationStatus(for: media) == .authorized }
    // Read the Accessibility decision shown in Settings. A prior event-posting
    // preflight can still report denial after the user grants trust.
    return self == .screen ? ScreenAccessProbe.check() : AXIsProcessTrusted()
  }
}

@MainActor
final class PermissionReport: ObservableObject {
  let panes: [PermissionPane]
  @Published var granted: Set<PermissionPane>
  @Published var pending: PermissionPane?
  @Published var openingScreenSettings: Bool
  var restoresSelection = false
  let rows: [PermissionPane: NSView]

  init(_ panes: [PermissionPane], granted: Set<PermissionPane>, automatic: Bool = false) {
    openingScreenSettings = automatic && panes == [.screen] && granted.isEmpty
    self.panes = panes
    self.granted = granted
    rows = Dictionary(uniqueKeysWithValues: panes.map { ($0, NSView()) })
  }

  func frame(for pane: PermissionPane) -> CGRect? {
    guard let view = rows[pane], let window = view.window else { return nil }
    return window.convertToScreen(view.convert(view.bounds, to: nil))
  }
}

private struct RowAnchor: NSViewRepresentable {
  let source: NSView
  func makeNSView(context: Context) -> NSView { source }
  func updateNSView(_ view: NSView, context: Context) {}
}

struct PermissionSummary: View {
  @ObservedObject var report: PermissionReport
  let allow: (PermissionPane) -> Void
  let dismiss: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Image(systemName: "lock.shield.fill").font(.system(size: 42, weight: .medium))
        .foregroundStyle(.blue.gradient).accessibilityHidden(true)
      Text(L("Recorte permissions")).font(.system(size: 23, weight: .bold)).padding(.top, 12)
      Text(
        report.openingScreenSettings
          ? L("System Settings will open. Drag Recorte to the first list.")
          : report.restoresSelection
            ? L("After approval, return to your preview.")
            : L("After granting access, start the action again.")
      )
      .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 6)
      VStack(spacing: 12) {
        ForEach(report.panes, id: \.self) { pane in
          ZStack {
            HStack(spacing: 14) {
              Image(systemName: pane.symbol).font(.system(size: 21, weight: .medium))
                .foregroundStyle(.white).frame(width: 42, height: 42)
                .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
              VStack(alignment: .leading, spacing: 4) {
                Text(pane.title).font(.headline)
                Text(pane.reason).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
              }
              Spacer(minLength: 4)
              if report.granted.contains(pane) {
                Label(L("Allowed"), systemImage: "checkmark.circle.fill")
                  .foregroundStyle(.primary, .green)
              } else {
                Button(L("Allow")) { allow(pane) }
                  .buttonStyle(.borderedProminent).tint(.blue).controlSize(.large)
                  .accessibilityLabel(L("Allow") + " " + pane.title)
                  .disabled(report.pending != nil)
              }
            }
            .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
            .opacity(report.pending == pane ? 0 : 1)
            .accessibilityHidden(report.pending == pane)
            if report.pending == pane {
              RoundedRectangle(cornerRadius: 16).strokeBorder(
                .secondary.opacity(0.4),
                style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
              Text(L("Complete in System Settings")).font(.headline).foregroundStyle(.secondary)
                .accessibilityLabel(pane.title + ", " + L("Complete in System Settings"))
            }
          }
          .background {
            if let row = report.rows[pane] { RowAnchor(source: row).allowsHitTesting(false) }
          }
        }
      }.padding(.vertical, 24)
      Button(L("Close"), action: dismiss).keyboardShortcut(.cancelAction)
    }
    .padding(28).frame(width: 548).fixedSize(horizontal: true, vertical: true)
    .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 22))
    .overlay(
      RoundedRectangle(cornerRadius: 22).strokeBorder(.secondary.opacity(0.25))
        .allowsHitTesting(false))
  }
}
