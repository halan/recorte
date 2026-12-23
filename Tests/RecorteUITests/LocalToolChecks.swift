#if DEBUG
  import SwiftUI
  import ImageEditing
  import VideoStudio
  @testable import RecorteApp

  @MainActor func verifyLocalTools(_ controller: AppController) {
    let sample = contactCard()
    let editor = Editor(sample, router: controller)
    editor.makeKeyAndOrderFront(nil)
    defer { editor.close() }
    let key = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
      windowNumber: editor.windowNumber, context: nil, characters: "s", charactersIgnoringModifiers: "s",
      isARepeat: false, keyCode: 1)!
    checkUI(editor.performKeyEquivalent(with: key) && editor.canvas.tool == .spotlight)
    let image = editor.canvas.renderedImage(framed: false)!
    let tools = PixelTools(image)!
    let scale = editor.canvas.imageScale
    let rect = CGRect(x: 36, y: 36, width: 72, height: 72).applying(
      CGAffineTransform(scaleX: scale, y: scale))
    let canvas = editor.canvas
    func drag(_ from: CGPoint, to end: CGPoint) {
      func event(_ type: NSEvent.EventType, _ p: CGPoint) -> NSEvent {
        let location = canvas.convert(
          CGPoint(
            x: canvas.area.minX + p.x * canvas.zoom,
            y: canvas.area.minY + p.y * canvas.zoom), to: nil)
        return NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: .option,
          timestamp: 0, windowNumber: editor.windowNumber, context: nil,
          eventNumber: 1, clickCount: 1, pressure: 1)!
      }
      canvas.mouseDown(with: event(.leftMouseDown, from))
      canvas.mouseDragged(with: event(.leftMouseDragged, end))
      canvas.mouseUp(with: event(.leftMouseUp, end))
    }
    let copyKey = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
      windowNumber: editor.windowNumber, context: nil, characters: "c", charactersIgnoringModifiers: "c",
      isARepeat: false, keyCode: 8)!
    checkUI(editor.performKeyEquivalent(with: copyKey) && canvas.tool == .copyArea)
    drag(CGPoint(x: 36, y: 426), to: CGPoint(x: 108, y: 498))
    checkUI(canvas.marks.count == 1 && canvas.selected == 0 && canvas.tool == .select)
    checkUI(canvas.marks.first?.areaCopy?.effect.style == AreaEffect.Style.none)
    let before = canvas.selectedImage!
    drag(CGPoint(x: 72, y: 462), to: CGPoint(x: 572, y: 462))
    checkUI(canvas.selectedImage == before.offsetBy(dx: 500, dy: 0))
    documentWindow(editor, "copy-area")
    editor.back()
    editor.back()
    checkUI(canvas.marks.isEmpty)
    editor.choose(.copyArea)
    editor.state.areaMode = .move
    drag(CGPoint(x: 36, y: 426), to: CGPoint(x: 108, y: 498))
    checkUI(editor.canvas.marks.count == 2 && editor.canvas.selected == 1)
    editor.canvas.marks[1].translate(500, 0)
    func checkRepairedIcon() {
      let png = editor.canvas.png(framed: false)!
      let pixels = NSBitmapImageRep(data: png)!.cgImage!.cropping(to: rect)!
      let clean = image.cropping(to: rect.offsetBy(dx: 510 * scale, dy: 0))!
      checkUI(PixelTools(pixels)!.diff(PixelTools(clean)!)?.changed == 0)
    }
    checkRepairedIcon()
    let project = try! PropertyListEncoder().encode(ImageProject(editor.canvas))
    let restored = try! PropertyListDecoder().decode(ImageProject.self, from: project).editor(controller)
    checkUI(restored.canvas.marks.count == 2 && restored.canvas.marks[1].effect != nil)
    checkUI(restored.canvas.marks[1].extent == editor.canvas.marks[1].extent)
    restored.close()
    editor.back()
    checkUI(editor.canvas.marks.isEmpty)
    editor.forwardMark()
    checkUI(editor.canvas.marks.count == 2)
    checkRepairedIcon()
    editor.back()
    editor.applyPixels(.erase, tools: tools, selection: rect)
    checkUI(editor.canvas.marks.count == 1)
    checkRepairedIcon()
    let panel = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 720, height: 560),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    panel.isReleasedWhenClosed = false
    panel.title = L("Pixel tools")
    panel.contentView = NSHostingView(
      rootView: PixelPanel(tools: tools, scale: scale, selection: rect) { _, _ in })
    panel.center()
    documentWindow(panel, "pixel-tools")
    panel.setContentSize(CGSize(width: 610, height: 440))
    documentWindow(panel, "pixel-tools-compact")
    panel.close()
    let live = RegionMonitor(workflow: false)
    live.current = image
    let pin = MonitorWindow(
      contentRect: CGRect(x: 0, y: 0, width: 420, height: 320),
      styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    pin.isReleasedWhenClosed = false
    pin.monitor = live
    pin.title = L("Live Pin")
    pin.contentView = NSHostingView(rootView: RegionPanel(model: live))
    pin.center()
    documentWindow(pin, "live-pin")
    live.paused = true
    checkUI(live.current === image)
    live.paused = false
    checkUI(live.current == nil)
    pin.miniaturize(nil)
    checkUI(live.paused && live.canTogglePause)
    pin.close()
    let model = RegionMonitor(workflow: true)
    model.current = image
    model.record(point: CGPoint(x: 71, y: 71), in: CGRect(origin: .zero, size: sample.size))
    model.paused = true
    checkUI(model.steps.count == 1)
    model.steps[0].caption = "Open the workspace menu"
    let window = MonitorWindow(
      contentRect: CGRect(x: 0, y: 0, width: 480, height: 395),
      styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.monitor = model
    window.title = L("Capture workflow")
    window.contentView = NSHostingView(rootView: RegionPanel(model: model))
    window.center()
    documentWindow(window, "workflow-review")
    checkUI(RegionMonitor.excludedIDs([editor, window]) == [CGWindowID(window.windowNumber)])
    window.close()
    checkUI(model.current == nil)
    let batch = host(
      BatchPanel(inputs: [URL(fileURLWithPath: "/one"), URL(fileURLWithPath: "/two")]), L("Batch editor…"))
    documentWindow(batch, "batch-editor")
    batch.close()
    var settings = RenderSettings(end: 2)
    settings.pointer = PointerTrack()
    settings.addClickZooms([MovieClick(time: 0.7, point: CGPoint(x: 71, y: 71), bounds: tools.bounds)!])
    let clicks = host(
      StudioInspector(
        settings: .constant(settings), framing: .constant(false),
        tool: .clicks, cue: nil, duration: 2, position: 0, seek: { _ in }, choose: { _ in },
        editing: { _ in },
        export: {}, exporting: false
      ).frame(width: 276, height: 420), L("Video Editor"))
    documentWindow(clicks, "pointer-options")
    clicks.close()
    logQA("Local tools: Spotlight shortcut, move, project, undo, redo, workflow review, panel exclusion")
  }
#endif
