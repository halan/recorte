import SwiftUI

struct SideTools: View {
  @ObservedObject var state: EditorState
  var body: some View {
    EditorSidebarScroll {
      VStack(alignment: .leading, spacing: 12) {
        Menu(L("Presets…")) {
          Button(L("Presentation")) {
            state.backdrop = Backdrop(palette: 0, padding: 14, radius: 3, shadow: 55)
          }
          Button(L("Minimal")) {
            state.backdrop = Backdrop(palette: 4, padding: 6, radius: 1, shadow: 20)
          }
          Button(L("Transparent")) {
            state.backdrop = Backdrop(palette: 5, padding: 10, radius: 3, shadow: 40)
          }
        }.frame(width: 218)
        Button(L("None")) {
          state.backdrop = Backdrop(palette: 5, padding: 0, radius: 0, shadow: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 32).buttonStyle(.plain)
        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
          RoundedRectangle(cornerRadius: 10).stroke(
            state.backdrop.palette == 5 && state.backdrop.padding == 0
              ? Color.accentColor : .clear, lineWidth: 2))
        heading(L("Gradients"))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
          ForEach([0, 1, 2] + Array(6...22), id: \.self) { i in
            let pair = Backdrop.colors[i]
            Button {
              setColor(i)
            } label: {
              RoundedRectangle(cornerRadius: 9).fill(
                LinearGradient(
                  colors: [Color(nsColor: pair.1), Color(nsColor: pair.0)],
                  startPoint: .topTrailing, endPoint: .bottomLeading)
              ).frame(height: 35)
                .overlay(
                  RoundedRectangle(cornerRadius: 9).stroke(
                    state.backdrop.palette == i ? Color.accentColor : .primary.opacity(0.1),
                    lineWidth: state.backdrop.palette == i ? 3 : 1))
            }.buttonStyle(.plain)
          }
        }
        heading(L("Wallpapers"))
        HStack {
          if let img = state.backdrop.wallpaper {
            Image(decorative: img, scale: 1).resizable().scaledToFill().frame(width: 35, height: 35)
              .clipShape(RoundedRectangle(cornerRadius: 8))
          }
          Button {
            state.editor?.loadWallpaper()
          } label: {
            Image(systemName: "plus").frame(width: 35, height: 35).overlay(
              RoundedRectangle(cornerRadius: 8).stroke(
                .secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
          }.buttonStyle(.plain)
        }
        heading(L("Plain color"))
        HStack(spacing: 7) {
          ForEach([3, 4, 23, 24, 25, 26, 27, 28, 5], id: \.self) { i in
            Button {
              setColor(i)
            } label: {
              Circle().fill(Color(nsColor: Backdrop.colors[i].0)).frame(width: 17, height: 17)
                .overlay(Circle().stroke(.secondary.opacity(0.4))).overlay {
                  if i == 5 { Image(systemName: "nosign") }
                }
            }.buttonStyle(.plain)
          }
        }
        Divider()
        slider(L("Padding"), $state.backdrop.padding, 45)
        HStack {
          slider(L("Shadow"), $state.backdrop.shadow, 100)
          slider(L("Corners"), $state.backdrop.radius, 35)
        }
        heading(L("Alignment"))
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
          ForEach(0..<3) { y in
            GridRow {
              ForEach(0..<3) { x in
                let i = y * 3 + x
                Button {
                  state.backdrop.alignment = i
                } label: {
                  RoundedRectangle(cornerRadius: 3).fill(
                    state.backdrop.alignment == i ? Color.accentColor : .secondary.opacity(0.3)
                  ).frame(width: 21, height: 16)
                }.buttonStyle(.plain)
              }
            }
          }
        }
      }.padding(15)
    }.frame(width: 250).background(Color(nsColor: .windowBackgroundColor))
      .overlay(alignment: .trailing) { Color(nsColor: .separatorColor).frame(width: 1) }
  }
  func heading(_ s: String) -> some View {
    Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
  }
  func slider(_ title: String, _ val: Binding<Double>, _ max: Double) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      heading(title)
      Slider(value: val, in: 0...max, step: 1).controlSize(.small)
    }
  }
  func setColor(_ i: Int) {
    var b = state.backdrop
    b.wallpaper = nil
    b.palette = i
    if b.padding == 0 {
      b.padding = 10
      b.shadow = 40
      b.radius = 2
    }
    state.backdrop = b
  }
}
