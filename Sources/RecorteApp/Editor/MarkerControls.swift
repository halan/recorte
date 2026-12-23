import ImageEditing
import SwiftUI

extension MarkerMode {
  fileprivate var label: String {
    switch self {
    case .text: return L("Snap to text")
    case .straight: return L("Straight line")
    case .freehand: return L("Freehand")
    }
  }

  fileprivate var symbol: String {
    switch self {
    case .text: return "text.alignleft"
    case .straight: return "minus"
    case .freehand: return "scribble"
    }
  }
}

struct MarkerOptions: View {
  @ObservedObject var state: EditorState

  var body: some View {
    ForEach(MarkerMode.allCases, id: \.self) { mode in
      Button {
        state.markerMode = mode
        state.choose(.highlighter)
      } label: {
        Label(mode.label, systemImage: state.markerMode == mode ? "checkmark" : mode.symbol)
      }
    }
  }
}

struct MarkerControls: View {
  @ObservedObject var state: EditorState

  var body: some View {
    Menu {
      MarkerOptions(state: state)
    } label: {
      Label(
        state.locatingText && state.markerMode == .text
          ? L("Finding text…") : state.markerMode.label,
        systemImage: state.markerMode.symbol)
    }.menuStyle(.borderlessButton).fixedSize().controlSize(.small)
      .padding(.horizontal, 10).frame(height: 26).background(.background, in: Capsule())
      .help(L("Drag over text. Hold Shift for a straight line or Option for freehand."))
  }
}
