import SwiftUI

/// All rectangles use AppKit screen points, including on displays left of the main screen.
struct TipPlacement {
  enum Side { case above, below, left, right }
  static let size = CGSize(width: 308, height: 164)
  let frame: CGRect
  let side: Side
  let pointer: CGFloat

  init?(target: CGRect, visible: CGRect) {
    let bounds = visible.insetBy(dx: 6, dy: 6)
    let size = Self.size
    guard bounds.width >= size.width, bounds.height >= size.height,
      !target.isEmpty, target.intersects(visible)
    else { return nil }
    let x = min(max(target.midX - size.width / 2, bounds.minX), bounds.maxX - size.width)
    let y = min(max(target.midY - size.height / 2, bounds.minY), bounds.maxY - size.height)
    let gap: CGFloat = 6
    let candidates: [(Side, CGPoint)] = [
      (.below, CGPoint(x: x, y: target.minY - size.height - gap)),
      (.above, CGPoint(x: x, y: target.maxY + gap)),
      (.right, CGPoint(x: target.maxX + gap, y: y)),
      (.left, CGPoint(x: target.minX - size.width - gap, y: y)),
    ]
    guard
      let choice = candidates.first(where: {
        bounds.contains(CGRect(origin: $0.1, size: size))
      })
    else { return nil }
    side = choice.0
    frame = CGRect(origin: choice.1, size: size)
    let vertical = side == .above || side == .below
    let offset = vertical ? target.midX - frame.minX : frame.maxY - target.midY
    pointer = min(max(26, offset), (vertical ? size.width : size.height) - 26)
  }
}

struct Spotlight: View {
  let hole: CGRect
  var body: some View {
    GeometryReader { proxy in
      let target = Path(roundedRect: hole, cornerRadius: 10)
      Path { path in
        path.addRect(CGRect(origin: .zero, size: proxy.size))
        path.addPath(target)
      }.fill(.black.opacity(0.53), style: FillStyle(eoFill: true))
      target.stroke(.blue, lineWidth: 4)
      target.stroke(.white, lineWidth: 2)
    }.accessibilityHidden(true)
  }
}

enum GuideAction { case back, skip, next, disable }

struct TipCard: View {
  let step: GuideStep
  let index: Int
  let count: Int
  let placement: TipPlacement
  let act: (GuideAction) -> Void

  private var arrow: CGPoint {
    let p = placement.pointer
    let size = TipPlacement.size
    switch placement.side {
    case .below: return CGPoint(x: p, y: 11)
    case .above: return CGPoint(x: p, y: size.height - 11)
    case .left: return CGPoint(x: size.width - 11, y: p)
    case .right: return CGPoint(x: 11, y: p)
    }
  }

  var body: some View {
    let color = Color(nsColor: .windowBackgroundColor)
    ZStack {
      Rectangle().fill(color).frame(width: 15, height: 15)
        .rotationEffect(.degrees(45)).position(arrow)
      VStack(alignment: .leading, spacing: 7) {
        HStack {
          Text(step.title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
          Spacer(minLength: 5)
          Text(L("Step %ld of %ld", index + 1, count)).font(.caption).foregroundStyle(.secondary)
        }
        Text(step.message).font(.body).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        HStack(spacing: 9) {
          Button {
            act(.disable)
          } label: {
            Image(systemName: "lightbulb.slash").frame(width: 22, height: 26)
          }.help(L("Turn off tips")).accessibilityLabel(L("Turn off tips"))
          Button(L("Skip")) { act(.skip) }
          Spacer(minLength: 0)
          if index > 0 { Button(L("Back")) { act(.back) } }
          Button {
            act(.next)
          } label: {
            HStack(spacing: 5) {
              Text(index + 1 == count ? L("Done") : L("Next"))
              if [.area, .tools, .ruler, .record].contains(step.feature) {
                Image(systemName: "arrow.right.to.line").font(.caption2).accessibilityHidden(true)
              }
            }
            .padding(.horizontal, 12).frame(height: 27)
            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8))
            .foregroundStyle(.white)
          }
        }.buttonStyle(.plain).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
      }.padding(.horizontal, 15).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(color, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .padding(11)
    }.frame(width: TipPlacement.size.width, height: TipPlacement.size.height)
  }
}
