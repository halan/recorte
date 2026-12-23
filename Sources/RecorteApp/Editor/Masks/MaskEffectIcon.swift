import ImageEditing
import SwiftUI

struct MaskEffectIcon: View {
  let effect: AnnotationTool
  let size: CGFloat

  var body: some View {
    switch effect {
    case .blackout:
      VStack(alignment: .leading, spacing: 2) {
        Capsule().frame(width: size + 1, height: 2)
        RoundedRectangle(cornerRadius: 1.5).frame(width: size + 4, height: size - 8)
        Capsule().frame(width: size - 3, height: 2)
      }
    case .pixelate:
      // Four columns keep the cells pixel-aligned at both 12 and 16 points.
      let tones = [
        0.40, 0.75, 1.00, 0.55,
        0.85, 0.30, 0.65, 0.95,
        0.55, 1.00, 0.40, 0.70,
        1.00, 0.65, 0.85, 0.30,
      ]
      Grid(horizontalSpacing: 0, verticalSpacing: 0) {
        ForEach(0..<4) { row in
          GridRow {
            ForEach(0..<4) { column in
              Rectangle().opacity(tones[row * 4 + column])
                .frame(width: size / 4, height: size / 4)
            }
          }
        }
      }.clipShape(RoundedRectangle(cornerRadius: 2))
    default:
      Image(systemName: effect.presentation.symbol).font(.system(size: size))
    }
  }
}
