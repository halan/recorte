import ImageEditing
import SwiftUI
import UniformTypeIdentifiers

final class Editor: NSWindow {
  let canvas: Canvas
  var openingFlight: PreviewFlight?
  var scrollSurface: NSView?

  override func close() {
    finishOpening()
    super.close()
  }

  override func miniaturize(_ sender: Any?) {
    finishOpening()
    super.miniaturize(sender)
  }

  override func sendEvent(_ event: NSEvent) {
    switch event.type {
    case .keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel: finishOpening()
    default: break
    }
    super.sendEvent(event)
  }

  let state = EditorState()
  let viewport = NSScrollView()
  var inspector: NSView!
  var inspectorWidth: NSLayoutConstraint!
  var sidebar: NSView!
  var fixedZoom: CGFloat?
  weak var router: (any EditorRouting)?

  init(
    _ image: NSImage, router: any EditorRouting, scroll: ScrollMetadata? = nil,
    review: PrivacyScan? = nil
  ) {
    self.router = router
    canvas = Canvas(image)
    canvas.scrollMetadata = scroll
    canvas.onCrop = { [weak router] image in router?.show(image) }
    let display =
      NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }?.visibleFrame
      ?? NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    let limit = EditorSizing.limit(on: display)
    super.init(
      contentRect: CGRect(origin: display.origin, size: limit),
      styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false
    )
    isReleasedWhenClosed = false
    title = L("Screenshot Editor")
    titleVisibility = .hidden
    backgroundColor = .windowBackgroundColor
    toolbarStyle = .unified
    state.editor = self
    canvas.selectionChanged = { [weak state] in state?.inspectSelection() }
    canvas.documentChanged = { [weak state] in state?.objectWillChange.send() }
    let settings = UserDefaults.standard
    canvas.arrowStyle = AnnotationStyle(rawValue: settings.string(forKey: "arrowStyle") ?? "") ?? .standard
    state.arrowStyle = canvas.arrowStyle
    if settings.bool(forKey: "editorFloating") { level = .floating }
    let padding = min(25, max(0, settings.double(forKey: "editorPadding")))
    acceptsMouseMovedEvents = true
    canvas.masks.changed = { [weak self] info in
      guard let self, self.state.masks != info else { return }
      self.state.masks = info
    }
    let bar = NSToolbar(identifier: "RecorteEditor")
    bar.delegate = self
    bar.displayMode = .iconOnly
    state.compactToolbar = limit.width < 940
    toolbar = bar
    minSize = NSSize(width: min(940, limit.width), height: min(380, limit.height))
    let root = contentView!
    let foot = NSHostingView(rootView: BottomTools(state: state))
    let side = NSHostingView(rootView: SideTools(state: state))
    let properties = NSHostingView(rootView: EditorInspector(state: state))
    let rail = NSHostingView(rootView: ToolRail(state: state))
    inspector = properties
    sidebar = side
    side.isHidden = true
    viewport.hasHorizontalScroller = true
    viewport.hasVerticalScroller = true
    viewport.autohidesScrollers = true
    viewport.scrollerStyle = .overlay
    viewport.documentView = canvas
    foot.sizingOptions = []
    properties.sizingOptions = []
    side.sizingOptions = []
    rail.sizingOptions = []
    for v: NSView in [viewport, side, properties, rail, foot] {
      v.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(v)
    }
    inspectorWidth = properties.widthAnchor.constraint(equalToConstant: 268)
    let sideBottom = [rail, properties, side].map {
      $0.bottomAnchor.constraint(equalTo: root.bottomAnchor)
    }
    NSLayoutConstraint.activate(
      sideBottom + [
        foot.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        foot.leadingAnchor.constraint(equalTo: rail.trailingAnchor),
        foot.trailingAnchor.constraint(equalTo: properties.leadingAnchor),
        foot.heightAnchor.constraint(equalToConstant: 78),
        rail.leadingAnchor.constraint(equalTo: root.leadingAnchor),
        rail.widthAnchor.constraint(equalToConstant: 62),
        rail.topAnchor.constraint(equalTo: root.topAnchor),
        properties.trailingAnchor.constraint(equalTo: root.trailingAnchor),
        inspectorWidth, properties.topAnchor.constraint(equalTo: root.topAnchor),
        side.trailingAnchor.constraint(equalTo: root.trailingAnchor),
        side.widthAnchor.constraint(equalToConstant: 250),
        side.topAnchor.constraint(equalTo: root.topAnchor),
        viewport.leadingAnchor.constraint(equalTo: rail.trailingAnchor),
        viewport.trailingAnchor.constraint(equalTo: properties.leadingAnchor),
        viewport.topAnchor.constraint(equalTo: root.topAnchor),
        viewport.bottomAnchor.constraint(equalTo: foot.topAnchor),
      ])
    viewport.contentView.postsFrameChangedNotifications = true
    NotificationCenter.default.addObserver(
      self, selector: #selector(layoutDocument), name: NSView.frameDidChangeNotification,
      object: viewport.contentView)
    root.layoutSubtreeIfNeeded()
    if padding > 0 { state.backdrop.padding = padding }
    // Measure actual toolbar and inspector geometry, including AppKit title bar insets.
    let chrome = CGSize(
      width: frame.width - viewport.contentSize.width,
      height: frame.height - viewport.contentSize.height)
    setFrame(
      EditorSizing.openingFrame(on: display, paper: canvas.paperSize, chrome: chrome),
      display: false)
    root.layoutSubtreeIfNeeded()
    layoutDocument()
    if let key = settings.string(forKey: "defaultTool"),
      let tool = AnnotationTool.openingTools.first(where: { $0.presentation.shortcut == key })
    {
      choose(tool)
    }
    makeFirstResponder(canvas)
    if let review {
      beginPrivacy(review)
    } else if let scan = router.automaticPrivacyScan(for: image) {
      state.observeScan(scan)
      scan.start()
    }
  }
  @objc func layoutDocument() {
    let space = viewport.contentSize
    guard space.width > 0, space.height > 0 else { return }
    let compact = frame.width < 940
    if state.compactToolbar != compact { state.compactToolbar = compact }
    let size = canvas.paperSize
    canvas.zoom =
      fixedZoom
      ?? EditorSizing.zoom(paper: size, viewport: space)
    canvas.setFrameSize(
      CGSize(
        width: max(space.width, ceil(size.width * canvas.zoom)),
        height: max(space.height, ceil(size.height * canvas.zoom))))
    canvas.needsDisplay = true
    state.zoom = Int((canvas.zoom * 100).rounded())
  }
  func zoomTo(_ z: CGFloat?) {
    fixedZoom = z
    layoutDocument()
    canvas.scroll(
      CGPoint(
        x: max(0, (canvas.bounds.width - viewport.contentSize.width) / 2),
        y: max(0, (canvas.bounds.height - viewport.contentSize.height) / 2)))
  }
  /// Preserve the image point under the gesture until a viewport edge is reached.
  func pinch(_ delta: CGFloat, at location: CGPoint) {
    guard delta.isFinite, delta != 0, !canvas.dragging, state.scrollEdit == nil else { return }
    let floor = min(0.05, EditorSizing.zoom(paper: canvas.paperSize, viewport: viewport.contentSize))
    let next = min(8, max(floor, canvas.zoom * (1 + delta)))
    guard next != canvas.zoom else { return }
    canvas.finishText()
    let before = canvas.convert(location, from: nil)
    let x = (before.x - canvas.area.minX) / canvas.zoom
    let y = (before.y - canvas.area.minY) / canvas.zoom
    fixedZoom = next
    layoutDocument()
    let after = canvas.convert(location, from: nil)
    let clip = viewport.contentView
    let origin = CGPoint(
      x: clip.bounds.minX + canvas.area.minX + x * next - after.x,
      y: clip.bounds.minY + canvas.area.minY + y * next - after.y)
    clip.scroll(to: clip.constrainBoundsRect(CGRect(origin: origin, size: clip.bounds.size)).origin)
    viewport.reflectScrolledClipView(clip)
  }

  @objc func backgroundTool() {
    state.comparing = false
    state.sidebar.toggle()
    state.inspectorVisible = true
    layoutInspector()
  }
  func toggleInspector() {
    state.inspectorVisible.toggle()
    layoutInspector()
  }
  func layoutInspector() {
    guard let inspector else { return }
    sidebar.isHidden = !state.inspectorVisible || !state.sidebar
    inspector.isHidden = !state.inspectorVisible || state.sidebar
    let width: CGFloat = state.inspectorVisible ? (state.sidebar ? 250 : 268) : 0
    inspectorWidth.constant = width
    contentView?.layoutSubtreeIfNeeded()
    layoutDocument()
  }
  func choose(_ i: AnnotationTool) {
    state.comparing = false
    state.objects = false
    canvas.clearSelection()
    canvas.tool = i
    state.select(i)
    if i == .copyArea {
      state.sidebar = false
      state.inspectorVisible = true
      state.areaMode = .copy
      state.areaEffect = AreaEffect()
      layoutInspector()
    }
    if i.isMask {
      layoutInspector()
      canvas.masks.prepare(canvas.source) { [weak canvas] in
        guard let canvas else { return }
        if let p = canvas.masks.lastPoint, !canvas.dragging {
          canvas.maskHover(p, modifiers: NSEvent.modifierFlags)
        }
        canvas.publishMasks()
      }
    }
    canvas.needsDisplay = true
    makeFirstResponder(canvas)
  }
  func setMaskStyle(_ kind: AnnotationTool) {
    guard kind.isMask else { return }
    if !canvas.selectedMasks.isEmpty { canvas.changeMaskEffect(to: kind) }
    canvas.tool = kind
    state.select(kind)
    layoutInspector()
    canvas.publishMasks()
    makeFirstResponder(canvas)
  }
  func toggleMaskSnap() {
    canvas.masks.snap.toggle()
    if let position = canvas.masks.lastPoint {
      if canvas.dragging {
        canvas.dragMask(position, modifiers: NSEvent.modifierFlags)
      } else {
        canvas.maskHover(position, modifiers: NSEvent.modifierFlags)
      }
    }
    canvas.publishMasks()
    makeFirstResponder(canvas)
  }

  func pickImage(_ done: @escaping (NSImage) -> Void) {
    guard attachedSheet == nil, state.scrollEdit == nil, !canvas.dragging else { return }
    canvas.finishText()
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.beginSheetModal(for: self) { [weak self] response in
      guard let self else { return }
      do {
        if let image = try Self.pickedImage(response, url: panel.url) {
          done(image)
          self.makeFirstResponder(self.canvas)
        }
      } catch {
        let alert = NSAlert()
        alert.messageText = L("Could not open the image.")
        alert.beginSheetModal(for: self)
      }
    }
  }

  static func pickedImage(_ response: NSApplication.ModalResponse, url: URL?) throws -> NSImage? {
    guard response == .OK else { return nil }
    // Own the bytes so the inserted object survives a moved or removed source file.
    guard let url, url.isFileURL, let image = NSImage(data: try Data(contentsOf: url)),
      image.isValid, image.size.width > 0, image.size.height > 0
    else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return image
  }

  func addImage() {
    pickImage { [weak self] img in self?.placeScreenshot(img) }
  }
  func loadWallpaper() {
    pickImage { [weak self] img in
      guard let self, let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        return
      }
      self.state.backdrop.wallpaper = cg
      if self.state.backdrop.padding == 0 { self.state.backdrop.padding = 12 }
    }
  }
  func reviewPrivacy(rescan: Bool = false) {
    canvas.finishText()
    if !rescan, state.privacy != nil {
      revealPrivacy()
      return
    }
    if !rescan, canvas.marks.isEmpty, let scan = state.observedScan, !scan.failed,
      scan.running || !scan.findings.isEmpty
    {
      beginPrivacy(scan)
      return
    }
    guard let image = canvas.renderedImage(framed: false, includingMasks: !rescan), let router else {
      NSSound.beep()
      return
    }
    // A preview can own a separate set of local rules. Reuse its signatures
    // and exact pixels when only the mask selection has changed.
    let previous = state.privacy?.scan
    let source = canvas.marks.allSatisfy { $0.tool.isMask } ? previous?.source ?? image : image
    beginPrivacy(PrivacyScan(source, book: previous?.book ?? router.privacyRules))
  }

  func beginPrivacy(_ scan: PrivacyScan) {
    let review = EditorPrivacy(scan, editor: self, previous: state.privacy?.findings ?? [])
    state.privacy = review
    revealPrivacy()
    review.start()
  }

  private func revealPrivacy() {
    choose(.pixelate)
    canvas.selectAllMasks()
  }

  func sendToAI() {
    guard !holdForMatches(resume: { $0.sendToAI() }) else { return }
    guard let image = canvas.renderedImage() else {
      NSSound.beep()
      return
    }
    router?.openAIShare(image, scale: canvas.imageScale)
  }
  func shareResult() {
    guard !holdForMatches(resume: { $0.shareResult() }) else { return }
    guard let data = canvas.png(), let img = NSImage(captureData: data, scale: canvas.imageScale),
      let root = contentView
    else {
      return
    }
    NSSharingServicePicker(items: [img]).show(
      relativeTo: CGRect(x: root.bounds.width - 165, y: 22, width: 1, height: 1), of: root,
      preferredEdge: .maxY)
  }
  func pinResult() {
    guard !holdForMatches(resume: { $0.pinResult() }) else { return }
    guard let data = canvas.png(), let img = NSImage(captureData: data, scale: canvas.imageScale)
    else { return }
    router?.preview(img, pinned: true)
  }
  @objc func back() {
    guard state.scrollEdit == nil, let previous = canvas.history.undo(canvas.snapshot) else { return }
    restore(previous)
  }
  @objc func forwardMark() {
    guard state.scrollEdit == nil, let next = canvas.history.redo(canvas.snapshot) else { return }
    restore(next)
  }
  private func restore(_ snapshot: Canvas.Snapshot) {
    state.comparing = false
    if canvas.source !== snapshot.source {
      replaceScroll(snapshot.scroll, image: snapshot.source)
    }
    canvas.coverage = snapshot.coverage
    canvas.originalFrame = snapshot.originalFrame
    canvas.marks = snapshot.marks
    canvas.clearSelection()
    canvas.needsDisplay = true
  }
  override func performKeyEquivalent(with e: NSEvent) -> Bool {
    if state.scrollEdit != nil { return super.performKeyEquivalent(with: e) }
    if firstResponder is NSTextView {
      if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "s" {
        canvas.finishText()
        savePNG()
        return true
      }
      return super.performKeyEquivalent(with: e)
    }
    if attachedSheet == nil, !canvas.dragging,
      e.modifierFlags.intersection([.command, .control, .option]).isEmpty,
      let key = e.charactersIgnoringModifiers?.lowercased()
    {
      if key == "g", e.modifierFlags.contains(.shift) {
        if !e.isARepeat { state.grid = state.grid.next }
        return true
      }
      if key == "g" {
        if e.isARepeat { return true }
        if state.showingMasks {
          toggleMaskSnap()
        } else {
          UserDefaults.standard.set(!canvas.objectSnapEnabled, forKey: "objectSnap")
          canvas.needsDisplay = true
        }
        return true
      }
      if key == "b" {
        backgroundTool()
        return true
      }
      if key == "f" {
        choose(.rectangle)
        state.shapeFill.style = .solid
        return true
      }
      if !key.isEmpty,
        let tool = AnnotationTool.allCases.first(where: { $0.presentation.shortcut == key })
      {
        if tool.isMask && state.showingMasks { setMaskStyle(tool) } else { choose(tool) }
        return true
      }
    }
    if e.modifierFlags.contains(.command) && attachedSheet == nil && !canvas.dragging {
      switch e.charactersIgnoringModifiers?.lowercased() {
      case "a" where state.showingMasks || canvas.tool == .select:
        canvas.selectAllMasks()
        return true
      case "0":
        zoomTo(nil)
        return true
      case "+", "=":
        zoomTo(min(8, canvas.zoom * 1.25))
        return true
      case "-":
        zoomTo(max(0.05, canvas.zoom / 1.25))
        return true
      case "s":
        savePNG()
        return true
      case "c":
        copyPNG()
        return true
      case "z":
        if e.modifierFlags.contains(.shift) { forwardMark() } else { back() }
        return true
      default: break
      }
    }
    return super.performKeyEquivalent(with: e)
  }
  @objc func copyPNG() { copyEdit(to: .general) }
  func copyEdit(to pasteboard: NSPasteboard) {
    guard !holdForMatches(resume: { $0.copyEdit(to: pasteboard) }) else { return }
    guard let data = canvas.png() else {
      NSSound.beep()
      return
    }
    let item = NSPasteboardItem()
    guard item.setData(data, forType: .png) else {
      NSSound.beep()
      return
    }
    pasteboard.clearContents()
    guard pasteboard.writeObjects([item]) else {
      NSSound.beep()
      return
    }
    state.copied = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
      self?.state.copied = false
    }
  }
  @objc func savePNG() {
    guard !holdForMatches(resume: { $0.savePNG() }) else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.png]
    panel.nameFieldStringValue = baseName() + ".png"
    panel.beginSheetModal(for: self) { result in
      guard result == .OK, let url = panel.url else { return }
      do {
        guard let data = self.canvas.renderedImage()?.pngData(scale: self.canvas.imageScale) else {
          throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
        self.close()
      } catch { NSApp.presentError(error) }
    }
  }
}
