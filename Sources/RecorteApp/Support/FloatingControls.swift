import SwiftUI

/// Floating capture controls sit over arbitrary pixels. Keep their contrast stable
/// across desktop appearances and leave the underlying capture untouched.
enum FloatingControls {
  static let blue = Color(red: 0.03, green: 0.37, blue: 0.79)
  static let gap: CGFloat = 6
  static let iconSize: CGFloat = 26
  static let font = Font.system(size: 13, weight: .semibold)
  static let symbol = Font.system(size: 14, weight: .medium)
  enum Emphasis { case plain, secondary, selected, primary }
}

extension View {
  func floatingPanel(radius: CGFloat = 17) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    return
      self
      .font(FloatingControls.font)
      .foregroundStyle(.primary)
      .background(.thickMaterial, in: shape)
      .background(Color(white: 0.12).opacity(0.93), in: shape)
      .overlay(shape.strokeBorder(.white.opacity(0.15)).allowsHitTesting(false))
      .environment(\.colorScheme, .dark)
  }

  func floatingButton(_ emphasis: FloatingControls.Emphasis = .secondary, radius: CGFloat = 9) -> some View {
    buttonStyle(FloatingButtonStyle(emphasis: emphasis, radius: radius))
  }
}

private struct FloatingButtonStyle: ButtonStyle {
  let emphasis: FloatingControls.Emphasis
  let radius: CGFloat
  @Environment(\.isEnabled) private var enabled
  @State private var hovered = false

  private var fill: Color {
    switch emphasis {
    case .primary: FloatingControls.blue
    case .selected: FloatingControls.blue.opacity(0.78)
    case .secondary: .white.opacity(0.09)
    case .plain: .clear
    }
  }

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    configuration.label
      .foregroundStyle(.white)
      .background(fill, in: shape)
      .overlay(shape.fill(.white.opacity(enabled && hovered ? 0.1 : 0)).allowsHitTesting(false))
      .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.46)
      .contentShape(shape)
      .onHover { hovered = $0 }
  }
}

struct FloatingShortcut: View {
  let key: String
  var body: some View {
    Text(verbatim: key).font(.system(size: 11, weight: .semibold, design: .rounded))
      .padding(.horizontal, key.count > 1 ? 4 : 2).frame(minWidth: 15, minHeight: 17)
      .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
      .accessibilityHidden(true)
  }
}

struct FloatingIconButton: View {
  let symbol: String
  let title: String
  var emphasis: FloatingControls.Emphasis = .plain
  var width: CGFloat = FloatingControls.iconSize
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).font(FloatingControls.symbol)
        .frame(width: width, height: FloatingControls.iconSize)
    }.floatingButton(emphasis).help(title).accessibilityLabel(title)
  }
}

struct FloatingDimension: View {
  let title: String
  @Binding var value: String
  var width: CGFloat = 48
  var body: some View {
    TextField(title, text: $value).textFieldStyle(.plain).multilineTextAlignment(.center)
      .font(FloatingControls.font.monospacedDigit()).frame(width: width, height: 27)
      .background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 7))
      .accessibilityLabel(title)
  }
}

/// Let the native menu handle keyboard and pointer input over a consistent label.
struct FloatingMenu<Label: View, Items: View>: View {
  let title: String
  let width: CGFloat
  var height: CGFloat = 28
  var interactive = true
  var plain = false
  @ViewBuilder let label: () -> Label
  @ViewBuilder let items: () -> Items
  @State private var hovered = false

  var body: some View {
    label().accessibilityHidden(true)
      .frame(width: width, height: height)
      .background(.white.opacity(hovered ? 0.17 : (plain ? 0 : 0.09)), in: RoundedRectangle(cornerRadius: 9))
      .overlay {
        if interactive {
          Menu(content: items) {
            Color.clear.frame(width: width, height: height).contentShape(Rectangle())
          }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).accessibilityLabel(title)
        }
      }
      .onHover { hovered = $0 }
      .help(title)
  }
}
