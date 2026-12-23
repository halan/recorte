import ImageEditing
import SwiftUI

struct ToolOption {
  let label: String
  let tool: AnnotationTool
  var style = AnnotationStyle.standard
}

extension AnnotationTool {
  static let openingTools: [Self] = [
    .select, .rectangle, .ellipse, .line, .arrow, .text, .pixelate,
    .highlight, .counter, .draw, .highlighter,
  ]

  static let drawingTools: [Self] = [
    .copyArea, .arrow, .rectangle, .text, .draw, .highlighter, .counter, .pixelate, .line, .highlight,
  ]

  var presentation: (title: String, symbol: String, shortcut: String) {
    switch self {
    case .arrow: return (L("Arrow"), "arrow.down.left", "a")
    case .rectangle: return (L("Rectangle"), "square", "r")
    case .ellipse: return (L("Ellipse"), "circle", "o")
    case .highlight: return (L("Highlight"), "rectangle.inset.filled", "h")
    case .draw: return (L("Draw"), "pencil", "p")
    case .line: return (L("Line"), "line.diagonal", "l")
    case .counter: return (L("Counter"), "1.circle.fill", "n")
    case .text: return (L("Text"), "a", "t")
    case .copyArea: return (L("Copy area"), "rectangle.on.rectangle", "c")
    case .crop: return (L("Crop & Resize"), "checkerboard.rectangle", "k")
    case .pixelate: return (L("Pixelate"), "square.grid.3x3.fill", "x")
    case .blur: return (L("Blur"), "drop.fill", "u")
    case .spotlight: return (L("Spotlight"), "light.max", "s")
    case .blackout: return (L("Black Out"), "eye.slash.fill", "d")
    case .select: return (L("Select"), "cursorarrow", "v")
    case .highlighter: return (L("Text highlighter"), "highlighter", "m")
    case .image: return (L("Image"), "photo.badge.plus", "")
    }
  }

  var canAlign: Bool {
    [.arrow, .line, .rectangle, .ellipse, .highlight, .text, .counter, .spotlight].contains(self)
  }

  var options: [ToolOption] {
    switch self {
    case .rectangle:
      return [Self.rectangle, .ellipse].map {
        ToolOption(label: $0.presentation.title, tool: $0)
      }
    case .arrow:
      return [
        ToolOption(label: L("Uniform"), tool: .arrow),
        ToolOption(label: L("Tapered"), tool: .arrow, style: .solidArrow),
        ToolOption(label: L("Open head"), tool: .arrow, style: .openArrow),
      ]
    case .text:
      return [
        ToolOption(label: L("Standard Text"), tool: .text),
        ToolOption(label: L("Boxed Text"), tool: .text, style: .boxedText),
        ToolOption(label: L("Monospaced Text"), tool: .text, style: .monospacedText),
      ]
    case .pixelate:
      return [
        ToolOption(label: L("Pixelate"), tool: .pixelate),
        ToolOption(label: L("Blur"), tool: .blur),
        ToolOption(label: L("Black Out"), tool: .blackout),
      ]
    case .highlight:
      return [
        ToolOption(label: L("Highlight"), tool: .highlight),
        ToolOption(label: L("Spotlight"), tool: .spotlight),
      ]
    default: return []
    }
  }
}

extension Editor {
  static func migrateEditorDefaults(_ settings: UserDefaults) {
    if settings.string(forKey: "defaultTool") == "f" {
      settings.set("r", forKey: "defaultTool")
      settings.set(ShapeFill.solid.rawValue, forKey: "shapeFill")
    }
    let name = settings.string(forKey: "arrowStyle") ?? ""
    if ["curvedArrow", "doubleArrow"].contains(name) {
      settings.set(AnnotationStyle.openArrow.rawValue, forKey: "arrowStyle")
      settings.set(name == "doubleArrow", forKey: "doubleEndedArrow")
    }
  }

  func stylePopup(_ tool: AnnotationTool) {
    let menu = NSMenu()
    for option in tool.options {
      let item = menu.addItem(
        withTitle: option.label, action: #selector(styleSelected), keyEquivalent: "")
      item.target = self
      item.representedObject = option
      if tool == .arrow {
        item.image = arrowIcon(option.style)
        item.state = option.style == state.arrowStyle ? .on : .off
      } else if tool == .rectangle {
        item.image = NSImage(systemSymbolName: option.tool.presentation.symbol, accessibilityDescription: nil)
        item.state = option.tool == state.lastShape ? .on : .off
      }
    }
    menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
  }

  @objc private func styleSelected(_ sender: NSMenuItem) {
    if let option = sender.representedObject as? ToolOption { applyStyle(option) }
  }

  func applyStyle(_ option: ToolOption) {
    if option.tool == .arrow {
      state.arrowStyle = option.style
      if let i = canvas.arrowIndex {
        if canvas.marks[i].style != option.style {
          canvas.updateArrow { $0.style = option.style }
        }
        makeFirstResponder(canvas)
        return
      }
      canvas.arrowStyle = option.style
      UserDefaults.standard.set(option.style.rawValue, forKey: "arrowStyle")
    }
    if option.tool == .text { canvas.textStyle = option.style }
    if option.tool.isMask && state.showingMasks {
      setMaskStyle(option.tool)
    } else {
      choose(option.tool)
    }
  }
}
