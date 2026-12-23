import AppKit
import MacAdapters
import Privacy

/// A single use of a separate capture destination. The original never becomes an editor document.
@MainActor final class PrivateAreaReview: ObservableObject {
  struct Proof {
    let data: Data
    let pixels: CGImage
  }

  private(set) var source: CGImage?
  let scale: CGFloat
  @Published private(set) var masks: [Finding] = []
  @Published private(set) var proof: Proof?
  @Published private(set) var scanning = false
  @Published private(set) var incomplete = false
  @Published private(set) var failed = false
  private var history: [[Finding]] = []
  private var task: Task<Void, Never>?
  private let confirmAccess: () -> Bool
  private let write: (Data) -> Bool

  init(
    _ pixels: CGImage, scale: CGFloat,
    confirmAccess: @escaping () -> Bool = { true },
    write: @escaping (Data) -> Bool = { bytes in
      let clipboard = NSPasteboard.general
      clipboard.clearContents()
      return clipboard.setData(bytes, forType: .png)
    }
  ) {
    source = pixels
    self.scale = scale
    self.confirmAccess = confirmAccess
    self.write = write
  }

  func scan(
    ifEnabled enabled: Bool, rules: PrivacyRules,
    scanner: any PrivacyScanning = VisionPrivacyScanner()
  ) {
    guard enabled, let source, task == nil, proof == nil else { return }
    scanning = true
    task = Task { [weak self] in
      let result = await Task.detached(priority: .userInitiated) {
        scanner.scan(source, rules: rules)
      }.value
      guard !Task.isCancelled, let self, self.source != nil else { return }
      self.incomplete = result.incomplete
      self.masks = result.findings
      self.scanning = false
    }
  }

  var canUndo: Bool { !history.isEmpty && proof == nil }
  var editable: Bool { source != nil && !scanning && proof == nil }

  func add(_ rect: CGRect, in size: CGSize) {
    guard editable, let source, size.width > 0, size.height > 0 else { return }
    let width = CGFloat(source.width)
    let height = CGFloat(source.height)
    let area = rect.standardized.intersection(CGRect(origin: .zero, size: size))
    guard !area.isEmpty else { return }
    // Vision and the mask renderer use bottom-left image coordinates. Round outward.
    let pixels = CGRect(
      x: area.minX * width / size.width, y: (size.height - area.maxY) * height / size.height,
      width: area.width * width / size.width, height: area.height * height / size.height
    )
    .integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
    guard !pixels.isEmpty else { return }
    history.append(masks)
    masks.append(Finding(category: "Manual", rect: pixels))
  }

  func toggle(_ id: UUID) {
    guard editable, let i = masks.firstIndex(where: { $0.id == id }) else { return }
    history.append(masks)
    masks[i].selected.toggle()
  }

  func undo() {
    guard editable, let previous = history.popLast() else { return }
    masks = previous
  }

  func inspect() {
    guard editable, let source else { return }
    guard let image = maskedImage(source, findings: masks, style: .cover),
      let data = image.pngData(scale: scale), let pixels = NSBitmapImageRep(data: data)?.cgImage
    else {
      failed = true
      return
    }
    failed = false
    proof = Proof(data: data, pixels: pixels)
  }

  func back() {
    proof = nil
    failed = false
  }

  func copyReviewed() -> Bool {
    guard let proof else { return false }
    guard confirmAccess() else {
      discard()
      return false
    }
    guard write(proof.data) else {
      failed = true
      return false
    }
    discard()
    return true
  }

  func discard() {
    task?.cancel()
    task = nil
    source = nil
    proof = nil
    masks.removeAll()
    history.removeAll()
    scanning = false
  }
}
