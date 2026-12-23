import SwiftUI

struct Launcher: View {
  let shortcuts: Set<AppCommand>
  let desktopHidden: () -> Bool
  let run: (AppCommand) -> Void
  @State var hover: AppCommand?
  @State var hidden = false
  var body: some View {
    VStack(spacing: 3) {
      ForEach(groups.indices, id: \.self) { n in
        if n > 0 { Divider().padding(.vertical, 2).padding(.horizontal, 8) }
        ForEach(groups[n]) { cmd in
          let label = HStack(spacing: 9) {
            if !cmd.icon.isEmpty {
              Image(systemName: cmd.icon).font(.system(size: 14)).frame(width: 20)
            }
            Text(cmd.id == .desktopIcons && hidden ? L("Show Desktop Icons") : cmd.title).font(
              .system(size: 13))
            Spacer()
            if let key = ShortcutCenter.shared.assigned[cmd.id], shortcuts.contains(cmd.id) {
              Text(key.title).font(.system(size: 13)).foregroundStyle(
                hover == cmd.id ? Color.white : Color.secondary)
            }
            if cmd.id == .preferences { Text("⌘,").foregroundStyle(.secondary) }
            if cmd.id == .quit { Text("⌘Q").foregroundStyle(.secondary) }
          }.padding(.horizontal, 8).frame(height: 25).contentShape(Rectangle())
          Button {
            run(cmd.id)
            hidden = desktopHidden()
          } label: {
            label
          }.buttonStyle(.plain)
            .foregroundStyle(hover == cmd.id ? Color.white : Color.primary)
            .background(
              hover == cmd.id ? Color.accentColor : Color.clear,
              in: RoundedRectangle(cornerRadius: 6)
            )
            .onHover { over in hover = over ? cmd.id : nil }
        }
      }
    }
    .onAppear { hidden = desktopHidden() }
    .padding(6).frame(minWidth: 285).fixedSize(horizontal: true, vertical: false)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
    .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.primary.opacity(0.13)))
  }
}
