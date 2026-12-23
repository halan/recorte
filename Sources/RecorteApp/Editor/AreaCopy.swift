import ImageEditing
import MacAdapters
import SwiftUI

struct AreaEffect: Codable, Equatable {
  enum Style: String, Codable, CaseIterable {
    case none, pixelate, blur, simplify

    var title: String {
      switch self {
      case .none: L("None")
      case .pixelate: L("Pixelate")
      case .blur: L("Blur")
      case .simplify: L("Simplify")
      }
    }
  }

  var style = Style.none
  var level = 12.0
}

struct AreaCopy: Codable, Equatable {
  // Retain a second bitmap only while the displayed copy has an effect.
  @ProjectBitmap var original: NSImage? = nil
  var effect = AreaEffect()
}

extension Mark {
  @MainActor mutating func applyAreaEffect(_ settings: AreaEffect) -> Bool {
    guard var copy = areaCopy, let input = copy.original ?? effect else { return false }
    if settings.style == .none {
      effect = input
      copy.original = nil
    } else {
      guard let pixels = input.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }
      let result: CGImage?
      if settings.style == .simplify {
        result = PixelTools(pixels)?.simplified(
          CGRect(x: 0, y: 0, width: pixels.width, height: pixels.height))
      } else {
        result = RasterFilter.render(pixels, pixelate: settings.style == .pixelate, level: settings.level)
      }
      guard let result else { return false }
      copy.original = input
      effect = NSImage(cgImage: result, size: input.size)
    }
    copy.effect = settings
    areaCopy = copy
    return true
  }
}

extension Canvas {
  func drawCopySelection() {
    guard let box = copySelection, !box.isEmpty else { return }
    NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
    box.fill()
    let outline = NSBezierPath(rect: box)
    outline.lineWidth = 2 / zoom
    NSColor.white.setStroke()
    outline.stroke()
    outline.setLineDash([5 / zoom, 3 / zoom], count: 2, phase: 0)
    NSColor.controlAccentColor.setStroke()
    outline.stroke()
  }

  func copyPixels(in rect: CGRect) -> CGRect {
    let pixels = CGRect(
      x: rect.minX, y: source.size.height - rect.maxY,
      width: rect.width, height: rect.height
    )
    .applying(CGAffineTransform(scaleX: imageScale, y: imageScale))
    return pixels.integral.intersection(
      CGRect(origin: .zero, size: source.size)
        .applying(CGAffineTransform(scaleX: imageScale, y: imageScale)))
  }
}

extension Editor {
  func copyArea(_ rect: CGRect) {
    // Copy only rendered pixels. Existing privacy masks must travel with the copy.
    guard let image = canvas.renderedImage(framed: false), let tools = PixelTools(image)
    else { info(L("Image too large.")); return }
    applyPixels(
      state.areaMode, tools: tools, selection: canvas.copyPixels(in: rect),
      effect: state.areaEffect)
  }
}

struct AreaProperties: View {
  @ObservedObject var state: EditorState
  private var creating: Bool { state.inspected == nil }
  private var effect: AreaEffect {
    get { state.inspected?.areaCopy?.effect ?? state.areaEffect }
    nonmutating set {
      guard newValue != effect else { return }
      if creating {
        state.areaEffect = newValue
      } else if var mark = state.inspected {
        guard mark.applyAreaEffect(newValue) else { info(L("Image too large.")); return }
        state.editMark { $0 = mark }
        state.objectWillChange.send()
      }
    }
  }

  private var instructions: String {
    switch state.areaMode {
    case .move: L("Leave a small margin. Drag the object to reveal the repaired background.")
    case .erase: L("Drag around an area to fill it with nearby colors.")
    default: L("Drag a box, then drag the copy to place it.")
    }
  }

  var body: some View {
    if creating {
      Picker(L("Action"), selection: $state.areaMode) {
        Text(L("Copy")).tag(PixelAction.copy)
        Text(L("Move")).tag(PixelAction.move)
        Text(L("Erase")).tag(PixelAction.erase)
      }.pickerStyle(.segmented).labelsHidden()
      Text(instructions)
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    if !creating || state.areaMode != .erase {
      Picker(L("Effect"), selection: Binding(get: { effect.style }, set: { effect.style = $0 })) {
        ForEach(AreaEffect.Style.allCases, id: \.self) { style in
          Text(style.title).tag(style)
        }
      }
      if effect.style == .pixelate || effect.style == .blur {
        VStack(spacing: 6) {
          HStack {
            Text(effect.style == .pixelate ? L("Block size") : L("Blur radius"))
            Spacer()
            Text(verbatim: "\(Int(effect.level)) px").monospacedDigit()
          }
          Slider(
            value: Binding(get: { effect.level }, set: { effect.level = $0.rounded() }),
            in: ShapeAppearance.levels, onEditingChanged: state.sliderEditing)
        }
      }
      if !creating {
        Divider()
        Text(L("Drag the handles to resize.")).font(.callout).foregroundStyle(.secondary)
        Button(L("Copy area") + " (C)") { state.choose(.copyArea) }
      }
    }
  }
}
