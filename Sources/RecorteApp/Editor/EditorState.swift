import Combine
import ImageEditing
import SwiftUI

@MainActor
final class EditorState: ObservableObject {
  weak var editor: Editor?
  @Published var scrollEdit: ScrollReviewModel?
  @Published private(set) var selected = AnnotationTool.arrow
  @Published var grid = CompositionGrid.off {
    didSet { editor?.canvas.grid = grid }
  }
  @Published var privacy: EditorPrivacy? {
    didSet { observeScan(privacy?.scan) }
  }
  private(set) var observedScan: PrivacyScan?
  private var scanUpdates: AnyCancellable?

  // Observing a scan must never apply masks or put an export on hold.
  func observeScan(_ scan: PrivacyScan?) {
    observedScan = scan
    scanUpdates = scan?.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    objectWillChange.send()
  }

  var privacyIndicator: PrivacyIndicator {
    guard let canvas else { return .none }
    let scan = observedScan
    return PrivacyIndicator.resolve(
      detections: scan?.findings.map(\.rect) ?? [],
      pixelSize: scan.map { CGSize(width: $0.source.width, height: $0.source.height) } ?? .zero,
      canvasSize: canvas.source.size,
      masks: canvas.marks.compactMap { $0.tool.isMask ? $0.extent : nil },
      failed: scan?.failed == true)
  }
  @Published var masks = MaskControls()
  @Published var compactToolbar = false
  private(set) var lastShape = AnnotationTool.rectangle
  private(set) var lastMask = AnnotationTool.blackout
  var showingMasks: Bool { selected.isMask || (selected == .select && masks.count > 0) }

  @Published var markerMode = MarkerMode.text { didSet { prepareMarker() } }
  @Published var locatingText = false
  private var drawingInk = (color: Color(nsColor: .systemRed), thickness: 1.0)
  private var markerInk = (color: Color(.sRGB, red: 1, green: 0.88, blue: 0.02), thickness: 1.0)
  var markerColor: Color { selected == .highlighter ? color : markerInk.color }

  func select(_ tool: AnnotationTool) {
    if selected != .highlighter && tool == .highlighter {
      drawingInk = (color, thickness)
      (color, thickness) = markerInk
    } else if selected == .highlighter && tool != .highlighter {
      markerInk = (color, thickness)
      (color, thickness) = drawingInk
    }
    if tool.group == .rectangle { lastShape = tool }
    if tool.isMask {
      lastMask = tool
      sidebar = false
      objects = false
      inspectorVisible = true
    }
    selected = tool
    if tool == .highlighter { prepareMarker() }
  }

  private func prepareMarker() {
    guard let canvas = editor?.canvas else { return }
    canvas.marker.mode = markerMode
    canvas.marker.prepare(canvas.source) { [weak self] loading in self?.locatingText = loading }
  }

  @Published var arrowStyle = AnnotationStyle.standard
  @Published private(set) var inspectingArrow = false
  private var synchronizing = false
  @Published var color = Color(nsColor: .systemRed) {
    didSet {
      let ink = NSColor(color)
      if inspected == nil && !synchronizing { editor?.canvas.ink = ink }
      if !synchronizing && color != oldValue {
        editMark { $0.color = ink }
      }
    }
  }
  @Published var thickness = 1.0 {
    didSet {
      if inspected == nil && !synchronizing { editor?.canvas.weight = thickness }
      if !synchronizing && thickness != oldValue {
        editMark { $0.weight = thickness }
      }
    }
  }
  @Published var sidebar = false
  @Published var inspectorVisible = true
  @Published var objects = false
  @Published var areaMode = PixelAction.copy
  @Published var areaEffect = AreaEffect()
  @Published var comparing = false {
    didSet {
      editor?.canvas.finishText()
      editor?.canvas.comparing = comparing
    }
  }

  var canvas: Canvas? { editor?.canvas }
  var inspected: Mark? {
    guard let canvas, let index = canvas.selected, canvas.marks.indices.contains(index) else {
      return nil
    }
    return canvas.marks[index]
  }
  var activeTool: AnnotationTool {
    if showingMasks { return masks.effect ?? (selected.isMask ? selected : lastMask) }
    return inspected?.tool ?? selected
  }
  var maskCount: Int { canvas?.marks.filter { $0.tool.isMask }.count ?? 0 }

  func inspectSelection() {
    guard let canvas else { return }
    let mark = inspected
    canvas.adjustingProperty = false
    inspectingArrow = mark?.tool == .arrow
    arrowStyle = inspectingArrow ? mark?.style ?? .standard : canvas.arrowStyle
    synchronizing = true
    color = Color(nsColor: mark?.color ?? canvas.ink)
    thickness = Double(mark?.weight ?? canvas.weight)
    synchronizing = false
    objectWillChange.send()
  }

  func editMark(_ change: (inout Mark) -> Void) {
    guard let canvas, let index = canvas.selected, canvas.marks.indices.contains(index) else {
      return
    }
    canvas.checkpoint()
    change(&canvas.marks[index])
    canvas.needsDisplay = true
  }

  @Published private var drawingFill = ShapeAppearance(
    style:
      ShapeFill(rawValue: UserDefaults.standard.string(forKey: "shapeFill") ?? "") ?? .outline)
  var shapeFill: ShapeAppearance {
    get { inspected?.fill ?? drawingFill }
    set {
      guard newValue != shapeFill else { return }
      if let mark = inspected, mark.tool.group == .rectangle {
        editMark { $0.fill = newValue }
      } else {
        drawingFill = newValue
      }
    }
  }

  func chooseShape(_ shape: AnnotationTool) {
    guard shape.group == .rectangle else { return }
    if let mark = inspected, mark.tool.group == .rectangle {
      if mark.tool != shape { editMark { $0.tool = shape } }
    } else {
      choose(shape)
    }
  }

  func sliderEditing(_ active: Bool) {
    guard let canvas, !active || canvas.selected != nil else { return }
    if active && !canvas.adjustingProperty { canvas.checkpoint() }
    canvas.adjustingProperty = active
  }

  func selectObject(_ index: Int) {
    guard let editor, let canvas, canvas.marks.indices.contains(index) else { return }
    let keepList = objects
    editor.choose(.select)
    objects = keepList
    if canvas.marks[index].tool.isMask {
      canvas.selectMasks([index])
    } else {
      canvas.selected = index
    }
    canvas.needsDisplay = true
  }

  func removeSelection() {
    guard !comparing, let canvas else { return }
    let indices = canvas.selected.map { [$0] } ?? canvas.selectedMasks
    guard !indices.isEmpty, indices.allSatisfy(canvas.marks.indices.contains) else { return }
    canvas.checkpoint()
    canvas.clearSelection()
    let hasImage = indices.contains { canvas.marks[$0].tool == .image }
    for i in indices.reversed() { canvas.marks.remove(at: i) }
    if hasImage { canvas.fitImages() }
    canvas.needsDisplay = true
    editor?.makeFirstResponder(canvas)
  }

  @Published var zoom = 100
  @Published var copied = false
  @Published var backdrop = Backdrop(palette: 5, padding: 0, radius: 0, shadow: 0) {
    didSet {
      editor?.canvas.backdrop = backdrop
      editor?.layoutDocument()
    }
  }
  func choose(_ id: AnnotationTool) { editor?.choose(id) }
}
