import AppKit
import Capture

extension RegionView {
  func handleRulerKey(_ event: NSEvent) -> Bool {
    let key = event.charactersIgnoringModifiers?.lowercased()
    if key == "g",
      event.modifierFlags.intersection([.shift, .command, .option, .control]) == .shift
    {
      if !event.isARepeat { grid = grid.next }
      return true
    }
    if event.keyCode == 53, dragging || cropping {
      cancelRulerGesture()
      return true
    }
    if cropping, [36, 76].contains(event.keyCode), !dragging {
      finish?(bounds)
      return true
    }
    if event.keyCode == 49, dragging {
      spaceHeld = true
      return true
    }
    if !dragging, !cropping,
      event.modifierFlags.intersection([.control, .command, .option]).isEmpty,
      let window, let primary = NSScreen.screens.first,
      let next = Self.nudged(
        pointer ?? convert(window.mouseLocationOutsideOfEventStream, from: nil),
        key: event.keyCode, large: event.modifierFlags.contains(.shift), in: bounds, scale: scale)
    {
      let screenPoint = window.convertPoint(toScreen: convert(next, to: nil))
      if CGWarpMouseCursorPosition(CGPoint(x: screenPoint.x, y: primary.frame.maxY - screenPoint.y))
        == .success
      {
        hover(at: next)
        needsDisplay = true
      }
      return true
    }
    guard !dragging, !cropping, !event.isARepeat else { return false }
    let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
    if [36, 76].contains(event.keyCode), flags.isEmpty || flags == .shift {
      rulerCommand(flags == .shift ? .captureAll : .captureObject)
      return true
    }
    if flags == [.command, .shift], key == "c" {
      rulerCommand(.copyObject)
      return true
    }
    if event.modifierFlags.contains(.command) {
      switch key {
      case "s": rulerCommand(.capture)
      case "z": rulerCommand(.undo)
      default: return false
      }
    } else if [51, 117].contains(event.keyCode) {
      rulerCommand(event.modifierFlags.contains(.shift) ? .clear : .undo)
    } else {
      let guide = event.modifierFlags.contains(.shift)
      switch key {
      case "h": rulerCommand(guide ? .horizontalGuide : .horizontal)
      case "v": rulerCommand(guide ? .verticalGuide : .vertical)
      case "b" where !guide && event.modifierFlags.intersection([.control, .option]).isEmpty:
        rulerCommand(.background)
      case "k" where event.modifierFlags.intersection([.control, .option]).isEmpty:
        rulerCommand(.alternate)
      case "x": rulerCommand(.crosshair)
      case "t" where !guide && event.modifierFlags.intersection([.control, .option]).isEmpty:
        rulerCommand(.cycleTolerance)
      case "+", "=": rulerCommand(.moreTolerance)
      case "-": rulerCommand(.lessTolerance)
      default: return false
      }
    }
    return true
  }

  static func nudged(_ point: CGPoint, key: UInt16, large: Bool, in bounds: CGRect, scale: CGFloat)
    -> CGPoint?
  {
    let step: CGFloat = large ? 10 : 1
    var result = point
    switch key {
    case 123: result.x -= step
    case 124: result.x += step
    case 125: result.y -= step
    case 126: result.y += step
    default: return nil
    }
    return CGPoint(
      x: max(bounds.minX, min(bounds.maxX - 1 / scale, result.x)),
      y: max(bounds.minY + 1 / scale, min(bounds.maxY, result.y)))
  }

  enum RulerCommand: Int {
    case captureObject, captureAll, copyObject
    case horizontal, vertical, horizontalGuide, verticalGuide, capture, undo, clear
    case moreTolerance, lessTolerance, crosshair, cycleTolerance, background, guides, areas,
      letterBounds, alternate
  }

  func rulerCommand(_ command: RulerCommand) {
    defer { needsDisplay = true }
    switch command {
    case .background:
      if !board.marks.isEmpty { sendRulerBehind?() }
    case .alternate: alternateInk.toggle()
    case .letterBounds:
      useLetterBounds.toggle()
    case .guides, .areas:
      if command == .guides { snapToGuides.toggle() } else { snapToAreas.toggle() }
      if let pointer { hover(at: pointer) }
    case .captureObject, .captureAll, .copyObject:
      captureCleanObjects(all: command == .captureAll, copy: command == .copyObject)
    case .capture:
      guard snapshot != nil else {
        NSSound.beep()
        return
      }
      resetSelection()
      cropping = true
    case .undo, .clear:
      if command == .undo { board.undo() } else { board.clear() }
      box = .zero
      if let pointer { hover(at: pointer) }
    case .crosshair: crosshair.toggle()
    case .cycleTolerance:
      tolerance = tolerance.stepped(by: 1, wrapping: true)
    case .moreTolerance, .lessTolerance:
      tolerance = tolerance.stepped(by: command == .moreTolerance ? 1 : -1)
    case .horizontal, .vertical:
      if measurement == nil, let pointer { hover(at: pointer) }
      guard let measurement, let pointer,
        let mark = RulerMark.held(
          measurement,
          horizontal: command == .horizontal, at: pointer, scale: scale)
      else { return }
      board.add(mark)
      self.measurement = nil
    case .horizontalGuide, .verticalGuide:
      guard let pointer else { return }
      let point = guidePoint(pointer)
      let horizontal = command == .horizontalGuide
      board.toggleGuide(horizontal: horizontal, position: horizontal ? point.y : point.x)
      measurement = nil
    }
  }

  @objc private func invokeRulerCommand(_ item: NSMenuItem) {
    if let command = RulerCommand(rawValue: item.tag) { rulerCommand(command) }
  }

  @objc private func chooseGrid(_ item: NSMenuItem) {
    if let selected = CompositionGrid(rawValue: item.tag) { grid = selected }
  }

  func showRulerMenu(_ event: NSEvent) {
    NSMenu.popUpContextMenu(rulerMenu(), with: event, for: self)
  }

  func rulerMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(
      _ command: RulerCommand, _ title: String, _ key: String,
      _ modifiers: NSEvent.ModifierFlags = [], enabled: Bool = true
    ) {
      let item = menu.addItem(
        withTitle: title, action: #selector(invokeRulerCommand(_:)), keyEquivalent: key)
      item.keyEquivalentModifierMask = modifiers
      item.tag = command.rawValue
      item.target = self
      item.isEnabled = enabled
      if command == .alternate { item.state = alternateInk ? .on : .off }
      if command == .crosshair { item.state = crosshair ? .on : .off }
      if command == .letterBounds { item.state = useLetterBounds ? .on : .off }
      if command == .guides { item.state = snapToGuides ? .on : .off }
      if command == .areas { item.state = snapToAreas ? .on : .off }
    }
    add(.horizontal, L("Hold horizontal distance"), "h", enabled: measurement?.horizontal != nil)
    add(.vertical, L("Hold vertical distance"), "v", enabled: measurement?.vertical != nil)
    add(.horizontalGuide, L("Horizontal guide"), "h", .shift)
    add(.verticalGuide, L("Vertical guide"), "v", .shift)
    menu.addItem(.separator())
    let gridMenu = NSMenu()
    for style in CompositionGrid.allCases {
      let item = gridMenu.addItem(
        withTitle: style.title, action: #selector(chooseGrid(_:)), keyEquivalent: "")
      item.target = self
      item.tag = style.rawValue
      item.state = style == grid ? .on : .off
    }
    menu.addItem(withTitle: L("Composition grid") + "  ⇧G", action: nil, keyEquivalent: "")
      .submenu = gridMenu
    add(
      .alternate, L("Alternate color"), "k",
      enabled: !UserDefaults.standard.bool(forKey: "rulerContrast"))
    add(.crosshair, L("Crosshair"), "x")
    add(.guides, L("Snap to guides"), "")
    add(.areas, L("Snap to measured areas"), "")
    add(.letterBounds, L("Use straight letter bounds"), "")
    add(.cycleTolerance, L("Cycle tolerance"), "t")
    add(.moreTolerance, L("Increase tolerance"), "=", enabled: tolerance != .high)
    add(.lessTolerance, L("Decrease tolerance"), "-", enabled: tolerance != .zero)
    menu.addItem(.separator())
    add(.undo, L("Undo"), "z", .command)
    add(.clear, L("Clear measurements"), "", enabled: !board.marks.isEmpty)
    add(.background, L("Keep measurements in background"), "b", enabled: !board.marks.isEmpty)
    menu.addItem(.separator())
    let ready = snapshot != nil && !board.objects.isEmpty
    add(.captureObject, L("Capture object"), "\r", enabled: ready)
    add(.captureAll, L("Capture all objects on this display"), "\r", .shift, enabled: ready)
    add(.copyObject, L("Copy object as PNG"), "c", [.shift, .command], enabled: ready)
    let padding = NSMenu()
    for points in [0, 4, 8, 12, 16] {
      let item = padding.addItem(
        withTitle: "\(points) pt",
        action: #selector(selectObjectPadding(_:)), keyEquivalent: "")
      item.target = self
      item.tag = points
      item.state = objectPadding == CGFloat(points) ? .on : .off
    }
    menu.addItem(withTitle: L("Object padding"), action: nil, keyEquivalent: "").submenu = padding
    add(.capture, L("Capture measurements"), "s", .command, enabled: snapshot != nil)
    return menu
  }
}
