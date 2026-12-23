import SwiftUI

struct BottomTools: View {
  @ObservedObject var state: EditorState
  var body: some View {
    Group {
      if let model = state.scrollEdit {
        ScrollEditFooter(model: model)
      } else {
        VStack(spacing: 7) {
          HStack(spacing: 6) {
            action("minus", L("Zoom Out")) { zoom(0.8) }
            Menu("\(state.zoom)%") {
              Button(L("Fit to Window")) { state.editor?.zoomTo(nil) }
              ForEach([25, 50, 75, 100, 150, 200, 300, 400], id: \.self) { i in
                Button("\(i)%") { state.editor?.zoomTo(Double(i) / 100) }
              }
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 48)
            action("plus", L("Zoom In")) { zoom(1.25) }
            action("viewfinder", L("Fit to Window")) { state.editor?.zoomTo(nil) }
            Divider().frame(height: 18)
            Menu {
              gridPicker
            } label: {
              Image(systemName: "grid").foregroundStyle(
                state.grid == .off ? Color.primary : Color.accentColor)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(
              .horizontal, 6
            )
            .accessibilityLabel(L("Composition grid")).accessibilityValue(state.grid.title)
            .help(L("Composition grid") + "  ⇧G")
            Divider().frame(height: 18)
            Button {
              state.comparing.toggle()
            } label: {
              let symbol = state.comparing ? "eye.slash" : "eye"
              Group {
                if state.compactToolbar {
                  Image(systemName: symbol).accessibilityLabel(L("Compare"))
                } else {
                  Label(L("Compare"), systemImage: symbol)
                }
              }.foregroundStyle(state.comparing ? Color.accentColor : .primary)
            }.buttonStyle(.plain).help(L("Hide annotations and keep masks"))
            Divider().frame(height: 18)
            Group {
              if state.compactToolbar {
                Image(systemName: "hand.draw").frame(width: 24, height: 26)
              } else {
                Label(L("Drag PNG"), systemImage: "hand.draw")
              }
            }.overlay { state.dragSource }.help(L("Drag PNG")).accessibilityLabel(L("Drag PNG"))
          }.padding(.horizontal, 12).frame(height: 39).font(.callout.weight(.medium))
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.1)))
            .shadow(color: .black.opacity(0.09), radius: 4, y: 2)
          if let canvas = state.canvas {
            let scale = canvas.imageScale
            let inset = Int((canvas.pad * scale).rounded()) * 2
            let size = canvas.source.size
            Text(
              verbatim:
                "\(Int((size.width * scale).rounded()) + inset) × \(Int((size.height * scale).rounded()) + inset) px   ·   PNG"
            )
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
          }
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(nsColor: .underPageBackgroundColor))
  }

  private func zoom(_ factor: Double) {
    guard let editor = state.editor else { return }
    editor.zoomTo(min(8, max(0.05, editor.canvas.zoom * factor)))
  }

  private var gridPicker: some View {
    Picker(L("Composition grid"), selection: $state.grid) {
      ForEach(CompositionGrid.allCases, id: \.self) { grid in
        Text(grid.title).tag(grid)
      }
    }.pickerStyle(.inline)
  }

  func action(_ icon: String, _ name: String, _ fn: @escaping () -> Void) -> some View {
    Button(action: fn) {
      Image(systemName: icon).font(.system(size: 13, weight: .semibold)).frame(
        width: 26, height: 26
      ).background(.background, in: Capsule())
    }.buttonStyle(.plain).help(name).accessibilityLabel(name)
  }
}

extension EditorState {
  var dragSource: ScreenshotDrag {
    ScreenshotDrag(
      render: { [weak self] in
        guard let editor = self?.editor, !editor.holdForMatches(resume: { _ in }) else { return nil }
        return editor.canvas.renderedImage()
      }, scale: canvas?.imageScale ?? 1)
  }
}
