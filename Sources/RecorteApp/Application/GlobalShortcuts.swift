import AppKit
import Carbon

let shortcutsByCommand: [AppCommand: (symbol: String, code: Int)] = [
  .area: ("4", kVK_ANSI_4), .window: ("5", kVK_ANSI_5), .fullscreen: ("3", kVK_ANSI_3),
  .scrolling: ("S", kVK_ANSI_S), .text: ("T", kVK_ANSI_T), .record: ("R", kVK_ANSI_R),
  .ruler: ("M", kVK_ANSI_M), .history: ("H", kVK_ANSI_H), .restoreLast: ("L", kVK_ANSI_L),
  .allInOne: ("A", kVK_ANSI_A),
]
struct Shortcut: Equatable, Codable {
  let key: Int
  let symbol: String
  let flags: UInt
  var modifiers: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: flags) }
  var carbon: UInt32 {
    var result = 0
    if modifiers.contains(.control) { result |= controlKey }
    if modifiers.contains(.option) { result |= optionKey }
    if modifiers.contains(.shift) { result |= shiftKey }
    if modifiers.contains(.command) { result |= cmdKey }
    return UInt32(result)
  }
  var title: String {
    (modifiers.contains(.control) ? "⌃" : "") + (modifiers.contains(.option) ? "⌥" : "")
      + (modifiers.contains(.shift) ? "⇧" : "") + (modifiers.contains(.command) ? "⌘" : "") + symbol
  }
  func conflicts(with other: Self) -> Bool { key == other.key && flags == other.flags }
  static func standard(_ cmd: AppCommand) -> Shortcut? {
    guard let entry = shortcutsByCommand[cmd] else { return nil }
    return Shortcut(
      key: entry.code, symbol: entry.symbol,
      flags: NSEvent.ModifierFlags([.control, .option]).rawValue)
  }
  static func recorded(_ event: NSEvent) -> Shortcut? {
    let flags = event.modifierFlags.intersection([.control, .option, .command, .shift])
    guard !flags.intersection([.control, .option, .command]).isEmpty,
      let key = event.characters(byApplyingModifiers: [])?.uppercased(), key.count == 1,
      key.rangeOfCharacter(from: .alphanumerics) != nil,
      !(flags == .command && ["Q", "W", "C", "V", "X", "A", "Z", "H", "M"].contains(key))
    else { return nil }
    return Shortcut(key: Int(event.keyCode), symbol: key, flags: flags.rawValue)
  }
}

enum ScreenshotShortcuts {
  static let keys: [AppCommand: Shortcut] = {
    func key(_ code: Int, _ symbol: String, copy: Bool = false) -> Shortcut {
      let flags: NSEvent.ModifierFlags = copy ? [.command, .shift, .control] : [.command, .shift]
      return Shortcut(key: code, symbol: symbol, flags: flags.rawValue)
    }
    return [
      .fullscreen: key(kVK_ANSI_3, "3"), .area: key(kVK_ANSI_4, "4"),
      .allInOne: key(kVK_ANSI_5, "5"), .copyFullscreen: key(kVK_ANSI_3, "3", copy: true),
      .copyArea: key(kVK_ANSI_4, "4", copy: true),
    ]
  }()

  @MainActor static func reserved() -> Set<AppCommand> {
    var array: Unmanaged<CFArray>?
    guard CopySymbolicHotKeys(&array) == noErr,
      let items = array?.takeRetainedValue() as? [[String: Any]]
    else { return [] }
    return Set(
      keys.compactMap { cmd, value in
        items.contains {
          ($0[kHISymbolicHotKeyEnabled] as? Bool) == true
            && ($0[kHISymbolicHotKeyCode] as? Int) == value.key
            && ($0[kHISymbolicHotKeyModifiers] as? UInt32) == value.carbon
        } ? cmd : nil
      })
  }

  static func conflicts(in saved: [AppCommand: Shortcut]) -> Set<AppCommand> {
    Set(
      keys.compactMap { cmd, value in
        saved.contains { keys[$0.key] == nil && $0.value.conflicts(with: value) } ? cmd : nil
      })
  }
}

@MainActor final class ShortcutCenter: NSObject, ObservableObject {
  static let shared = ShortcutCenter()
  static let commands = (groups.flatMap { $0 } + areaActions + overlayActions).filter {
    ![.tour, .preferences, .about, .quit, .restorePreviews, .undoDismissal].contains($0.id)
  }
  @Published private(set) var assigned = [AppCommand: Shortcut]()
  @Published private(set) var unavailable = Set<AppCommand>()
  @Published private(set) var exceptions = [String]()
  @Published private(set) var useSystemKeys = false
  @Published private(set) var blocked = Set<AppCommand>()
  private var saved = [AppCommand: Shortcut]()
  private var handles = [AppCommand: EventHotKeyRef]()
  private var handler: EventHandlerRef?
  private weak var owner: AppController?
  private var paused = false
  private let defaults = UserDefaults.standard
  private func key(_ id: AppCommand) -> String { "hotkey.\(id.rawValue)" }
  func start(_ app: AppController) {
    owner = app
    useSystemKeys = defaults.bool(forKey: "useSystemScreenshotKeys")
    exceptions = defaults.stringArray(forKey: "shortcutExceptions") ?? []
    for entry in Self.commands {
      let k = key(entry.id)
      if let data = defaults.data(forKey: k) {
        saved[entry.id] = try? JSONDecoder().decode(Shortcut.self, from: data)
      } else {
        saved[entry.id] = Shortcut.standard(entry.id)
      }
    }
    if handler == nil {
      installHandler()
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(activated), name: NSWorkspace.didActivateApplicationNotification,
        object: nil)
    }
    refresh()
  }
  private func installHandler() {
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    guard
      InstallEventHandler(
        GetApplicationEventTarget(),
        { _, e, _ in
          var key = EventHotKeyID()
          guard
            GetEventParameter(
              e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
              MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr, key.signature == 0x5243_5445
          else { return OSStatus(eventNotHandledErr) }
          guard let mode = AppCommand(rawValue: Int(key.id)) else {
            return OSStatus(eventNotHandledErr)
          }
          DispatchQueue.main.async { (NSApp.delegate as? AppController)?.perform(mode) }
          return noErr
        }, 1, &type, nil, &handler) == noErr
    else { return }
  }
  @objc private func activated(_ note: Notification) {
    let active = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    if paused != exceptions.contains(active?.bundleIdentifier ?? "") { refresh() }
  }
  func exclude(_ id: String, _ excluded: Bool) {
    exceptions.removeAll { $0 == id }
    if excluded { exceptions.append(id) }
    defaults.set(exceptions, forKey: "shortcutExceptions")
    refresh()
  }
  func refresh(recording: Bool = false) {
    paused = exceptions.contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "")
    let active = !paused && !recording
    var keys = saved
    var conflicts = Set<AppCommand>()
    if useSystemKeys {
      conflicts = ScreenshotShortcuts.conflicts(in: saved)
      if active { conflicts.formUnion(ScreenshotShortcuts.reserved()) }
      if conflicts.isEmpty { keys.merge(ScreenshotShortcuts.keys) { _, new in new } }
    }
    var failed = register(active ? keys : [:])
    if useSystemKeys && conflicts.isEmpty {
      conflicts.formUnion(failed.intersection(ScreenshotShortcuts.keys.keys))
      if !conflicts.isEmpty {
        keys = saved
        failed = register(active ? saved : [:])
      }
    }
    assigned = keys
    blocked = conflicts
    unavailable = failed
    owner?.shortcuts = Set(handles.keys)
    if let menu = owner?.item.menu { update(menu) }
    if let owner, owner.panel?.isVisible == false { owner.panel = nil }
  }
  func setSystemKeys(_ enabled: Bool) {
    useSystemKeys = enabled
    defaults.set(enabled, forKey: "useSystemScreenshotKeys")
    refresh()
  }

  private func register(_ bindings: [AppCommand: Shortcut]) -> Set<AppCommand> {
    for handle in handles.values { UnregisterEventHotKey(handle) }
    handles.removeAll()
    var failed = Set<AppCommand>()
    for (cmd, shortcut) in bindings {
      var ref: EventHotKeyRef?
      let id = EventHotKeyID(signature: 0x5243_5445, id: UInt32(cmd.rawValue))
      if handler != nil,
        RegisterEventHotKey(
          UInt32(shortcut.key), shortcut.carbon, id, GetApplicationEventTarget(), 0, &ref)
          == noErr, let ref
      {
        handles[cmd] = ref
      } else {
        failed.insert(cmd)
      }
    }
    return failed
  }
  private func update(_ menu: NSMenu) {
    for item in menu.items {
      if let sub = item.submenu {
        update(sub)
        continue
      }
      guard item.action == #selector(AppController.start(_:)),
        let cmd = AppCommand(rawValue: item.tag),
        Self.commands.contains(where: { $0.id == cmd })
      else { continue }
      let shortcut = handles[cmd] == nil ? nil : assigned[cmd]
      item.keyEquivalent = shortcut?.symbol.lowercased() ?? ""
      item.keyEquivalentModifierMask = shortcut?.modifiers ?? []
    }
  }
  func change(_ cmd: AppCommand, to value: Shortcut?) -> String? {
    if let value,
      let other = Self.commands.first(where: {
        $0.id != cmd
          && (assigned[$0.id]?.conflicts(with: value) == true
            || saved[$0.id]?.conflicts(with: value) == true)
      })
    {
      refresh()
      return L("Already used by %@", other.title)
    }
    let old = saved[cmd]
    saved[cmd] = value
    refresh()
    if unavailable.contains(cmd) {
      saved[cmd] = old
      refresh()
      return L("Shortcut unavailable")
    }
    if value == Shortcut.standard(cmd) {
      defaults.removeObject(forKey: key(cmd))
    } else {
      defaults.set(value.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: key(cmd))
    }
    return nil
  }
  func restore() {
    useSystemKeys = false
    defaults.removeObject(forKey: "useSystemScreenshotKeys")
    for entry in Self.commands {
      defaults.removeObject(forKey: key(entry.id))
      saved[entry.id] = Shortcut.standard(entry.id)
    }
    refresh()
  }
}
