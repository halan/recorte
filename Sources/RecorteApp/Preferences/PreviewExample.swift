import SwiftUI

/// A synthetic desktop. Use the live stacking rules without reading the user's captures.
struct PreviewExample: View {
  static let displayHeight: CGFloat = 780
  let layout: PreviewStack
  let enabled: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func cards(in size: CGSize) -> [CGRect] {
    guard enabled, size.height > 0 else { return [] }
    let scale = size.height / Self.displayHeight
    let display = CGRect(x: 0, y: 0, width: size.width / scale, height: Self.displayHeight)
    let desktop = PreviewStack.layoutFrame(display: display, visible: display)
    return layout.frames(count: 3, in: desktop).map { frame in
      CGRect(
        x: frame.minX * scale, y: size.height - frame.maxY * scale,
        width: frame.width * scale, height: frame.height * scale)
    }
  }

  var body: some View {
    GeometryReader { geometry in
      let frames = cards(in: geometry.size)
      ZStack {
        LinearGradient(colors: [.indigo, .blue, .teal], startPoint: .topLeading, endPoint: .bottomTrailing)
        Ellipse().fill(.white.opacity(0.11))
          .scaleEffect(x: 1.6, y: 1.4).rotationEffect(.degrees(-16)).offset(y: 94)
        Ellipse().fill(.indigo.opacity(0.36))
          .scaleEffect(x: 1.6, y: 1.6).rotationEffect(.degrees(14)).offset(y: 135)
        dashboard.frame(width: min(192, geometry.size.width * 0.46), height: 102)
          .offset(y: -7).shadow(color: .black.opacity(0.25), radius: 9, y: 5)
        HStack(spacing: 4) {
          ForEach([Color.blue, .mint, .orange, .white, .red, .purple, .cyan], id: \.self) { color in
            RoundedRectangle(cornerRadius: 2.5).fill(color.gradient).frame(width: 10, height: 10)
          }
        }.padding(4).background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
          .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 4)
        ForEach(frames.indices.reversed(), id: \.self) { index in
          let frame = frames[index]
          card(index).frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
        }
      }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: frames)
      .clipShape(RoundedRectangle(cornerRadius: 10))
    }
    .frame(height: 168)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(L("Preview"))
    .accessibilityValue(
      Text(
        verbatim: enabled
          ? "\(layout.right ? L("Bottom right") : L("Bottom left")), \(Int(layout.size.width)) × \(Int(layout.size.height)) pt, \(L("Overlap")) \(layout.overlap)%"
          : L("None")))
  }

  private var dashboard: some View {
    VStack(spacing: 0) {
      HStack(spacing: 3) {
        ForEach([Color.red, .yellow, .green], id: \.self) { color in
          Circle().fill(color).frame(width: 5, height: 5)
        }
        Spacer()
      }.padding(6).background(.primary.opacity(0.05))
      HStack(spacing: 0) {
        VStack(spacing: 6) {
          ForEach(0..<5) { index in
            Capsule().fill(index == 0 ? Color.blue : Color.secondary.opacity(0.25)).frame(height: 4)
          }
          Spacer()
        }.padding(8).frame(width: 48).background(.primary.opacity(0.04))
        VStack(alignment: .leading, spacing: 9) {
          Capsule().fill(.primary.opacity(0.6)).frame(width: 42, height: 5)
          HStack(alignment: .bottom, spacing: 4) {
            ForEach([20, 29, 14, 31, 22, 39, 28, 33, 43, 36], id: \.self) { height in
              RoundedRectangle(cornerRadius: 2).fill(Color.blue.gradient).frame(height: CGFloat(height))
            }
          }
        }.padding(12)
      }
    }.background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
      .clipShape(RoundedRectangle(cornerRadius: 7))
  }

  private func card(_ index: Int) -> some View {
    let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
    return ZStack {
      if index == 0 {
        GeometryReader { proxy in
          dashboard.frame(width: 162, height: 102)
            .scaleEffect(proxy.size.width / 162, anchor: .topLeading)
        }
      } else {
        let color = index == 1 ? Color.orange : Color.indigo
        shape.fill(color.gradient)
        Image(systemName: index == 1 ? "mountain.2.fill" : "play.fill")
          .font(.system(size: layout.size.height / 12)).foregroundStyle(.white)
      }
    }.background(Color(nsColor: .windowBackgroundColor)).clipShape(shape)
      .overlay(shape.strokeBorder(.white.opacity(0.85), lineWidth: 1.5))
      .shadow(color: .black.opacity(0.36), radius: 3, y: 2)
  }
}
