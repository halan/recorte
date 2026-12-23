/// Registration is explicit. Temporary overlays never enter this list.
struct WindowOrder<Window: Equatable> {
  private(set) var registrationOrder: [Window] = []
  private(set) var items: [Window] = []
  var needsDockIcon: Bool { !items.isEmpty }

  mutating func open(_ window: Window) {
    if !registrationOrder.contains(window) { registrationOrder.append(window) }
    items.removeAll { $0 == window }
    items.append(window)
  }

  mutating func focus(_ window: Window) {
    guard items.contains(window), items.last != window else { return }
    open(window)
  }

  mutating func close(_ window: Window) {
    registrationOrder.removeAll { $0 == window }
    items.removeAll { $0 == window }
  }

  func target(isMinimized: (Window) -> Bool) -> Window? {
    items.last(where: isMinimized) ?? items.last
  }
}
