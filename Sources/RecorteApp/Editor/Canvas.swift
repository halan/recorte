import AppKit
import ImageEditing

final class Canvas: NSView, NSTextFieldDelegate {
  private(set) var source: NSImage { didSet { repairPreview = nil } }
  private var repairPreview: (end: Int, arrow: Int?, zoom: CGFloat, image: CGImage)?
  private let maskRenderer = MaskTileRenderer()
  private let shapeRenderer = ShapeFillRenderer()
  var scrollMetadata: ScrollMetadata?
  var originalFrame: CGRect?
  var expandsImages = UserDefaults.standard.object(forKey: "expandImageCanvas") as? Bool ?? true
  var dropHint: ScreenshotPlacement? { didSet { needsDisplay = true } }
  private var resizeCorner: ImageCorner?
  var coverage = MaskCoverage()
  struct Snapshot {
    let coverage: MaskCoverage
    let originalFrame: CGRect?
    let source: NSImage
    let marks: [Mark]
    let scroll: ScrollMetadata?

    var imageCosts: [ObjectIdentifier: Int] {
      var costs = [ObjectIdentifier: Int]()
      for image in [source] + marks.compactMap(\.effect) + marks.compactMap({ $0.areaCopy?.original }) {
        let key = ObjectIdentifier(image)
        guard costs[key] == nil else { continue }
        costs[key] = image.representations.reduce(0) { cost, rep in
          cost + max(0, rep.pixelsWide) * max(0, rep.pixelsHigh) * 4
        }
      }
      return costs
    }
  }
  var snapshot: Snapshot {
    Snapshot(
      coverage: coverage, originalFrame: originalFrame, source: source, marks: marks, scroll: scrollMetadata)
  }

  func replaceScroll(_ metadata: ScrollMetadata?, image: NSImage) {
    source = image
    coverage = MaskCoverage()
    originalFrame = nil
    maskRenderer.reset()
    shapeRenderer.reset()
    scrollMetadata = metadata
    marker = MarkerTool()
    if let tracking = masks.tracking { removeTrackingArea(tracking) }
    let previous = masks
    masks = MaskTool()
    masks.changed = previous.changed
    masks.snap = previous.snap
    updateTrackingAreas()
    clearSelection()
    needsDisplay = true
    documentChanged?()
  }
  var onCrop: ((NSImage) -> Void)?
  var grid = CompositionGrid.off { didSet { needsDisplay = true } }
  var gridFrame: CGRect {
    guard tool == .crop, let crop = marks.last, crop.tool == .crop else {
      return tool == .crop ? area : paper
    }
    return crop.extent.applying(
      CGAffineTransform(translationX: area.minX, y: area.minY)
        .scaledBy(x: zoom, y: zoom)
    ).intersection(area)
  }
  var documentChanged: (() -> Void)?
  var marks = [Mark]() {
    didSet {
      if let cache = repairPreview,
        !marks.prefix(cache.end).elementsEqual(oldValue.prefix(cache.end))
          || marks.filter({ $0.tool.isMask }).map(\.extent)
            != oldValue.filter({ $0.tool.isMask }).map(\.extent)
      {
        repairPreview = nil
      }
      if !marks.contains(where: { $0.filterLevel != nil }) { maskRenderer.reset() }
      if !dragging { documentChanged?() }
    }
  }
  var comparing = false { didSet { needsDisplay = true } }
  var adjustingProperty = false
  var arrowBend: CGFloat = 0

  var copySelection: CGRect?
  var tool = AnnotationTool.arrow {
    didSet {
      if oldValue == .copyArea { copySelection = nil; dragging = false }
    }
  }
  var weight: CGFloat = 1
  var ink = NSColor.systemRed
  private(set) var marker = MarkerTool()
  private(set) var masks = MaskTool()
  var history = EditHistory<Snapshot>(costLimit: 256 * 1024 * 1024) { $0.imageCosts }
  var selectionChanged: (() -> Void)?
  var selected: Int? {
    didSet { selectionChanged?() }
  }
  private var editingGrip: ArrowGrip?
  var anchor = CGPoint.zero
  var arrowStyle = AnnotationStyle.standard
  var textStyle = AnnotationStyle.standard
  func checkpoint() {
    if !adjustingProperty { history.checkpoint(snapshot) }
  }
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { tool == .arrow || tool == .select }
  override func keyDown(with e: NSEvent) {
    if comparing {
      (window as? Editor)?.state.comparing = false
      return
    }
    if tool == .copyArea, e.keyCode == 53 {
      dragging = false
      copySelection = nil
      needsDisplay = true
      return
    }
    if handleMaskKey(e) { return }
    if let i = selected, marks.indices.contains(i) {
      switch e.keyCode {
      case 51, 117:
        checkpoint()
        let image = marks.remove(at: i).tool == .image
        selected = nil
        if image { fitImages() }
      case 53: selected = nil
      case 123...126:
        let delta: CGFloat = e.modifierFlags.contains(.shift) ? 10 : 1
        checkpoint()
        let dx: CGFloat = e.keyCode == 123 ? -delta : e.keyCode == 124 ? delta : 0
        let dy: CGFloat = e.keyCode == 125 ? -delta : e.keyCode == 126 ? delta : 0
        if marks[i].tool == .image {
          moveImage(i, to: marks[i].extent.offsetBy(dx: dx, dy: dy))
          fitImages()
        } else {
          marks[i].translate(dx, dy)
        }
      default:
        super.keyDown(with: e)
        return
      }
      needsDisplay = true
    } else {
      super.keyDown(with: e)
    }
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let old = masks.tracking { removeTrackingArea(old) }
    let region = NSTrackingArea(
      rect: .zero,
      options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
      owner: self)
    addTrackingArea(region)
    masks.tracking = region
  }
  override func magnify(with event: NSEvent) {
    guard !dragging, let editor = window as? Editor else { return }
    editor.pinch(event.magnification, at: event.locationInWindow)
  }
  override func mouseMoved(with event: NSEvent) {
    if tool == .copyArea { NSCursor.crosshair.set(); return }
    if tool == .select, let image = selectedImage {
      if imageCorner(at: point(event)) != nil {
        NSCursor.crosshair.set()
      } else if image.contains(point(event)) {
        NSCursor.openHand.set()
      } else {
        NSCursor.arrow.set()
      }
      return
    }
    if tool == .select, arrowGrip(at: point(event)) != nil {
      NSCursor.crosshair.set()
      return
    }
    maskHover(point(event), modifiers: event.modifierFlags)
  }
  override func mouseExited(with event: NSEvent) {
    guard !dragging, tool.isMask else { return }
    masks.lastPoint = nil
    masks.target = nil
    publishMasks()
  }
  override func flagsChanged(with event: NSEvent) {
    if dragging && (tool.canAlign || dragOriginal != nil) && masks.gesture == nil {
      mouseDragged(with: event)
      return
    }
    guard let position = masks.lastPoint, tool.isMask else { return }
    if dragging {
      dragMask(position, modifiers: event.modifierFlags)
    } else {
      maskHover(position, modifiers: event.modifierFlags)
    }
  }

  override func resetCursorRects() { addCursorRect(area, cursor: .crosshair) }
  init(_ image: NSImage) {
    source = image
    super.init(frame: .zero)
    registerForDraggedTypes([.fileURL, .png, .tiff])
  }
  required init?(coder: NSCoder) { fatalError() }
  var backdrop = Backdrop(palette: 5, padding: 0, radius: 0, shadow: 0)
  var zoom: CGFloat = 1
  var pad: CGFloat { min(source.size.width, source.size.height) * backdrop.padding / 100 }
  var paperSize: CGSize {
    CGSize(width: source.size.width + 2 * pad, height: source.size.height + 2 * pad)
  }
  var paper: CGRect {
    CGRect(
      x: (bounds.width - paperSize.width * zoom) / 2,
      y: (bounds.height - paperSize.height * zoom) / 2, width: paperSize.width * zoom,
      height: paperSize.height * zoom)
  }
  var area: NSRect {
    CGRect(
      x: paper.minX + pad * zoom * CGFloat(backdrop.alignment % 3),
      y: paper.minY + pad * zoom * CGFloat(2 - backdrop.alignment / 3),
      width: source.size.width * zoom, height: source.size.height * zoom)
  }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.underPageBackgroundColor.setFill()
    dirtyRect.fill()
    NSColor.labelColor.withAlphaComponent(0.14).setFill()
    for y in stride(from: floor(dirtyRect.minY / 16) * 16, through: dirtyRect.maxY, by: 16) {
      for x in stride(from: floor(dirtyRect.minX / 16) * 16, through: dirtyRect.maxX, by: 16) {
        CGRect(x: x, y: y, width: 1.5, height: 1.5).fill()
      }
    }
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }
    let r = area
    ctx.saveGState()
    ctx.setShadow(
      offset: CGSize(width: 0, height: -2), blur: 6,
      color: NSColor.black.withAlphaComponent(0.23).cgColor)
    NSColor.textBackgroundColor.setFill()
    paper.fill()
    ctx.restoreGState()
    ctx.saveGState()
    paper.clip()
    if backdrop.palette == 5 && backdrop.wallpaper == nil {
      let visible = dirtyRect.intersection(paper)
      if !visible.isNull {
        NSColor(white: 0.20, alpha: 1).setFill()
        visible.fill()
        NSColor(white: 0.28, alpha: 1).setFill()
        for y in Int(visible.minY / 10)...Int(visible.maxY / 10) {
          for x in Int(visible.minX / 10)...Int(visible.maxX / 10) where (x + y) % 2 == 0 {
            CGRect(x: x * 10, y: y * 10, width: 10, height: 10).fill()
          }
        }
      }
    }
    backdrop.drawBackground(ctx, frame: paper)
    backdrop.drawContent(ctx, rect: r) {
      ctx.translateBy(x: r.minX, y: r.minY)
      ctx.scaleBy(x: zoom, y: zoom)
      drawPreview(in: ctx)
      if comparing { return }
      drawCopySelection()
      drawMaskOverlay()
      drawAlignment()
      if let i = selected, marks.indices.contains(i), marks[i].tool != .arrow, marks[i].tool != .image {
        let box = hitBox(marks[i])
        let outline = marks[i].tool == .ellipse ? NSBezierPath(ovalIn: box) : NSBezierPath(rect: box)
        outline.lineWidth = 1.5 / zoom
        NSColor.controlAccentColor.setStroke()
        outline.stroke()
      }
    }
    ctx.restoreGState()
    if !comparing {
      grid.draw(in: gridFrame)
      drawImageControls(ctx)
    }
  }
  func drawPreview(in context: CGContext) {
    let rect = CGRect(origin: .zero, size: source.size)
    // Scale the repaired pixels once. Filtering the source and its patch separately
    // leaks the old edge through the patch at fractional zoom. Keep later objects live.
    if !comparing, let last = marks.lastIndex(where: \.replacesPixels) {
      let end = last + 1
      let arrow = arrowIndex.flatMap { $0 < end ? $0 : nil }
      if repairPreview?.end != end || repairPreview?.arrow != arrow
        || (arrow != nil && repairPreview?.zoom != zoom)
      {
        repairPreview = nil
        if let image = renderContent(includingMasks: false, previewEnd: end) {
          repairPreview = (end, arrow, zoom, image)
        }
      }
      if let cache = repairPreview {
        context.draw(cache.image, in: rect)
        paint(showArrowHandles: true, range: end..<marks.count)
        return
      }
    }
    source.draw(in: rect)
    if comparing {
      for mark in marks where mark.hasFilteredFill { drawFilteredShape(mark) }
      paintMasks()
      return
    }
    paint(showArrowHandles: true)
  }

  private func drawFilteredShape(_ mark: Mark, above images: [ShapeFillRenderer.ImageLayer] = []) {
    shapeRenderer.draw(
      mark, source: source, masks: marks.filter { $0.tool.isMask }.map(\.extent),
      images: images)
  }
  func paint(includingMasks: Bool = true, showArrowHandles: Bool = false, range: Range<Int>? = nil) {
    // Opaque redactions must remain above cached blur and pixelation layers.
    for i in range ?? marks.indices where !marks[i].tool.isMask && i != editingIndex {
      let mark = marks[i]
      if mark.hasFilteredFill {
        drawFilteredShape(mark, above: marks[..<i].compactMap(ShapeFillRenderer.ImageLayer.init))
      } else if showArrowHandles && i == arrowIndex {
        mark.drawArrow(baseStroke, selectedAt: zoom)
      } else {
        mark.draw(baseStroke)
      }
    }
    if includingMasks { paintMasks() }
  }
  private func paintMasks() {
    for mark in marks where mark.tool == .blur || mark.tool == .pixelate {
      if let level = mark.filterLevel {
        maskRenderer.draw(mark, level: level, on: self)
      } else {
        mark.draw(baseStroke)
      }
    }
    for mark in marks where mark.tool == .blackout { mark.draw(max(3, source.size.width / 320)) }
  }
  func point(_ e: NSEvent) -> CGPoint {
    let p = convert(e.locationInWindow, from: nil)
    let r = area
    return CGPoint(
      x: (p.x - r.minX) * source.size.width / r.width,
      y: (p.y - r.minY) * source.size.height / r.height)
  }
  private var inlineField: NSTextField?
  private var textDraft: Mark?
  private var editingIndex: Int? { didSet { repairPreview = nil } }
  func beginText(_ mark: Mark, index: Int?) {
    let f = NSTextField(string: mark.text)
    let size = max(12, max(3, source.size.width / 320) * mark.weight * 6 * zoom)
    let x = area.minX + mark.a.x * zoom
    let y = area.minY + mark.a.y * zoom
    f.font =
      mark.style == .monospacedText
      ? .monospacedSystemFont(ofSize: size, weight: .bold) : .boldSystemFont(ofSize: size)
    f.textColor = mark.style == .boxedText ? .white : mark.color
    f.backgroundColor = mark.style == .boxedText ? mark.color : .textBackgroundColor
    f.isBordered = false
    f.drawsBackground = true
    f.focusRingType = .exterior
    f.cell?.usesSingleLineMode = true
    f.cell?.isScrollable = true
    f.frame = CGRect(
      x: min(x, area.maxX - 60), y: y - size * 0.65, width: max(60, min(420, area.maxX - x)),
      height: size * 1.35)
    inlineField = f
    textDraft = mark
    editingIndex = index
    f.delegate = self
    addSubview(f)
    window?.makeFirstResponder(f)
    f.currentEditor()?.selectAll(nil)
    needsDisplay = true
  }
  func finishText(cancel: Bool = false) {
    guard let f = inlineField, var draft = textDraft else { return }
    let index = editingIndex
    draft.text = f.currentEditor()?.string ?? f.stringValue
    inlineField = nil
    textDraft = nil
    editingIndex = nil
    f.delegate = nil
    f.removeFromSuperview()
    if !cancel && !draft.text.isEmpty {
      if let index, marks.indices.contains(index) {
        if draft.text != marks[index].text {
          checkpoint()
          marks[index] = draft
        }
      } else {
        checkpoint()
        marks.append(draft)
      }
    }
    needsDisplay = true
  }
  func controlTextDidEndEditing(_ obj: Notification) {
    let movement = obj.userInfo?["NSTextMovement"] as? Int
    finishText(cancel: movement == NSTextMovement.cancel.rawValue)
  }
  func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector)
    -> Bool
  {
    if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
      finishText(cancel: true)
      window?.makeFirstResponder(self)
      return true
    }
    return false
  }
  var moved = false
  var dragging = false
  var alignment = ObjectAlignment()
  private var dragOriginal: Mark?
  private var rawStart = CGPoint.zero
  override func mouseDown(with e: NSEvent) {
    if comparing {
      (window as? Editor)?.state.comparing = false
      return
    }
    dragging = area.contains(convert(e.locationInWindow, from: nil))
    window?.makeFirstResponder(self)
    editingGrip = nil
    dragOriginal = nil
    rawStart = point(e)
    alignment = ObjectAlignment()
    resizeCorner = nil
    if tool == .select, let corner = imageCorner(at: rawStart), let selected {
      dragging = true
      anchor = rawStart
      moved = false
      resizeCorner = corner
      dragOriginal = marks[selected]
      return
    }
    if dragging && tool == .copyArea {
      copySelection = nil
      anchor = rawStart
      return
    }
    // A newly copied region can sit directly above a mask. Drag the selected
    // copy first, while the actual mask remains fixed and painted last.
    let draggingCopy =
      tool == .select && selectedImage?.contains(rawStart) == true
      && selected.flatMap { marks[$0].areaCopy } != nil
    if dragging && !draggingCopy && startMask(e) { return }
    if dragging, tool == .select || tool == .arrow, let grip = arrowGrip(at: point(e)) {
      editingGrip = grip
      dragOriginal = selected.map { marks[$0] }
      anchor = point(e)
      moved = false
      return
    }
    clearSelection()
    needsDisplay = true
    if dragging {
      if tool == .select || tool == .arrow {
        anchor = point(e)
        selected = markIndex(at: anchor)
        if e.clickCount == 2, let i = selected, marks[i].tool == .text {
          selected = nil
          dragging = false
          beginText(marks[i], index: i)
          return
        }
        moved = false
        dragOriginal = selected.map { marks[$0] }
        if tool == .select || selected != nil { return }
      }
      anchor = point(e)
      if tool.canAlign {
        anchor = snapped(anchor, ignoring: nil, modifiers: e.modifierFlags)
        alignment = ObjectAlignment()
      }
      var m = Mark(tool: tool, a: anchor, b: anchor, color: ink, weight: weight)
      if tool.group == .rectangle, let editor = window as? Editor { m.fill = editor.state.shapeFill }
      m.doubleEnded = tool == .arrow && UserDefaults.standard.bool(forKey: "doubleEndedArrow")
      m.arrowShadow = UserDefaults.standard.object(forKey: "arrowShadow") as? Bool ?? true
      m.smooth = UserDefaults.standard.bool(forKey: "smoothStrokes")
      m.style = tool == .arrow ? arrowStyle : tool == .text ? textStyle : .standard
      if tool == .highlighter { marker.begin(&m, modifiers: e.modifierFlags) }
      if tool == .counter {
        m.text = String(
          (marks.filter { $0.tool == .counter }.compactMap { Int($0.text) }.max() ?? 0) + 1)
      }
      if tool == .text {
        dragging = false
        beginText(m, index: nil)
        return
      }
      if tool != .crop && tool != .arrow { checkpoint() }
      marks.append(m)
      needsDisplay = true
    }
  }
  override func mouseDragged(with e: NSEvent) {
    guard dragging else { return }
    if tool == .copyArea {
      let p = point(e)
      let end = e.modifierFlags.contains(.shift) ? tool.constrainedEndpoint(from: anchor, to: p) : p
      copySelection = CGRect(origin: anchor, size: .zero).union(CGRect(origin: end, size: .zero))
        .intersection(CGRect(origin: .zero, size: source.size))
      needsDisplay = true
      return
    }
    if masks.gesture != nil {
      dragMask(point(e), modifiers: e.modifierFlags)
      return
    }
    guard !marks.isEmpty else { return }
    if tool == .select || dragOriginal != nil {
      guard let i = selected, marks.indices.contains(i), var original = dragOriginal else { return }
      let now = point(e)
      guard moved || now != anchor else { return }
      if !moved {
        checkpoint()
        moved = true
      }
      let dx = now.x - anchor.x, dy = now.y - anchor.y
      if let corner = resizeCorner {
        let box = corner.resize(
          original.extent, by: CGPoint(x: dx, y: dy),
          scale: imageScale, limit: expandsImages ? nil : source.size)
        moveImage(i, to: box)
        return
      }
      if let grip = editingGrip {
        var shape = original.arrow(baseStroke)
        let from = shape.point(grip)
        var target = CGPoint(x: from.x + dx, y: from.y + dy)
        let constrained = e.modifierFlags.contains(.shift)
        if constrained {
          alignment = ObjectAlignment()
        } else {
          target = snapped(target, ignoring: i, modifiers: e.modifierFlags)
        }
        shape.move(grip, to: target, constrained: constrained)
        original.a = shape.tail
        original.b = shape.tip
        original.bend = shape.bend
      } else {
        let box = objectBounds(original).offsetBy(dx: dx, dy: dy)
        let offset = attraction(box, ignoring: i, modifiers: e.modifierFlags)
        if original.tool == .image {
          NSCursor.closedHand.set()
          moveImage(i, to: box.offsetBy(dx: offset.x, dy: offset.y))
          return
        }
        original.translate(dx + offset.x, dy + offset.y)
      }
      marks[i] = original
      needsDisplay = true
      return
    }
    if tool == .highlighter {
      marker.extend(&marks[marks.count - 1], to: point(e))
      needsDisplay = true
      return
    }
    if tool == .draw { marks[marks.count - 1].points.append(point(e)) }
    var end = point(e)
    let start = tool == .arrow ? anchor : marks[marks.count - 1].a
    if e.modifierFlags.contains(.shift) {
      alignment = ObjectAlignment()
      end = tool.constrainedEndpoint(from: start, to: end)
    } else if tool.canAlign {
      end = snapped(end, ignoring: marks.count - 1, modifiers: e.modifierFlags)
    }
    if tool == .arrow && UserDefaults.standard.bool(forKey: "invertArrows") {
      marks[marks.count - 1].a = end
      marks[marks.count - 1].b = start
    } else {
      marks[marks.count - 1].b = end
    }
    if tool == .arrow && arrowBend != 0 {
      marks[marks.count - 1].setBend(arrowBend)
    }
    needsDisplay = true
  }
  override func mouseUp(with e: NSEvent) {
    guard dragging else { return }
    mouseDragged(with: e)
    let editingObject = dragOriginal != nil
    dragOriginal = nil
    alignment = ObjectAlignment()
    needsDisplay = true
    editingGrip = nil
    dragging = false
    defer { documentChanged?() }
    if tool == .copyArea {
      defer { copySelection = nil }
      if let rect = copySelection, !rect.isEmpty {
        (window as? Editor)?.copyArea(rect)
      }
      return
    }
    if editingObject {
      if selectedImage != nil {
        resizeCorner = nil
        NSCursor.openHand.set()
        if moved { fitImages() }
      }
      return
    }
    if tool == .arrow, let mark = marks.last, mark.tool == .arrow {
      if mark.a == mark.b || point(e) == rawStart {
        marks.removeLast()
      } else {
        history.checkpoint(
          Snapshot(
            coverage: coverage, originalFrame: originalFrame, source: source, marks: Array(marks.dropLast()),
            scroll: scrollMetadata))
        selected = marks.count - 1
      }
      needsDisplay = true
      return
    }
    if masks.gesture != nil {
      finishMask()
      return
    }
    if marks.last?.tool == .crop, let m = marks.popLast() {
      needsDisplay = true
      deliverCrop(m.extent)
    }
  }

  func deliverCrop(_ box: CGRect) {
    let pixels = box.applying(CGAffineTransform(scaleX: imageScale, y: imageScale)).integral
    let output = pixels.applying(CGAffineTransform(scaleX: 1 / imageScale, y: 1 / imageScale))
    guard pixels.width > 1, pixels.height > 1 else { return }
    if let editor = window as? Editor,
      editor.holdForMatches(in: output, resume: { $0.canvas.renderCrop(pixels) })
    {
      return
    }
    renderCrop(pixels)
  }

  private func renderCrop(_ pixels: CGRect) {
    guard let image = renderedImage(framed: false) else { return }
    let rect = CGRect(
      x: pixels.minX, y: CGFloat(image.height) - pixels.maxY,
      width: pixels.width, height: pixels.height)
    if let crop = image.cropping(to: rect) {
      onCrop?(NSImage(cgImage: crop, size: crop.pointSize(at: imageScale)))
    }
  }

  func png(framed: Bool = true) -> Data? {
    renderedImage(framed: framed)?.pngData(scale: imageScale)
  }
  func renderedImage(
    framed: Bool = true, includingMasks: Bool = true,
    commitText: Bool = true
  ) -> CGImage? {
    if commitText { finishText() }
    guard let image = renderContent(includingMasks: includingMasks) else { return nil }
    if framed
      && (backdrop.padding > 0 || backdrop.radius > 0 || backdrop.wallpaper != nil
        || backdrop.palette != 5)
    {
      return backdrop.pixels(image)
    }
    return image
  }

  private func renderContent(includingMasks: Bool, previewEnd: Int? = nil) -> CGImage? {
    guard
      let cg = (source.representations.first as? NSBitmapImageRep)?.cgImage
        ?? source.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let ctx = CGContext(
        data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    ctx.scaleBy(
      x: CGFloat(cg.width) / source.size.width, y: CGFloat(cg.height) / source.size.height)
    ctx.draw(cg, in: CGRect(origin: .zero, size: source.size))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    paint(
      includingMasks: includingMasks, showArrowHandles: previewEnd != nil,
      range: 0..<(previewEnd ?? marks.count))
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()
  }
}
