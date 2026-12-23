import AppKit

struct PreviewTransition {
  let source: CGRect
  let destination: CGRect
  var expanding = false
  static let duration = 0.4

  func cardFraction(at progress: CGFloat) -> CGFloat {
    expanding ? 1 - progress : progress
  }

  /// The system window picker supplies pixels without a screen rectangle.
  @MainActor static func fallback(for image: NSImage) -> CGRect? {
    guard
      let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main
    else { return nil }
    return fittedSource(size: image.size, screen: screen.frame)
  }

  static func fittedSource(size: CGSize, screen: CGRect) -> CGRect {
    guard size.width > 0, size.height > 0 else { return screen }
    let ratio = min(1, screen.width / size.width, screen.height / size.height)
    let width = size.width * ratio, height = size.height * ratio
    return CGRect(x: screen.midX - width / 2, y: screen.midY - height / 2, width: width, height: height)
  }

  static func screenRect(_ capture: CGRect, primaryTop: CGFloat) -> CGRect {
    CGRect(
      x: capture.minX, y: primaryTop - capture.maxY, width: capture.width, height: capture.height)
  }

  /// Lift the cutout slightly before settling it into its slot. Interpolate the
  /// frame and the image separately so a portrait capture never stretches.
  func frame(at progress: CGFloat) -> CGRect {
    let t = min(1, max(0, progress))
    let lift = min(44, abs(destination.midX - source.midX) * 0.08)
    func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }
    return CGRect(
      x: mix(source.minX, destination.minX),
      y: mix(source.minY, destination.minY) + 4 * lift * t * (1 - t),
      width: mix(source.width, destination.width), height: mix(source.height, destination.height))
  }

  func imageFrame(at progress: CGFloat, pixels: CGSize) -> CGRect {
    let inset = 4 * cardFraction(at: progress)
    let rect = frame(at: progress).insetBy(dx: inset, dy: inset)
    let scale = min(rect.width / pixels.width, rect.height / pixels.height)
    let size = CGSize(width: pixels.width * scale, height: pixels.height * scale)
    return CGRect(
      x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
      width: size.width, height: size.height)
  }
}

/// A click-through compositor window carries only the delivered pixels.
/// The interactive panel stays at its final size throughout the transition.
@MainActor
final class PreviewFlight {
  let window: NSPanel
  let card = CALayer()
  let pixels = CALayer()
  let transition: PreviewTransition
  let imageSize: CGSize

  init(image: CGImage, transition: PreviewTransition) {
    self.transition = transition
    imageSize = CGSize(width: image.width, height: image.height)
    let bounds = transition.source.union(transition.destination).insetBy(dx: -24, dy: -68)
    window = NSPanel(
      contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.hidesOnDeactivate = false
    window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    window.animationBehavior = .none
    window.setFrame(bounds, display: false)
    let view = NSView(frame: CGRect(origin: .zero, size: bounds.size))
    window.contentView = view
    view.wantsLayer = true
    view.layer?.addSublayer(card)
    view.layer?.addSublayer(pixels)
    card.backgroundColor = NSColor.windowBackgroundColor.cgColor
    card.shadowColor = NSColor.black.cgColor
    card.shadowOpacity = 0.28
    card.shadowOffset = CGSize(width: 0, height: -4)
    card.shadowRadius = 10
    pixels.contents = image
    pixels.contentsGravity = .resizeAspect
    pixels.masksToBounds = true
    pixels.minificationFilter = .trilinear
    pixels.borderColor = NSColor.white.withAlphaComponent(0.4).cgColor
    for layer in [card, pixels] { layer.cornerCurve = .continuous }
  }

  func place(at progress: CGFloat) {
    let origin = window.frame.origin
    card.frame = transition.frame(at: progress).offsetBy(dx: -origin.x, dy: -origin.y)
    let fraction = transition.cardFraction(at: progress)
    card.cornerRadius = fraction * 15
    if transition.expanding { card.opacity = Float(fraction) }
    pixels.frame = transition.imageFrame(at: progress, pixels: imageSize)
      .offsetBy(dx: -origin.x, dy: -origin.y)
    pixels.cornerRadius = fraction * 11
    pixels.borderWidth = transition.expanding ? 0 : 1 - progress
  }

  func start(completion: @escaping () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    place(at: 0)
    window.orderFrontRegardless()
    window.displayIfNeeded()
    CATransaction.commit()
    // Commit the source before uploading the animation for a large Retina surface.
    CATransaction.flush()

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    CATransaction.setCompletionBlock(completion)
    let steps = (0...24).map { CGFloat($0) / 24 }
    let origin = window.frame.origin
    for layer in [card, pixels] {
      let frames = steps.map { t in
        layer === card ? transition.frame(at: t) : transition.imageFrame(at: t, pixels: imageSize)
      }
      func animate(_ key: String, _ values: [Any]) {
        let animation = CAKeyframeAnimation(keyPath: key)
        animation.values = values
        animation.duration = transition.expanding ? PreviewTransition.duration : 0.5
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.28, 0.04, 0.18, 1)
        layer.add(animation, forKey: key)
      }
      animate(
        "position",
        frames.map { NSValue(point: CGPoint(x: $0.midX - origin.x, y: $0.midY - origin.y)) })
      animate("bounds", frames.map { NSValue(rect: CGRect(origin: .zero, size: $0.size)) })
      let fractions = steps.map { transition.cardFraction(at: $0) }
      animate("cornerRadius", fractions.map { $0 * (layer === card ? 15 : 11) })
      if transition.expanding {
        if layer === card { animate("opacity", fractions) }
      } else if layer === pixels {
        animate("borderWidth", steps.map { 1 - $0 })
      }
    }
    place(at: 1)
    CATransaction.commit()
  }
}

extension OverlayPanel {
  func finishFlight() {
    guard let flight else { return }
    self.flight = nil
    alphaValue = 1
    ignoresMouseEvents = false
    displayIfNeeded()
    flight.window.close()
    for waiter in arrivalWaiters { waiter.resume() }
    arrivalWaiters.removeAll()
  }

  func arrive(from source: CGRect, image: CGImage) {
    let flight = PreviewFlight(
      image: image, transition: PreviewTransition(source: source, destination: frame))
    self.flight = flight
    ignoresMouseEvents = true
    alphaValue = 0
    orderFrontRegardless()
    flight.start { [weak self, weak flight] in
      DispatchQueue.main.async {
        guard let self, let flight, self.flight === flight else { return }
        self.finishFlight()
      }
    }
  }
}
