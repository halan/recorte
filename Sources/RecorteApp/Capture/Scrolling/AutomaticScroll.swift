import AppKit
import Capture

/// Wait for the last wheel event to settle before retrying. A stationary initial
/// viewport alone cannot distinguish the end of a document from a blocked event.
struct AutomaticScroll {
  enum Action { case wait, advance, finish, stalled, backtrack, realign }
  private var stationary = 0
  private var uncertain = 0
  private var moved = false
  private var corrections = 0
  private var endProbes = 0
  private var divisor: Int32 = 1
  private var lastForward: Int32 = 0

  mutating func forwardStep(_ requested: Int32) -> Int32 {
    if stationary == 3 || stationary == 6 { endProbes += 1 }
    lastForward = min(-1, requested / divisor)
    return lastForward
  }

  var reverseStep: Int32 { -lastForward / Int32(1 << corrections) }

  mutating func sample(_ result: ScrollDocument.AppendResult) -> Action {
    switch result {
    case .added:
      stationary = 0
      endProbes = 0
      uncertain = 0
      corrections = 0
      moved = true
      return .advance
    case .noMovement:
      uncertain = 0
      stationary += 1
      // Keep the confirmation frame in the normal loop. A delayed wheel or
      // newly loaded content must reset the streak before committing the PNG.
      if stationary >= 9 {
        // After a reverse correction, require two fresh forward probes at
        // the last accepted position. A blocked first wheel is never an end.
        if corrections > 0 && (!moved || endProbes < 2) { return .realign }
        return moved ? .finish : .stalled
      }
      return stationary == 3 || stationary == 6 ? .advance : .wait
    case .uncertain:
      stationary = 0
      endProbes = 0
      uncertain += 1
      guard uncertain >= 3 else { return .wait }
      // Undo at most half and then a quarter of our own last forward event.
      // Never guess a seam or reverse a manual movement before the first wheel.
      guard corrections < 2 else { return .realign }
      corrections += 1
      guard reverseStep > 0 else { return .realign }
      uncertain = 0
      divisor = min(4, divisor * 2)
      return .backtrack
    case .limit, .failed: return .stalled
    }
  }

  // A scrollbar can appear on the first step as well as at the end.
  // Require a unique alignment over at least half the moving viewport without that
  // narrow edge. ScrollDocument still takes every pixel from full-width frames.
  static func contentAlignment(
    _ first: CGImage, _ second: CGImage, scrollbarWidth: Int, sideways: Bool, lastJoin: FrameAlignment? = nil
  ) -> FrameAlignment? {
    guard scrollbarWidth > 0, first.width == second.width, first.height == second.height else {
      return nil
    }
    let inset = min(scrollbarWidth, first.width / 12)
    // A clockwise turn puts the horizontal scrollbar on the left.
    let body = CGRect(x: sideways ? inset : 0, y: 0, width: first.width - inset, height: first.height)
    guard let a = first.cropping(to: body), let b = second.cropping(to: body),
      let match = alignFrames(a, b, lastJoin: lastJoin),
      match.overlap - match.fixedTop - match.fixedBottom
        >= max(32, (first.height - match.fixedTop - match.fixedBottom) / 2)
    else { return nil }
    return match
  }

  static func delta(in rect: CGRect, sideways: Bool, speed: Int) -> Int32 {
    let length = sideways ? rect.width : rect.height
    let step = length * CGFloat(min(3, max(1, speed))) * 0.12
    return -Int32(max(1, min(320, step)))
  }
}

/// Use Quartz display coordinates for the clicked point or the viewport
/// center when Auto starts from the toolbar. Never follow a moving pointer.
struct ScrollTarget: Equatable {
  let pid: pid_t
  let window: CGWindowID

  @MainActor static func at(_ point: CGPoint) -> Self? {
    guard let target = recipient(at: point), target.pid != ProcessInfo.processInfo.processIdentifier
    else { return nil }
    return target
  }

  @MainActor static func recipient(at point: CGPoint) -> Self? {
    guard let top = NSScreen.screens.first?.frame.maxY else { return nil }
    let location = CGPoint(x: point.x, y: top - point.y)
    let number = NSWindow.windowNumber(at: location, belowWindowWithWindowNumber: 0)
    guard let id = CGWindowID(exactly: number), id != kCGNullWindowID,
      let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
      let item = windows.first, item[kCGWindowNumber as String] as? CGWindowID == id,
      item[kCGWindowLayer as String] as? Int == 0,
      let pid = item[kCGWindowOwnerPID as String] as? pid_t,
      pid > 0
    else { return nil }
    return Self(pid: pid, window: id)
  }

  @MainActor func send(
    _ point: CGPoint, delta: Int32, sideways: Bool,
    authorized: () -> Bool = { PermissionPane.accessibility.allowed },
    recipient: (CGPoint) -> ScrollTarget? = { ScrollTarget.at($0) },
    post: (CGEvent, CGEventTapLocation) -> Void = { $0.post(tap: $1) }
  ) -> Bool {
    guard authorized(), delta != 0,
      let event = CGEvent(
        scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
        wheel1: sideways ? 0 : delta, wheel2: sideways ? delta : 0, wheel3: 0)
    else { return false }
    event.flags = []
    event.location = point
    // A process can own multiple windows. Let WindowServer route the wheel
    // at the locked point, after checking the actual recipient one last time.
    guard recipient(point) == self else { return false }
    post(event, .cgSessionEventTap)
    return true
  }
}
