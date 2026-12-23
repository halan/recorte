import ImageEditing
import SwiftUI

enum PixelAction {
  case inspect, copy, erase, move, simplify
  var title: String {
    switch self {
    case .copy: L("Copy area")
    case .inspect: L("Design Inspector")
    case .erase: L("Erase")
    case .move: L("Move")
    case .simplify: L("Simplify")
    }
  }

  @MainActor func layers(
    tools: PixelTools, selection: CGRect, scale: CGFloat,
    effect: AreaEffect = AreaEffect()
  ) -> [Mark]? {
    guard self != .inspect else { return nil }
    let rect = self == .move ? tools.moveBounds(in: selection) : selection.integral.intersection(tools.bounds)
    guard !rect.isEmpty else { return nil }
    let a = CGPoint(x: rect.minX / scale, y: (tools.bounds.height - rect.maxY) / scale)
    let b = CGPoint(x: rect.maxX / scale, y: (tools.bounds.height - rect.minY) / scale)
    func layer(_ image: CGImage) -> Mark {
      Mark(tool: .image, a: a, b: b, effect: NSImage(cgImage: image, size: image.pointSize(at: scale)))
    }
    var result: [Mark] = []
    if self != .copy {
      guard let patch = self == .simplify ? tools.simplified(rect) : tools.repair(rect)
      else { return nil }
      var repair = layer(patch)
      repair.replacesPixels = true
      result.append(repair)
    }
    if self == .copy || self == .move {
      guard let object = tools.image.cropping(to: rect) else { return nil }
      var copy = layer(object)
      copy.areaCopy = AreaCopy()
      guard copy.applyAreaEffect(effect) else { return nil }
      result.append(copy)
    }
    return result
  }
}

struct PixelPanel: View {
  let tools: PixelTools
  let scale: CGFloat
  @State var selection: CGRect
  @State var mode = PixelAction.inspect
  @State private var hover: CGPoint?
  @State private var copied = false
  @State private var cssCopied = false
  let finish: (PixelAction?, CGRect) -> Void
  private var box: CGRect { selection.integral.intersection(tools.bounds) }
  private var details: String {
    tools.inspect(hover ?? CGPoint(x: box.midX, y: box.midY), selection: box, scale: scale)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Picker(L("Tools"), selection: $mode) {
        ForEach([PixelAction.inspect, .copy, .simplify], id: \.self) { Text($0.title).tag($0) }
      }.pickerStyle(.segmented).labelsHidden()
      GeometryReader { proxy in
        let fit = min(proxy.size.width / tools.bounds.width, proxy.size.height / tools.bounds.height)
        Image(decorative: tools.image, scale: 1).resizable().interpolation(.none)
          .frame(width: tools.bounds.width * fit, height: tools.bounds.height * fit)
          .overlay(alignment: .topLeading) {
            Rectangle().strokeBorder(.white, lineWidth: 3)
              .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 2))
              .frame(width: box.width * fit, height: box.height * fit)
              .offset(x: box.minX * fit, y: box.minY * fit)
          }
          .onContinuousHover { phase in
            if case let .active(p) = phase {
              hover = CGPoint(x: p.x / fit, y: p.y / fit)
              copied = false
            }
          }
          .gesture(
            DragGesture(minimumDistance: 0).onChanged { drag in
              let a = drag.startLocation, b = drag.location
              let rect = CGRect(
                x: min(a.x, b.x) / fit, y: min(a.y, b.y) / fit,
                width: max(1, abs(b.x - a.x) / fit), height: max(1, abs(b.y - a.y) / fit)
              )
              .integral.intersection(tools.bounds)
              if !rect.isEmpty { selection = rect; hover = nil; copied = false }
            }
          )
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }.background(.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
      HStack {
        coordinate("X", \.origin.x, min: 0, max: tools.bounds.width - box.width)
        coordinate("Y", \.origin.y, min: 0, max: tools.bounds.height - box.height)
        coordinate(L("Width"), \.size.width, min: 1, max: tools.bounds.width - box.minX)
        coordinate(L("Height"), \.size.height, min: 1, max: tools.bounds.height - box.minY)
        Button(L("Reset")) {
          selection = tools.bounds; hover = nil; copied = false
        }
      }
      HStack(alignment: .top, spacing: 20) {
        Text(verbatim: details).font(.system(.callout, design: .monospaced))
          .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        Text(
          mode == .copy
            ? L("Drag to select an area. Adjust the copy in Properties.")
            : L("Drag a box. Hover to sample color and contrast against its top left.")
        )
        .foregroundStyle(.secondary).frame(width: 210, alignment: .leading)
      }.frame(height: 78)
      HStack {
        Button(copied ? L("Copied") : L("Copy")) {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(details, forType: .string)
          cssCopied = false
          copied = true
        }
        if mode == .inspect {
          Button(cssCopied ? L("Copied") : L("Copy") + " CSS ≈") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(tools.css(in: box, scale: scale), forType: .string)
            cssCopied = true
            copied = false
          }
        }
        Spacer()
        Button(L("Close")) { finish(nil, box) }.keyboardShortcut(.cancelAction)
        if mode != .inspect {
          Button(mode.title) { finish(mode, box) }.keyboardShortcut(.defaultAction)
        }
      }
    }.onChange(of: selection) { cssCopied = false }.padding(20).frame(
      minWidth: 610, idealWidth: 720, minHeight: 440, idealHeight: 560)
  }

  private func coordinate(
    _ label: String, _ path: WritableKeyPath<CGRect, CGFloat>,
    min: CGFloat, max: CGFloat
  ) -> some View {
    HStack {
      Text(label)
      TextField(
        label,
        value: Binding(
          get: { Int(selection[keyPath: path]) },
          set: { value in
            selection[keyPath: path] = Swift.max(min, Swift.min(max, CGFloat(value)))
            hover = nil
            copied = false
          }), format: .number.grouping(.never)
      ).labelsHidden().frame(width: 56)
    }
  }
}

extension Editor {
  func pixelPanel() {
    guard let image = canvas.renderedImage(framed: false), let tools = PixelTools(image)
    else { info(L("Image too large.")); return }
    let sheet = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 720, height: 560),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    sheet.title = L("Pixel tools")
    sheet.contentMinSize = CGSize(width: 610, height: 440)
    sheet.contentView = NSHostingView(
      rootView: PixelPanel(
        tools: tools, scale: canvas.imageScale,
        selection: tools.bounds
      ) { [weak self, weak sheet] action, rect in
        guard let self, let sheet else { return }
        self.endSheet(sheet)
        if let action { self.applyPixels(action, tools: tools, selection: rect) }
      })
    beginSheet(sheet)
  }

  func applyPixels(
    _ action: PixelAction, tools: PixelTools, selection: CGRect,
    effect: AreaEffect = AreaEffect()
  ) {
    guard
      let marks = action.layers(
        tools: tools, selection: selection, scale: canvas.imageScale,
        effect: effect)
    else { info(L("Check the overlap and image dimensions.")); return }
    canvas.checkpoint()
    choose(.select)
    if action == .copy || action == .move {
      state.sidebar = false
      state.inspectorVisible = true
      layoutInspector()
    }
    canvas.marks.append(contentsOf: marks)
    canvas.selected = canvas.marks.count - 1
    canvas.needsDisplay = true
    makeFirstResponder(canvas)
  }

  func comparePixels(_ image: CGImage) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let other = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let lhs = PixelTools(image), let rhs = PixelTools(other), let result = lhs.diff(rhs)
    else { info(L("Choose an image with the same pixel dimensions.")); return }
    info(L("%ld changed pixels", result.changed))
    if result.changed > 0 {
      modified(NSImage(cgImage: result.image, size: result.image.pointSize(at: canvas.imageScale)))
    }
  }
}
