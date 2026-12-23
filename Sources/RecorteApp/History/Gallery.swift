import Capture
import SwiftUI

struct Gallery: View {
  @ObservedObject var library: HistoryModel
  let edit: (NSImage) -> Void
  let overlay: (NSImage) -> Void
  let pin: (NSImage) -> Void
  @State private var query = ""
  @State private var group = 1
  @State private var clearing = false
  @State private var details: UUID?

  private var groups: [String] { [L("None"), L("Date"), L("App"), L("Website")] }
  private func section(_ shot: Shot) -> String {
    let entry = library.index[shot.id]
    switch group {
    case 1: return shot.date.formatted(date: .abbreviated, time: .omitted)
    case 2: return entry?.application ?? L("Unknown")
    case 3: return entry?.address.flatMap { URL(string: $0)?.host } ?? L("Unknown")
    default: return L("Collection")
    }
  }

  var body: some View {
    let matches = library.shots.filter { library.index[$0.id]?.matches(query) == true }
    let sections = CollectionSections(matches, groupBy: section)
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        Label(L("Collection"), systemImage: "rectangle.stack.fill").font(.title2.bold())
        Text("\(matches.count)").foregroundStyle(.secondary).monospacedDigit()
        Spacer()
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField(L("Search captures"), text: $query).textFieldStyle(.plain)
          if !query.isEmpty {
            Button {
              query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain).accessibilityLabel(L("Clear"))
          }
        }.padding(7).background(.quaternary, in: RoundedRectangle(cornerRadius: 8)).frame(maxWidth: 290)
          .guide(.search)
        Picker(L("Group by"), selection: $group) {
          ForEach(groups.indices, id: \.self) { Text(groups[$0]).tag($0) }
        }.fixedSize().guide(.group)
        Button {
          clearing = true
        } label: {
          Image(systemName: "trash")
        }
        .disabled(library.shots.isEmpty).help(L("Clear history")).accessibilityLabel(L("Clear history"))
      }.padding(18)
      Divider()
      if matches.isEmpty {
        ContentUnavailableView(
          L("No captures"), systemImage: "photo.stack",
          description: Text(L("History stays on this Mac until you quit the app.")))
      } else {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(sections.order, id: \.self) { name in
              Text(verbatim: name).font(.headline).foregroundStyle(.secondary)
              LazyVGrid(columns: [GridItem(.adaptive(minimum: 232), spacing: 16)], spacing: 16) {
                ForEach(sections.shots[name] ?? []) { shot in
                  card(shot)
                }
              }
            }
          }.padding(20)
        }
      }
    }.frame(minWidth: 760, idealWidth: 934, minHeight: 440, idealHeight: 620)
      .alert(L("Clear history"), isPresented: $clearing) {
        Button(L("Cancel"), role: .cancel) {}
        Button(L("Clear"), role: .destructive) { library.clear() }
      }
  }

  @ViewBuilder private func card(_ shot: Shot) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Button {
        if let image = library.image(shot) { edit(image) }
      } label: {
        CaptureThumbnail(library: library, shot: shot)
      }.buttonStyle(.plain).help(L("Screenshot Editor")).accessibilityLabel(L("Screenshot Editor"))
      HStack(spacing: 6) {
        Text(verbatim: library.index[shot.id]?.application ?? L("Image"))
          .font(.headline).lineLimit(1)
        Spacer()
        if library.index[shot.id]?.pending == true { ProgressView().controlSize(.mini) }
        Text(shot.date, style: .time).font(.callout).foregroundStyle(.secondary)
      }
      HStack(spacing: 12) {
        action(PreviewStack.symbol, L("Show in Previews")) {
          if let image = library.image(shot) { overlay(image) }
        }
        action("pencil", L("Screenshot Editor")) {
          if let image = library.image(shot) { edit(image) }
        }
        action("pin", L("Keep on Screen")) {
          if let image = library.image(shot) { pin(image) }
        }
        action("doc.on.doc", L("Copy original")) {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setData(shot.data, forType: .png)
        }
        action("info.circle", L("Capture details")) { details = shot.id }
          .detailTarget(L("Capture details"))
          .popover(isPresented: Binding(get: { details == shot.id }, set: { if !$0 { details = nil } })) {
            CaptureInfo(library: library, id: shot.id)
          }
        Spacer()
        action("trash", L("Remove")) { library.remove(shot.id) }
      }.buttonStyle(.borderless)
    }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 13))
      .overlay(RoundedRectangle(cornerRadius: 13).stroke(.quaternary))
  }

  private func action(_ symbol: String, _ name: String, _ perform: @escaping () -> Void) -> some View {
    Button(action: perform) { Image(systemName: symbol).frame(width: 18, height: 20) }
      .help(name).accessibilityLabel(name)
  }
}

/// Preserve first appearance of each group and newest-first order within it.
struct CollectionSections {
  private(set) var order = [String]()
  private(set) var shots = [String: [Shot]]()

  init(_ matches: [Shot], groupBy: (Shot) -> String) {
    for shot in matches {
      let key = groupBy(shot)
      if shots[key] == nil { order.append(key) }
      shots[key, default: []].append(shot)
    }
  }
}

private struct CaptureThumbnail: View {
  let library: HistoryModel
  let shot: Shot
  @State private var image: NSImage?

  var body: some View {
    ZStack {
      if let image { Image(nsImage: image).resizable().scaledToFit() }
    }
    .frame(maxWidth: .infinity).frame(height: 144).background(Color.black.opacity(0.06))
    .clipShape(RoundedRectangle(cornerRadius: 8))
    .task(id: shot.id) { image = await library.thumbnail(shot) }
  }
}
