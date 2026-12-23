import Capture
import SwiftUI

extension RulerFormat {
  static var current: Self {
    let d = UserDefaults.standard
    return Self(
      unit: Unit(rawValue: d.string(forKey: "rulerUnits") ?? "") ?? .both,
      copy: Copy(rawValue: d.string(forKey: "rulerCopy") ?? "") ?? .label,
      ratio: d.bool(forKey: "rulerRatio"))
  }
}

enum RulerPreferences {
  static let primary = 0xFF2E57, alternate = 0xFFD60A, guides = 0x0B85FF
  static func threshold(_ level: RulerTolerance, defaults: UserDefaults = .standard) -> Int {
    let value = defaults.object(forKey: "threshold.\(level.rawValue)") as? Int ?? level.rawValue
    return min(127, max(0, value))
  }
  static func color(_ rgb: Int) -> NSColor {
    NSColor(
      srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
      blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }
  static func packed(_ color: Color) -> Int {
    guard let c = NSColor(color).usingColorSpace(.sRGB) else { return primary }
    return (Int((c.redComponent * 255).rounded()) << 16)
      | (Int((c.greenComponent * 255).rounded()) << 8) | Int((c.blueComponent * 255).rounded())
  }
  static func ink(_ key: String, fallback: Int) -> NSColor {
    color(UserDefaults.standard.object(forKey: key) as? Int ?? fallback)
  }
  static func contrast(_ first: NSColor, _ second: NSColor, on background: NSColor) -> NSColor {
    func luminance(_ c: NSColor) -> CGFloat {
      let rgb = c.usingColorSpace(.sRGB) ?? .white
      func linear(_ v: CGFloat) -> CGFloat {
        v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722
        * linear(rgb.blueComponent)
    }
    let bg = luminance(background) + 0.05
    func score(_ color: NSColor) -> CGFloat {
      let value = luminance(color) + 0.05
      return max(value, bg) / min(value, bg)
    }
    return score(first) >= score(second) ? first : second
  }
}

struct RulerSettings: View {
  @AppStorage("rulerSnap") var snap = true
  @AppStorage("rulerGuideSnap") var guides = true
  @AppStorage("rulerAreaSnap") var areas = true
  @AppStorage(RegionView.letterBoundsKey) var bounds = true
  @AppStorage("rulerTolerance") var level = RulerTolerance.medium.rawValue
  @AppStorage("rulerUnits") var units = RulerFormat.Unit.both
  @AppStorage("rulerCopy") var copy = RulerFormat.Copy.label
  @AppStorage("rulerRatio") var ratio = false
  @AppStorage("rulerPrimary") var primary = RulerPreferences.primary
  @AppStorage("rulerAlternate") var alternate = RulerPreferences.alternate
  @AppStorage("rulerGuides") var guideInk = RulerPreferences.guides
  @AppStorage("rulerContrast") var contrast = false
  @AppStorage("rulerDarkPreview") private var dark = false
  @State private var expanded = false
  private var format: RulerFormat { RulerFormat(unit: units, copy: copy, ratio: ratio) }
  private func color(_ key: Binding<Int>) -> Binding<Color> {
    Binding(
      get: { Color(nsColor: RulerPreferences.color(key.wrappedValue)) },
      set: { key.wrappedValue = RulerPreferences.packed($0) })
  }
  @AppStorage("rulerSettingsPage") var page = 0
  var body: some View {
    VStack(spacing: 12) {
      Picker(L("Screen Ruler"), selection: $page) {
        Text(L("Snapping")).tag(0)
        Text(L("Units and clipboard")).tag(1)
        Text(L("Appearance")).tag(2)
      }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20)
      HStack {
        RulerSample(
          straight: bounds, dark: dark, primary: primary, alternate: alternate, guide: guideInk,
          contrast: contrast, format: format, tolerance: RulerTolerance(rawValue: level) ?? .medium)
        Toggle(L("Dark preview"), isOn: $dark).toggleStyle(.checkbox)
      }
      .padding(.horizontal, 20)
      Form {
        if page == 0 {
          Section {
            Toggle(L("Snap to edges (G)"), isOn: $snap)
            Toggle(L("Snap to guides"), isOn: $guides)
            Toggle(L("Snap to measured areas"), isOn: $areas)
            Toggle(L("Use straight letter bounds"), isOn: $bounds)
            Text(L("Turn off to follow the letter contour at the pointer.")).font(.caption)
              .foregroundStyle(.secondary)
            Picker(L("Default tolerance"), selection: $level) {
              ForEach(RulerTolerance.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
            }
            DisclosureGroup(L("Adjust tolerance"), isExpanded: $expanded) {
              ForEach(RulerTolerance.allCases, id: \.rawValue) { ThresholdRow(level: $0) }
            }
            Button(L("Restore defaults")) {
              snap = true
              guides = true
              areas = true
              bounds = true
              level = RulerTolerance.medium.rawValue
              for item in RulerTolerance.allCases {
                UserDefaults.standard.removeObject(forKey: "threshold.\(item.rawValue)")
              }
            }
          }
        } else if page == 1 {
          Section {
            Picker(L("Units"), selection: $units) {
              Text("px + pt").tag(RulerFormat.Unit.both)
              Text("px").tag(RulerFormat.Unit.pixels)
              Text("pt").tag(RulerFormat.Unit.points)
              Text(L("Rounded points")).tag(RulerFormat.Unit.rounded)
            }
            Toggle(L("Show aspect ratio"), isOn: $ratio)
            Picker(L("Copy format"), selection: $copy) {
              ForEach(RulerFormat.Copy.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            let size = CGSize(width: 12.5, height: 20)
            LabeledContent("2×", value: format.label(size, scale: 2))
            LabeledContent("⌘C") {
              Text(verbatim: format.clipboard(size, scale: 2)).monospaced().textSelection(.enabled)
            }
            Text(L("CSS and Sass use logical pixels unless px is selected.")).font(.caption)
              .foregroundStyle(.secondary)
            Button(L("Restore defaults")) {
              units = .both
              copy = .label
              ratio = false
            }
          }
        } else {
          Section {
            ColorPicker(L("Measurements"), selection: color($primary), supportsOpacity: false)
            ColorPicker(L("Alternate color"), selection: color($alternate), supportsOpacity: false)
            ColorPicker(L("Guides"), selection: color($guideInk), supportsOpacity: false)
            Toggle(L("Automatic contrast"), isOn: $contrast)
            Button(L("Restore defaults")) {
              primary = RulerPreferences.primary
              alternate = RulerPreferences.alternate
              guideInk = RulerPreferences.guides
              contrast = false
              dark = false
            }
          }
        }
      }.formStyle(.grouped).id(page)
    }
  }
}

private struct ThresholdRow: View {
  let level: RulerTolerance
  @AppStorage var value: Int
  init(level: RulerTolerance) {
    self.level = level
    _value = AppStorage(wrappedValue: level.rawValue, "threshold.\(level.rawValue)")
  }
  var body: some View {
    HStack {
      Text(level.title).frame(width: 78, alignment: .leading)
      Slider(
        value: Binding(
          get: { Double(value) },
          set: { newValue in
            let levels = RulerTolerance.allCases
            let index = levels.firstIndex(of: level)!
            let low = index > 0 ? RulerPreferences.threshold(levels[index - 1]) + 1 : 0
            let high =
              index < levels.count - 1 ? RulerPreferences.threshold(levels[index + 1]) - 1 : 127
            value = min(high, max(low, Int(newValue)))
          }), in: 0...127, step: 1)
      Text(verbatim: String(value)).monospacedDigit().frame(width: 32)
    }
  }
}
extension RulerTolerance {
  var title: String {
    switch self {
    case .zero: return L("Zero")
    case .low: return L("Low")
    case .medium: return L("Medium tolerance")
    case .high: return L("High")
    }
  }
}
extension RulerFormat.Copy {
  var title: String {
    switch self {
    case .label: return L("As displayed")
    case .dimensions: return L("W × H")
    case .widthFirst: return L("W, H")
    case .heightFirst: return L("H, W")
    case .css: return "CSS · " + L("W, H")
    case .cssHeight: return "CSS · " + L("H, W")
    case .sass: return "Sass · " + L("W, H")
    case .sassHeight: return "Sass · " + L("H, W")
    }
  }
}

/// Measure an actual pair of glyphs with the same engine as the live ruler.
private struct RulerSample: View {
  let straight: Bool
  let dark: Bool
  let primary: Int
  let alternate: Int
  let guide: Int
  let contrast: Bool
  let format: RulerFormat
  let tolerance: RulerTolerance
  var body: some View {
    Image(nsImage: render()).frame(width: 260, height: 60)
      .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityLabel(L("Screen Ruler"))
  }
  private func render() -> NSImage {
    let size = CGSize(width: 260, height: 60)
    let background = dark ? NSColor.black : NSColor.white
    let base = RulerPreferences.color(primary)
    let ink =
      contrast
      ? RulerPreferences.contrast(base, RulerPreferences.color(alternate), on: background) : base
    let attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 22), .foregroundColor: dark ? NSColor.white : NSColor.black,
    ]
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 520, pixelsHigh: 120, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
    NSGraphicsContext.saveGraphicsState()

    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: 2, y: 2)
    background.setFill()
    CGRect(origin: .zero, size: size).fill()
    ("Recorte" as NSString).draw(at: CGPoint(x: 15, y: 17), withAttributes: attributes)
    ("Y" as NSString).draw(at: CGPoint(x: 186, y: 17), withAttributes: attributes)
    NSGraphicsContext.restoreGraphicsState()
    let result = NSImage(size: size)
    result.lockFocus()
    defer { result.unlockFocus() }
    rep.draw(in: CGRect(origin: .zero, size: size))
    let y: CGFloat = 29
    if let image = rep.cgImage,
      let map = EdgeMap(
        image, width: size.width, rulerTolerance: tolerance, useLetterBounds: straight,
        threshold: RulerPreferences.threshold(tolerance)),
      let gap = map.measurement(at: CGPoint(x: 130, y: y))?.horizontal
    {
      let rect = CGRect(
        x: CGFloat(gap.lower) / 2, y: 17, width: CGFloat(gap.length) / 2, height: 26)
      ink.withAlphaComponent(0.18).setFill()
      rect.fill()
      ink.setStroke()
      NSBezierPath(rect: rect).stroke()
      RulerPreferences.color(guide).setFill()
      CGRect(x: 0, y: y, width: size.width, height: 0.5).fill()
      let title =
        format.label(CGSize(width: map.points(gap.length), height: 0), scale: map.scale) as NSString
      let style: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium),
        .foregroundColor: dark ? NSColor.white : NSColor.black,
      ]
      title.draw(
        at: CGPoint(x: rect.midX - title.size(withAttributes: style).width / 2, y: 18),
        withAttributes: style)
    }
    return result
  }
}
