import ImageEditing
import SwiftUI

struct TopTools: View {
  @ObservedObject var state: EditorState
  var body: some View {
    HStack(spacing: state.compactToolbar ? 10 : 14) {
      if !state.compactToolbar {
        Image(systemName: "viewfinder").font(.title2.weight(.medium))
          .foregroundStyle(.white).frame(width: 31, height: 31)
          .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9))
        VStack(alignment: .leading, spacing: 1) {
          Text(L("Screenshot Editor")).font(.headline).lineLimit(1)
          Text(verbatim: "Recorte").font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: 175, alignment: .leading)
        Divider().frame(height: 22)
      }
      Menu {
        Button {
          guard let editor = state.editor else { return }
          editor.router?.takeScreenshot(for: editor)
        } label: {
          Label(L("Capture Area"), systemImage: "camera")
        }
        Button {
          state.editor?.addImage()
        } label: {
          Label(L("Image from File…"), systemImage: "photo")
        }
      } label: {
        HStack(spacing: 4) {
          Image(systemName: "plus.square.on.square")
          if !state.compactToolbar { Text(L("Insert")).font(.callout.weight(.medium)) }
        }
      }.menuStyle(.borderlessButton).fixedSize()
        .help(L("Insert")).accessibilityLabel(L("Insert")).guide(.insert)
      Button {
        state.editor?.back()
      } label: {
        Image(systemName: "arrow.uturn.backward")
      }
      .disabled(state.canvas?.history.canUndo != true).help(L("Undo")).accessibilityLabel(L("Undo"))
      Button {
        state.editor?.forwardMark()
      } label: {
        Image(systemName: "arrow.uturn.forward")
      }
      .disabled(state.canvas?.history.canRedo != true).help(L("Redo")).accessibilityLabel(L("Redo"))
    }.buttonStyle(.plain).font(.system(size: 15, weight: .medium)).frame(height: 38)
      .disabled(state.scrollEdit != nil)
  }
}

struct ToolRailLayout {
  let rowHeight: CGFloat
  let spacing: CGFloat
  let inset: CGFloat
  let dividerHeight: CGFloat

  init(height: CGFloat, count: Int) {
    // Two dividers separate selection, drawing, and canvas tools.
    let rows = CGFloat(count)
    let minimumSpacing = (rows + 1) + 2 * (5 + 5)
    let extraSpacing = (rows + 1) + 2 * (4 + 3)
    let available = height - minimumSpacing
    let expansion = min(1, max(0, (available - rows * 33) / extraSpacing))
    spacing = 1 + expansion
    dividerHeight = 5 + 4 * expansion
    inset = 5 + 3 * expansion
    rowHeight = min(33, max(28, floor(available / rows)))
  }
}

struct ToolRail: View {
  @ObservedObject var state: EditorState
  @State private var hover: String?
  private let drawing = AnnotationTool.drawingTools

  private func item(
    _ symbol: String, _ title: String, _ active: Bool, height: CGFloat = 33,
    _ run: @escaping () -> Void
  )
    -> some View
  {
    Button(action: run) {
      Image(systemName: symbol).font(.system(size: 17, weight: .medium))
        .foregroundStyle(active ? Color.white : .primary)
        .frame(width: 40, height: height).contentShape(Rectangle())
        .background(
          active ? Color.accentColor : hover == title ? Color.primary.opacity(0.08) : .clear,
          in: RoundedRectangle(cornerRadius: 10))
    }.buttonStyle(.plain).help(title).accessibilityLabel(title)
      .accessibilityAddTraits(active ? .isSelected : [])
      .onHover { hover = $0 ? title : nil }
  }

  private func tool(_ id: AnnotationTool, height: CGFloat) -> some View {
    let active = state.selected.group == id && !state.sidebar
    let display = active ? state.selected : id
    let indicator: PrivacyIndicator = id == .pixelate ? state.privacyIndicator : .none
    let name =
      id == .pixelate
      ? L("Privacy") + " · " + L("Mask sensitive data (D, X, U)")
        + (indicator == .none ? "" : " · " + indicator.description)
      : id == .rectangle
        ? L("Shapes") + " (R, O, F)"
        : id.presentation.title + " (" + id.presentation.shortcut.uppercased() + ")"
    let symbol =
      id == .pixelate
      ? "eye.slash"
      : id == .rectangle
        ? "square.on.circle"
        : id == .crop ? "crop" : id == .arrow ? "arrow.up.right" : display.presentation.symbol
    return item(symbol, name, active, height: height) {
      if state.sidebar { state.editor?.backgroundTool() }
      if active && id == .pixelate && (!state.inspectorVisible || state.objects) {
        state.objects = false
        if !state.inspectorVisible { state.editor?.toggleInspector() }
      } else if active && !id.options.isEmpty {
        state.editor?.stylePopup(id)
      } else {
        state.choose(id == .pixelate ? state.lastMask : id == .rectangle ? state.lastShape : id)
      }
    }
    .overlay(alignment: .topTrailing) {
      indicator.badge.offset(x: 3, y: -2).allowsHitTesting(false).accessibilityHidden(true)
    }
    .guide(id == .pixelate ? .privacy : nil)
    .contextMenu {
      if id == .highlighter { MarkerOptions(state: state) }
      ForEach(id.options, id: \.label) { option in
        Button(option.label) { state.editor?.applyStyle(option) }
      }
    }
  }

  var body: some View {
    VStack(spacing: 5) {
      GeometryReader { geometry in
        let layout = ToolRailLayout(height: geometry.size.height, count: drawing.count + 3)
        let row = layout.rowHeight
        EditorSidebarScroll {
          VStack(spacing: layout.spacing) {
            tool(.select, height: row)
            Divider().padding(.horizontal, 14).frame(height: layout.dividerHeight)
            ForEach(drawing, id: \.self) { tool($0, height: row) }
            Divider().padding(.horizontal, 14).frame(height: layout.dividerHeight)
            tool(.crop, height: row)
            item("photo", L("Add background (B)"), state.sidebar, height: row) {
              state.editor?.backgroundTool()
            }
          }.frame(maxWidth: .infinity).padding(.vertical, layout.inset)
        }
      }
      item("sidebar.right", L("Properties"), false) { state.editor?.toggleInspector() }
        .padding(.bottom, 9)
    }.disabled(state.scrollEdit != nil).background(Color(nsColor: .windowBackgroundColor))
      .overlay(alignment: .trailing) { Rectangle().fill(.separator).frame(width: 1) }
  }
}
