import SwiftUI

enum QuickAction {
  case annotate, copy, save, pin, dismiss, recognize, zoomIn, zoomOut, opacity, share
  case privacy, sendToAI, tuck, cover, restoreSource, focus, unfocus
}

struct PreviewPrivacyLabel: View {
  let title: String
  let count: Int
  let covered: Bool
  let attention: Bool
  var failed = false

  var body: some View {
    HStack(spacing: 4) {
      Image(
        systemName: failed
          ? "exclamationmark.triangle.fill" : (covered ? "checkmark.shield.fill" : "shield.lefthalf.filled")
      )
      .foregroundStyle(covered ? Color.green : attention ? .orange : .secondary)
      ViewThatFits(in: .horizontal) {
        Text(verbatim: title).fixedSize()
        if !failed && count > 0 { Text(verbatim: String(count)).fixedSize() }
        Color.clear.frame(width: 0, height: 1)
      }
    }.font(.caption.weight(.semibold)).lineLimit(1)
      .padding(.horizontal, 8).frame(height: 26)
      .floatingPanel(radius: 9)
  }
}

struct PreviewControls<Privacy: View, More: View>: View {
  let perform: (QuickAction) -> Void
  let privacy: Privacy
  let more: More
  var recording: RecordingKind? = nil
  enum RecordingKind { case video, gif }

  private func button(_ action: QuickAction, _ icon: String, _ name: String) -> some View {
    FloatingIconButton(symbol: icon, title: name) { perform(action) }
  }

  var body: some View {
    GeometryReader { geometry in
      let compact = geometry.size.width < 192
      VStack(spacing: 0) {
        HStack(spacing: 4) {
          privacy.frame(maxWidth: geometry.size.width - (compact ? 68 : 74), alignment: .leading)
          Spacer(minLength: 0)
          HStack(spacing: 0) {
            button(.tuck, "rectangle.compress.vertical", L("Minimize"))
            button(.dismiss, "xmark", L("Dismiss"))
          }.floatingPanel(radius: 9)
        }
        Spacer(minLength: 0)
        HStack(spacing: compact ? 1 : 5) {
          if let recording {
            button(
              .annotate, recording == .gif ? "play.fill" : "film",
              recording == .gif ? "GIF" : L("Video Editor"))
            button(.save, "folder", L("Show in Finder"))
          } else {
            button(.annotate, "pencil.tip", L("Edit"))
            button(.pin, "pin", L("Pin"))
            button(.save, "square.and.arrow.down", L("Save"))
            more.frame(width: 26, height: 26)
          }
          FloatingIconButton(
            symbol: "doc.on.doc.fill", title: L("Copy"), emphasis: .primary, width: compact ? 28 : 36
          ) { perform(.copy) }
        }.padding(4).floatingPanel(radius: 12)
      }.padding(compact ? 6 : 9)
    }.font(.system(size: 13, weight: .medium))
      .shadow(color: .black.opacity(0.2), radius: 4, y: 1)
  }
}

struct Quick: View {
  let image: NSImage
  var pinned: Bool
  @ObservedObject var scan: PrivacyScan
  let perform: (QuickAction) -> Void
  @State var hover = false

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var covered: Bool { scan.coveredPreview != nil }
  private var badge: String {
    if let protection = scan.coveredPreview { return protection.label }
    if scan.running { return L("Scanning locally…") }
    if scan.failed { return L("Scan incomplete. Check the image.") }
    if scan.findings.isEmpty { return scan.complete ? L("No suggestions") : L("Privacy") }
    if scan.findings.count == 1 && scan.findings.first?.category == "Email" {
      return L("1 email visible")
    }
    return L("%ld detected", scan.findings.count)
  }

  private var privacyBadge: some View {
    let canCover = scan.complete && !scan.running && !scan.failed && !scan.findings.isEmpty
    return Button {
      perform(canCover && !covered ? .cover : .privacy)
    } label: {
      PreviewPrivacyLabel(
        title: badge, count: scan.findings.count, covered: covered,
        attention: canCover || scan.failed, failed: scan.failed)
    }.buttonStyle(.plain).accessibilityLabel(badge)
      .help(canCover && !covered ? L("Cover detected data") : L("Privacy review"))
  }

  private var preview: some View {
    ZStack {
      if let protection = scan.coveredPreview {
        Image(decorative: protection.pixels, scale: 1).resizable().scaledToFit()
      } else {
        Image(nsImage: image).resizable().scaledToFit()
      }
      if pinned {
        DragSurface { perform(.annotate) }
      } else {
        ScreenshotDrag(
          render: { scan.previewPixels }, edit: { perform(.annotate) },
          dropped: { option in
            if option != UserDefaults.standard.bool(forKey: "closeAfterDrag") { perform(.dismiss) }
          })
      }
    }
  }

  @ViewBuilder private var commands: some View {
    Button(L("Send to AI")) { perform(.sendToAI) }
    Button(L("Capture Text (OCR)")) { perform(.recognize) }
    Button(L("Share…")) { perform(.share) }
    Divider()
    Button(L("Privacy review")) { perform(.privacy) }
    if covered {
      Button(L("Restore original")) { perform(.restoreSource) }
    } else if !scan.findings.isEmpty && !scan.running && !scan.failed {
      Button(L("Cover detected data")) { perform(.cover) }
    }
  }

  private var more: some View {
    FloatingMenu(title: L("More"), width: 26, height: 26, plain: true) {
      Image(systemName: "ellipsis").font(FloatingControls.symbol)
    } items: {
      commands
    }
  }

  private var card: some View {
    let inset = RoundedRectangle(cornerRadius: 11, style: .continuous)
    return preview.frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(nsColor: .underPageBackgroundColor))
      .clipShape(inset)
      .overlay(inset.strokeBorder(.primary.opacity(0.10)).allowsHitTesting(false))
      .padding(4)
      .overlay {
        if hover || NSWorkspace.shared.isVoiceOverEnabled {
          PreviewControls(perform: perform, privacy: privacyBadge, more: more)
            .transition(.opacity)
        }
      }
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: pinned ? 11 : 15, style: .continuous)
    Group {
      if pinned {
        preview.overlay(alignment: .topTrailing) {
          if hover || NSWorkspace.shared.isVoiceOverEnabled {
            HStack(spacing: 5) {
              pinnedButton(.pin, "pin.fill", L("Unpin"))
              pinnedButton(.annotate, "pencil", L("Edit"))
              pinnedButton(.copy, "doc.on.doc", L("Copy"))
              pinnedButton(.dismiss, "xmark", L("Dismiss"))
            }.padding(4).floatingPanel(radius: 12).padding(5)
          }
        }
      } else {
        card
      }
    }.background(.regularMaterial, in: shape).clipShape(shape)
      .overlay(shape.strokeBorder(.primary.opacity(0.13)).allowsHitTesting(false))
      .contentShape(shape)
      .guide(pinned ? nil : .thumbnail)
      .onHover { inside in
        if !pinned { perform(inside ? .focus : .unfocus) }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.13)) { hover = inside }
      }
      .contextMenu {
        Button(L("Edit")) { perform(.annotate) }
        Button(L("Copy")) { perform(.copy) }
        Button(L("Save…")) { perform(.save) }
        Button(pinned ? L("Unpin") : L("Keep on Screen")) {
          perform(.pin)
        }
        commands
        if pinned {
          Button(L("Zoom In")) { perform(.zoomIn) }
          Button(L("Zoom Out")) { perform(.zoomOut) }
          Button(L("Toggle Opacity")) { perform(.opacity) }
        }
        Button(L("Dismiss")) { perform(.dismiss) }
      }
  }

  private func pinnedButton(_ action: QuickAction, _ symbol: String, _ hint: String) -> some View {
    FloatingIconButton(
      symbol: symbol, title: hint, emphasis: action == .copy ? .primary : .plain
    ) { perform(action) }
  }
}
