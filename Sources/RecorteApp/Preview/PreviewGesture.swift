import AppKit

/// Distances are display points from mouse-down, independent of image density.
enum PreviewGesture: Equatable {
  case pending, dismiss, hide, tuck, export

  /// Require a clear axis before locking. Small diagonals often start a file drag.
  static func direction(_ delta: CGPoint) -> Self {
    let x = abs(delta.x), y = abs(delta.y)
    guard max(x, y) >= 8, max(x, y) >= min(x, y) * 1.25 else { return .pending }
    if y > x { return delta.y > 0 ? .hide : .tuck }
    return delta.x < 0 ? .dismiss : .export
  }

  /// Travel is based on the short side. Closing a card takes more intent than
  /// parking the stack. Bound the effort for both compact and enlarged cards.
  func distance(in size: CGSize) -> CGFloat {
    let reach = min(52, max(32, min(size.width, size.height) / 3))
    return self == .dismiss ? reach + 12 : reach
  }

  func progress(_ delta: CGPoint, in size: CGSize) -> CGFloat {
    let travel: CGFloat
    switch self {
    case .dismiss: travel = -delta.x
    case .hide: travel = delta.y
    case .tuck: travel = -delta.y
    default: return 0
    }
    return min(1, max(0, travel / distance(in: size)))
  }

  func commits(_ delta: CGPoint, in size: CGSize) -> Bool {
    progress(delta, in: size) == 1 && Self.direction(delta) == self
  }

  static func dragFrame(image: CGSize, in bounds: CGRect) -> CGRect {
    let ratio = min(1, bounds.width / max(1, max(image.width, image.height)))
    let size = CGSize(width: image.width * ratio, height: image.height * ratio)
    return CGRect(
      x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
      width: size.width, height: size.height)
  }
}

/// A trackpad stroke has one outcome. Momentum is ignored by the panel.
struct PreviewScroll {
  enum Action { case dismiss, hide, tuck, restore }
  private var total = CGPoint.zero
  private var consumed = false

  mutating func push(_ delta: CGPoint, inverted: Bool, tucked: Bool, size: CGSize) -> Action? {
    guard !consumed else { return nil }
    let sign: CGFloat = inverted ? 1 : -1
    total.x += sign * delta.x
    total.y -= sign * delta.y
    let direction = PreviewGesture.direction(total)
    let result: Action
    if tucked {
      guard direction == .hide, total.y >= PreviewStack.restoreTravel else { return nil }
      result = .restore
    } else {
      guard direction.commits(total, in: size) else { return nil }
      switch direction {
      case .dismiss: result = .dismiss
      case .hide: result = .hide
      case .tuck: result = .tuck
      default: return nil
      }
    }
    consumed = true
    return result
  }
}

enum PreviewMotion: CaseIterable {
  case hide, restore, stack, exit

  func duration(reduced: Bool) -> TimeInterval {
    if reduced { return 0 }
    switch self {
    case .hide: return 0.24
    case .restore: return 0.32
    case .stack: return 0.22
    case .exit: return 0.16
    }
  }

  /// Keep content readable until release. The progress rail indicates intent.
  static func opacity(progress: CGFloat) -> CGFloat {
    1 - 0.32 * progress * progress
  }

  func progress(at time: CGFloat) -> CGFloat {
    let t = min(1, max(0, time))
    switch self {
    case .exit: return t * t
    case .hide: return t * t * (3 - 2 * t)
    case .restore, .stack:
      // Normalized critically damped response keeps the restored card inside the screen.
      let damping = 8.0
      let x = damping * t
      return (1 - (1 + x) * exp(-x)) / (1 - (1 + damping) * exp(-damping))
    }
  }
}

extension OverlayPanel {
  private func showSwipeProgress(_ progress: CGFloat, ready: Bool) {
    guard progress > 0, let layer = contentView?.layer else {
      swipeMeter.removeFromSuperlayer()
      return
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    let length = (frame.width - 28) * progress
    swipeMeter.frame = CGRect(
      x: (frame.width - length) / 2, y: layer.isGeometryFlipped ? 4 : frame.height - 8,
      width: length, height: ready ? 5 : 3)
    swipeMeter.cornerRadius = 1.5
    swipeMeter.backgroundColor = (ready ? NSColor.systemGreen : NSColor.controlAccentColor).cgColor
    swipeMeter.borderColor = NSColor.white.withAlphaComponent(0.8).cgColor
    swipeMeter.borderWidth = 0.75
    if swipeMeter.superlayer == nil { layer.addSublayer(swipeMeter) }
  }

  func beginSwipe() {
    guard !pinned, !queued, !exporting, !tucked, !departing else { return }
    settleSlide()
    swipeOrigin = frame.origin
    swipeDirection = .pending
  }

  func updateSwipe(_ delta: CGPoint, allowExport: Bool) -> Bool {
    guard let origin = swipeOrigin else { return false }
    if swipeDirection == .pending {
      swipeDirection = PreviewGesture.direction(delta)
    }
    let progress = swipeDirection.progress(delta, in: frame.size)
    showSwipeProgress(progress, ready: swipeDirection.commits(delta, in: frame.size))
    switch swipeDirection {
    case .export:
      if allowExport { swipeOrigin = nil }
      return allowExport
    case .dismiss:
      let x = min(0, delta.x)
      setFrameOrigin(CGPoint(x: origin.x + x, y: origin.y))
      alphaValue = PreviewMotion.opacity(progress: progress)
    case .hide:
      setFrameOrigin(CGPoint(x: origin.x, y: origin.y + max(0, delta.y)))
    case .tuck:
      setFrameOrigin(CGPoint(x: origin.x, y: origin.y + min(0, delta.y)))
    case .pending: break
    }
    return false
  }

  func finishSwipe(_ delta: CGPoint, cancelled: Bool = false) {
    guard let origin = swipeOrigin else { return }
    swipeOrigin = nil
    swipeMeter.removeFromSuperlayer()
    let action = swipeDirection
    swipeDirection = .pending
    if !cancelled, action.commits(delta, in: frame.size) {
      if action == .hide {
        onHide?(origin)
      } else if action == .tuck {
        onTuck?(origin)
      } else {
        dismissLeft(from: origin)
      }
    } else if frame.origin != origin || alphaValue < 1 {
      slide(to: origin, opacity: 1)
    }
  }

  private func dismissLeft(from origin: CGPoint) {
    departing = true
    let edge = min(frame.minX, origin.x - frame.width)
    slide(to: CGPoint(x: edge, y: origin.y), opacity: 0, motion: .exit) {
      [weak self] in self?.onDismiss?()
    }
  }

  func slide(
    to point: CGPoint, opacity: CGFloat, motion: PreviewMotion = .restore,
    completion: @escaping @MainActor @Sendable () -> Void = {}
  ) {
    slideTimer?.invalidate()
    slideDestination = point
    let start = frame
    let initialOpacity = alphaValue
    let began = ProcessInfo.processInfo.systemUptime
    let duration = motion.duration(reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    guard duration > 0 else {
      settleSlide()
      alphaValue = opacity
      completion()
      return
    }
    // Shrink the tab toward the Dock instead of sliding a full panel behind it.
    let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      let id = ObjectIdentifier(timer)
      MainActor.assumeIsolated {
        guard self.slideTimer.map(ObjectIdentifier.init) == id else { return }
        let progress = min(1, (ProcessInfo.processInfo.systemUptime - began) / duration)
        let t = motion.progress(at: progress)
        self.alphaValue = initialOpacity + (opacity - initialOpacity) * min(t, 1)
        if progress == 1 {
          self.settleSlide()
          self.alphaValue = opacity
          completion()
        } else if case .hide = motion {
          let height = max(
            PreviewStack.tabHeight, start.height + (PreviewStack.tabHeight - start.height) * t)
          self.setFrame(
            CGRect(
              x: point.x, y: max(point.y, start.minY + (point.y - start.minY) * t),
              width: start.width, height: height), display: true)
        } else {
          self.setFrameOrigin(
            CGPoint(
              x: start.minX + (point.x - start.minX) * t, y: start.minY + (point.y - start.minY) * t
            ))
        }
      }
    }
    slideTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  func settleSlide() {
    slideTimer?.invalidate()
    slideTimer = nil
    if let slideDestination {
      if contentView is PreviewTab {
        setFrame(
          CGRect(
            origin: slideDestination,
            size: CGSize(width: frame.width, height: PreviewStack.tabHeight)), display: true)
      } else {
        setFrameOrigin(slideDestination)
      }
      alphaValue = 1
      self.slideDestination = nil
    }
  }

  func trackSwipe(_ event: NSEvent) {
    guard event.momentumPhase.isEmpty, !event.phase.isEmpty else { return }
    if event.phase.contains(.began) { scrollGesture = PreviewScroll() }
    guard !queued, !departing, !exporting, swipeOrigin == nil,
      !event.phase.intersection([.began, .changed]).isEmpty,
      let action = scrollGesture.push(
        CGPoint(x: event.scrollingDeltaX, y: event.scrollingDeltaY),
        inverted: event.isDirectionInvertedFromDevice, tucked: tucked, size: frame.size)
    else { return }
    settleSlide()
    switch action {
    case .dismiss: dismissLeft(from: frame.origin)
    case .hide: onHide?(frame.origin)
    case .tuck: onTuck?(frame.origin)
    case .restore: (contentView as? PreviewTab)?.restore()
    }
  }
}
