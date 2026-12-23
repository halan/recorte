import SwiftUI

enum PrivacyIndicator: Equatable {
  case none, masks(Int), detected(Int), incomplete

  static func resolve(
    detections: [CGRect], pixelSize: CGSize, canvasSize: CGSize, masks: [CGRect], failed: Bool
  ) -> Self {
    if failed { return .incomplete }
    if pixelSize.width > 0, pixelSize.height > 0 {
      let transform = CGAffineTransform(
        scaleX: canvasSize.width / pixelSize.width, y: canvasSize.height / pixelSize.height)
      let visible = detections.reduce(into: 0) { count, rect in
        let region = rect.applying(transform).intersection(CGRect(origin: .zero, size: canvasSize))
        if !region.isEmpty && !masks.contains(where: { $0.contains(region) }) { count += 1 }
      }
      if visible > 0 { return .detected(visible) }
    }
    return masks.isEmpty ? .none : .masks(masks.count)
  }

  var description: String {
    switch self {
    case .none: ""
    case .masks(let count): L("Masks") + " \(count)"
    case .detected(let count): L("Regions to review · %ld", count)
    case .incomplete: L("Scan incomplete. Check the image.")
    }
  }

  @ViewBuilder var badge: some View {
    switch self {
    case .none: EmptyView()
    case .masks(let count):
      Text(String(count)).font(.caption2.bold().monospacedDigit())
        .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
        .background(.regularMaterial, in: Capsule())
    case .detected(let count):
      warning(String(count))
    case .incomplete:
      warning("!")
    }
  }

  private func warning(_ label: String) -> some View {
    Text(verbatim: label).font(.system(size: 11, weight: .bold, design: .rounded))
      .foregroundStyle(.black).padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17)
      .background(Color.orange, in: Capsule())
      .overlay(Capsule().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1))
  }
}
