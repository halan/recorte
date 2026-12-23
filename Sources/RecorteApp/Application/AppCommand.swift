import Foundation

/// Raw values are the stable AppKit menu and Carbon hotkey identifiers.
enum AppCommand: Int, CaseIterable {
  case area = 0
  case window = 1
  case fullscreen = 2
  case open = 3
  case launcher = 4
  case text = 5
  case record = 6
  case videoStudio = 7
  case history = 8
  case clipboard = 9
  case combine = 10
  case allDisplays = 11
  case preferences = 12
  case colorPicker = 13
  case repeatLast = 14
  case scrolling = 15
  case previous = 16
  case timer = 17
  case pinFile = 18
  case quit = 20
  case allInOne = 21
  case desktopIcons = 22
  case about = 23
  case restoreLast = 24
  case saveOverlays = 25
  case dismissOverlays = 26
  case pinLast = 28
  case togglePins = 29
  case annotateArea = 30
  case copyArea = 31
  case saveArea = 32
  case pinArea = 33
  case setup = 34
  case ruler = 35
  case copyFullscreen = 36
  case restorePreviews = 37
  case undoDismissal = 38
  case tour = 39
  case livePin = 40, workflow = 41, batch = 42
  case privateArea = 43

  static let selectionCommands: [String: Self] = [
    "a": .area, " ": .window, "w": .window, "f": .fullscreen, "s": .scrolling,
    "o": .text, "r": .record, "t": .timer,
  ]

  var acceptsSelection: Bool {
    switch self {
    case .area, .text, .record, .scrolling: return true
    default: return false
    }
  }
}

struct MenuCommand: Identifiable {
  let id: AppCommand
  let title: String
  let icon: String
  init(_ id: AppCommand, _ title: String, _ icon: String) {
    self.id = id
    self.title = title
    self.icon = icon
  }
}
let groups: [[MenuCommand]] = [
  [
    MenuCommand(.allInOne, L("Capture Tools"), "viewfinder.circle"),
    MenuCommand(.area, L("Capture Area"), "viewfinder"),
    MenuCommand(.previous, L("Capture Previous Area"), "rectangle.dashed"),
    MenuCommand(.fullscreen, L("Capture Fullscreen"), "display"),
    MenuCommand(.window, L("Capture Window"), "macwindow"),
    MenuCommand(.scrolling, L("Scrolling Capture"), "arrow.up.and.down.square"),
    MenuCommand(.timer, L("Self-Timer"), "timer"),
    MenuCommand(.text, L("Capture Text (OCR)"), "text.viewfinder"),
    MenuCommand(.record, L("Record Screen"), "record.circle"),
    MenuCommand(.ruler, L("Screen Ruler"), "ruler"),
    MenuCommand(.videoStudio, L("Video Editor…"), "film.stack"),
  ],
  [MenuCommand(.desktopIcons, L("Hide Desktop Icons"), "desktopcomputer")],
  [
    MenuCommand(.open, L("Open..."), "folder"),
    MenuCommand(.clipboard, L("Open from Clipboard"), "clipboard"),
    MenuCommand(.pinFile, L("Keep on Screen…"), "pin"),
  ],
  [MenuCommand(.history, L("Collection"), "rectangle.stack")],
  [
    MenuCommand(.tour, L("Show tips again"), "graduationcap"), MenuCommand(.about, L("About Recorte..."), ""),
  ],
  [MenuCommand(.preferences, L("Preferences..."), "")],
  [MenuCommand(.quit, L("Quit"), "")],
]
let areaActions = [
  MenuCommand(.livePin, L("Live Pin"), "pin.circle"),
  MenuCommand(.workflow, L("Capture workflow"), "list.number"),
  MenuCommand(.batch, L("Batch editor…"), "photo.stack"),
  MenuCommand(.privateArea, L("Review Area Before Copying"), "lock.shield"),
  MenuCommand(.annotateArea, L("Capture Area & Annotate"), "pencil.tip"),
  MenuCommand(.copyArea, L("Capture Area & Copy to Clipboard"), "doc.on.doc"),
  MenuCommand(.copyFullscreen, L("Copy Fullscreen to Clipboard"), "display"),
  MenuCommand(.saveArea, L("Capture Area & Save…"), "square.and.arrow.down"),
  MenuCommand(.pinArea, L("Capture and Pin Area"), "pin"),
  MenuCommand(.allDisplays, L("Capture All Displays"), "display.2"),
]
let overlayActions = [
  MenuCommand(.undoDismissal, L("Undo Preview Dismissal"), "arrow.uturn.backward.circle"),
  MenuCommand(.pinLast, L("Pin Latest Image"), "pin"),
  MenuCommand(.togglePins, L("Show or Hide Pins"), "eye"),
  MenuCommand(.restorePreviews, L("Restore previews"), "eye"),
  MenuCommand(.restoreLast, L("Reopen Last Capture"), "arrow.uturn.backward"),
  MenuCommand(.saveOverlays, L("Save All Previews…"), "square.and.arrow.down"),
  MenuCommand(.dismissOverlays, L("Dismiss All Previews"), "xmark"),
]
