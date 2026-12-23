import SwiftUI

extension Editor: NSToolbarDelegate {
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.init("tools"), .flexibleSpace, .init("save")]
  }
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarAllowedItemIdentifiers(toolbar)
  }
  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    let item = NSToolbarItem(itemIdentifier: id)
    item.isBordered = false
    if id.rawValue == "tools" {
      let v = NSHostingView(rootView: TopTools(state: state))
      v.setFrameSize(v.fittingSize)
      item.view = v
      item.label = L("Tools")
    } else if id.rawValue == "save" {
      let b = NSHostingView(rootView: SaveAction(state: state))
      b.setFrameSize(b.fittingSize)
      item.visibilityPriority = .high
      item.label = L("Save as…")
      item.view = b
    } else {
      return nil
    }
    return item
  }
}

struct SaveAction: View {
  @ObservedObject var state: EditorState
  var body: some View {
    HStack(spacing: state.compactToolbar ? 6 : 12) {
      if let library = state.editor?.router?.library, let image = state.canvas?.source {
        SourceDetailsButton(library: library, image: image)
      }
      Button {
        state.editor?.sendToAI()
      } label: {
        Image(systemName: "paperplane")
      }
      .help(L("Send to AI")).accessibilityLabel(L("Send to AI"))
      Menu {
        Button(L("Share…")) { state.editor?.shareResult() }
        Button(L("Keep on Screen")) { state.editor?.pinResult() }
        Divider()
        Button(L("Save image project…")) { state.editor?.saveImageProject() }
        Button(L("Pixel tools") + "…") { state.editor?.pixelPanel() }
        Divider()
        ForEach(EditorAction.allCases, id: \.self) { action in
          Button(action.title) { state.editor?.performMore(action) }
        }
      } label: {
        Image(systemName: "ellipsis").frame(width: 22)
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(L("More"))
      Divider().frame(height: 22)
      Button {
        state.editor?.savePNG()
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "square.and.arrow.down")
          if !state.compactToolbar { Text(L("Export")) }
        }.padding(.horizontal, 12).frame(height: 33)
          .background(.background, in: RoundedRectangle(cornerRadius: 9))
          .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.14)))
      }.help(L("Choose export location and exit (⌘S)")).accessibilityLabel(L("Export"))
      Button {
        state.editor?.copyPNG()
      } label: {
        HStack(spacing: 6) {
          Label(
            state.copied ? L("Copied") : (state.showingMasks ? L("Copy edit") : L("Copy PNG")),
            systemImage: state.copied ? "checkmark" : "doc.on.doc")
          if !state.compactToolbar { Text(verbatim: "⌘C").font(.caption).opacity(0.8) }
        }.padding(.horizontal, 12).frame(height: 33).foregroundStyle(.white)
          .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9))
      }.help(L("Copy the edited PNG only (⌘C)")).guide(.copy)
    }.buttonStyle(.plain).font(.system(size: 13, weight: .medium)).lineLimit(1)
      .fixedSize(horizontal: true, vertical: false).frame(height: 38)
      .disabled(state.scrollEdit != nil)
  }
}

private struct SourceDetailsButton: View {
  @ObservedObject var library: HistoryModel
  let image: NSImage
  @State private var open = false

  var body: some View {
    if let id = library.identify(image) {
      Button {
        open = true
      } label: {
        Image(systemName: "info.circle")
      }
      .help(L("Capture details")).accessibilityLabel(L("Capture details"))
      .detailTarget(L("Capture details"))
      .popover(isPresented: $open) { CaptureInfo(library: library, id: id) }
    }
  }
}
