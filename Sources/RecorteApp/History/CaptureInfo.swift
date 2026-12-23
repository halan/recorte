import SwiftUI

struct CaptureInfo: View {
  @ObservedObject var library: HistoryModel
  let id: UUID
  @State private var field: Field?

  enum Field: CaseIterable {
    case text, address

    var title: String {
      switch self {
      case .text: L("Recognized text")
      case .address: L("Full browser URL")
      }
    }

    var icon: String { self == .text ? "text.viewfinder" : "link" }

    func value(in entry: CaptureDetails?) -> String? {
      let value = self == .text ? entry?.text : entry?.address
      return value?.isEmpty == false ? value : nil
    }
  }

  var body: some View {
    let entry = library.index[id]
    // Keep AppKit out of animated popover resizing, including when OCR completes.
    // Only retain the field selection so a policy change removes its content immediately.
    VStack(alignment: .leading, spacing: 12) {
      if let field, let value = field.value(in: entry) {
        HStack(spacing: 8) {
          Button {
            self.field = nil
          } label: {
            Image(systemName: "chevron.backward").foregroundStyle(Color.accentColor).frame(
              width: 24, height: 24)
          }
          .accessibilityLabel(L("Back")).help(L("Back")).detailTarget(L("Back"))
          Text(field.title).font(.headline)
        }
        Divider()
        ScrollView {
          Text(verbatim: value)
            .detailTarget(value)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }.id(field)
      } else if let entry, let shot = library.shots.first(where: { $0.id == id }) {
        Label(L("Capture details"), systemImage: "info.circle").font(.headline)
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            Text(shot.date.formatted(date: .abbreviated, time: .standard)).foregroundStyle(
              .secondary)
            Text(
              verbatim: ByteCountFormatter.string(
                fromByteCount: Int64(shot.data.count), countStyle: .file)
                + "  ·  \(shot.scale.formatted())×"
            ).monospacedDigit()
            if let name = entry.application { LabeledContent(L("App"), value: name) }
            if let time = entry.frameTime { Text(verbatim: movieTime(time)).monospacedDigit() }
            if entry.pending { ProgressView(L("Scanning locally…")) }
            if entry.failed {
              Text(L("Scan incomplete. Check the image.")).foregroundStyle(.orange)
            }
            ForEach(Field.allCases, id: \.self) { option in
              if option.value(in: entry) != nil {
                Divider()
                Button {
                  field = option
                } label: {
                  HStack {
                    Label(option.title, systemImage: option.icon)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption).foregroundStyle(Color.accentColor)
                  }.contentShape(Rectangle())
                }.accessibilityLabel(option.title).detailTarget(option.title)
              }
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      } else {
        Text(L("No captures"))
      }
    }
    .padding(18)
    .frame(width: 360, height: 236, alignment: .topLeading)
    .lineLimit(nil)
    .buttonStyle(.plain)
    .transaction { $0.disablesAnimations = true }
    .onChange(of: field?.value(in: entry) != nil) { _, available in
      if !available { field = nil }
    }
  }
}

// SwiftUI may not materialize its accessibility tree without an active client.
// Give the desktop harness a hit-test transparent target for real pointer events.
extension View {
  @ViewBuilder func detailTarget(_ label: String) -> some View {
    #if DEBUG
      if DetailTarget.enabled { background(DetailTarget(label: label)) } else { self }
    #else
      self
    #endif
  }
}

#if DEBUG
  @MainActor struct DetailTarget: NSViewRepresentable {
    static var enabled = false
    let label: String
    final class Marker: NSView {
      var label = ""
      override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Marker { Marker() }
    func updateNSView(_ view: Marker, context: Context) { view.label = label }
  }
#endif
