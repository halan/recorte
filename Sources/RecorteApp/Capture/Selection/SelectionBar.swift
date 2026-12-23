import Capture
import SwiftUI

/// One toolbar with a primary capture action. Other actions keep their keyboard hints.
enum CaptureToolbarLayout {
  static let actions: CGFloat = 386
  static let dimensions: CGFloat = 226
  static let height: CGFloat = 52
  static let fullWidth = actions + dimensions + 12
  static func stacks(in width: CGFloat) -> Bool { width < fullWidth + 24 }
}

private struct CapturePanel: ViewModifier {
  var stacked = false
  func body(content: Content) -> some View {
    content.padding(.horizontal, 6).frame(height: CaptureToolbarLayout.height * (stacked ? 2 : 1))
      .floatingPanel()
      .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
  }
}

struct CaptureStrip: View {
  let select: (AppCommand) -> Void
  var body: some View {
    CaptureActions(select: select).modifier(CapturePanel()).fixedSize()
  }
}

struct CaptureActions: View {
  let select: (AppCommand) -> Void
  @AppStorage(CaptureTimer.enabledKey) private var timed = false
  @AppStorage(CaptureTimer.secondsKey) private var delay = CaptureTimer.initial

  var body: some View {
    HStack(spacing: 3) {
      item(.area, "viewfinder", L("Area"), "A")
      item(.window, "macwindow", L("Window"), "W")
      item(.fullscreen, "display", L("Fullscreen"), "F")
      item(.scrolling, "arrow.down.to.line", L("Scrolling"), "S")
      item(.text, "text.viewfinder", L("OCR"), "O")
      item(.record, "record.circle", L("Recording"), "R")
      Divider().frame(height: 24)
      item(.timer, "timer", L("Timer"), "T")
    }.frame(width: CaptureToolbarLayout.actions)
  }

  private func guideStep(_ command: AppCommand) -> GuideStep? {
    switch command {
    case .area: .mode
    case .window: .windowMode
    case .fullscreen: .screenMode
    case .scrolling: .scrollMode
    case .text: .textMode
    case .record: .recordMode
    case .timer: .delay
    default: nil
    }
  }

  private func item(_ id: AppCommand, _ icon: String, _ name: String, _ key: String) -> some View {
    let active = id == .timer && timed
    let primary = id == .area
    let title = active ? name + " · " + String(delay) + " s" : name
    return Button {
      if id == .timer { timed.toggle() } else { select(id) }
    } label: {
      HStack(spacing: 3) {
        Image(systemName: icon).font(FloatingControls.symbol)
          .foregroundStyle(id == .record ? Color.red : Color.primary)
        if primary || active {
          Text(verbatim: active ? String(delay) + " s" : name)
            .font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        if !active {
          FloatingShortcut(key: key)
        }
      }
      .frame(width: primary ? 86 : (id == .timer ? 60 : 43), height: 38)
    }.floatingButton(primary ? .primary : (active ? .selected : .plain))
      .help(title + " (" + key + ")").accessibilityLabel(title)
      .accessibilityHint(Text(verbatim: key))
      .accessibilityAddTraits(active ? .isSelected : [])
      .guide(guideStep(id))
  }
}

struct CaptureRatio: Identifiable {
  let id: String
  let value: CGFloat?
  static var choices: [CaptureRatio] {
    [
      .init(id: L("Freeform"), value: nil), .init(id: L("1 : 1 (Square)"), value: 1),
      .init(id: "5 : 4 (10 : 8)", value: 5 / 4), .init(id: "4 : 3", value: 4 / 3),
      .init(id: "7 : 5", value: 7 / 5), .init(id: "3 : 2 (6 : 4)", value: 3 / 2),
      .init(id: "16 : 10", value: 16 / 10), .init(id: "16 : 9", value: 16 / 9),
      .init(id: "1.85 : 1", value: 1.85), .init(id: "2.35 : 1", value: 2.35),
      .init(id: "4 : 5", value: 4 / 5), .init(id: "3 : 4", value: 3 / 4),
      .init(id: "2 : 3", value: 2 / 3), .init(id: "9 : 16", value: 9 / 16),
    ]
  }
}

struct SelectionBar: View {
  @State var width: String
  @State var height: String
  let initial: CGSize
  let scale: CGFloat
  let limit: CGSize
  let ratio: CGFloat?
  let locked: Bool
  let stacked: Bool
  let apply: (CGSize, CGFloat?, Bool, AppCommand?) -> Void
  @State private var lastHeight = false

  func submit(_ mode: AppCommand? = nil, preset: CaptureRatio? = nil, toggle: Bool = false) {
    guard let w = Double(width.replacingOccurrences(of: ",", with: ".")),
      let h = Double(height.replacingOccurrences(of: ",", with: "."))
    else {
      NSSound.beep()
      return
    }
    let next = preset == nil ? ratio : preset?.value
    let requested = CGSize(
      width: (w * scale).rounded() / scale, height: (h * scale).rounded() / scale)
    let aspect = preset != nil || requested != initial ? next : nil
    let axis: SelectionSize.Axis = lastHeight && preset == nil ? .height : .width
    guard let size = SelectionSize.fitting(requested, in: limit, ratio: aspect, drivenBy: axis)
    else {
      NSSound.beep()
      return
    }
    apply(size, next, toggle ? !locked : locked, mode)
  }

  var body: some View {
    let layout =
      stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
    layout {
      CaptureActions { submit($0) }
      HStack(spacing: 0) {
        FloatingDimension(title: L("Width"), value: $width).disabled(locked).padding(.leading, 13)
        Text(verbatim: "×").font(.system(size: 12, weight: .semibold)).frame(width: 16)
        FloatingDimension(title: L("Height"), value: $height).disabled(locked)
        FloatingIconButton(
          symbol: locked ? "lock.fill" : "lock.open", title: L("Fixed size"),
          emphasis: locked ? .selected : .plain, width: 40
        ) { submit(toggle: true) }.accessibilityAddTraits(locked ? .isSelected : [])
        Color.primary.opacity(0.12).frame(width: 1, height: 36)
        FloatingMenu(title: L("Aspect ratio"), width: 46) {
          HStack(spacing: 4) {
            Image(systemName: "crop").font(FloatingControls.symbol)
            Image(systemName: "chevron.down").font(.caption)
          }
        } items: {
          ForEach(CaptureRatio.choices) { choice in
            if choice.value == 1 || choice.value == 0.8 { Divider() }
            Button {
              submit(preset: choice)
            } label: {
              if choice.value == ratio {
                Label(choice.id, systemImage: "checkmark")
              } else {
                Text(verbatim: choice.id)
              }
            }
          }
        }.padding(.leading, 13).padding(.trailing, 1).disabled(locked)
          .opacity(locked ? 0.46 : 1)
      }.frame(width: CaptureToolbarLayout.dimensions)
    }.modifier(CapturePanel(stacked: stacked)).buttonStyle(.plain)
      .onChange(of: width) { _, _ in lastHeight = false }
      .onChange(of: height) { _, _ in lastHeight = true }
      .onSubmit { submit() }.padding(6).fixedSize()
  }
}
