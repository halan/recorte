import Capture
import MacAdapters
import SwiftUI

extension Shot {
  var image: NSImage? { NSImage(captureData: data, scale: scale) }
}

struct CaptureDetails: Equatable {
  var application: String?
  var address: String?
  var text: String?
  var pending = false
  var failed = false
  var frameTime: Double?

  func matches(_ query: String) -> Bool {
    let fields = [application, address, text].compactMap { $0 }
    return query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
      fields.contains { $0.localizedStandardContains(String(word)) }
    }
  }
}

/// The search index lives only as long as the associated capture. A weak image
/// association lets the editor observe revocation without an embedded PNG tag.
@MainActor final class HistoryModel: ObservableObject {
  @Published private var history = CaptureHistory()
  @Published private(set) var index = [UUID: CaptureDetails]()
  private let associations = NSMapTable<NSImage, NSUUID>(
    keyOptions: [.weakMemory, .objectPointerPersonality],
    valueOptions: .strongMemory)
  private let queue: OperationQueue = {
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = 1
    queue.qualityOfService = .utility
    return queue
  }()
  private let thumbnails: NSCache<NSUUID, NSImage> = {
    let cache = NSCache<NSUUID, NSImage>()
    cache.totalCostLimit = 16_000_000
    return cache
  }()

  private let decoder = ThumbnailDecoder()

  func thumbnail(_ shot: Shot) async -> NSImage? {
    guard index[shot.id] != nil else { return nil }
    if let cached = thumbnails.object(forKey: shot.id as NSUUID) { return cached }
    guard let pixels = await decoder.decode(shot.data), !Task.isCancelled,
      index[shot.id] != nil
    else { return nil }
    let image = NSImage(cgImage: pixels, size: .zero)
    thumbnails.setObject(image, forKey: shot.id as NSUUID, cost: pixels.bytesPerRow * pixels.height)
    return image
  }

  private var jobs = [UUID: Operation]()
  private let defaults: UserDefaults
  init(defaults: UserDefaults = .standard) { self.defaults = defaults }
  var shots: [Shot] { history.shots }

  func identify(_ image: NSImage) -> UUID? {
    guard let id = associations.object(forKey: image) as UUID?, index[id] != nil else { return nil }
    return id
  }

  /// A Collection restore decodes another image instance for the same capture.
  func sameCapture(_ first: NSImage, _ second: NSImage) -> Bool {
    if first === second { return true }
    guard let id = identify(first) else { return false }
    return identify(second) == id
  }

  func image(_ shot: Shot) -> NSImage? {
    guard let image = shot.image else { return nil }
    associations.setObject(shot.id as NSUUID, forKey: image)
    return image
  }

  func add(
    _ data: Data, scale: CGFloat = 1, image: NSImage? = nil, region: CGRect? = nil,
    origin: CaptureDetails? = nil
  ) {
    let policy = CollectionPolicy(defaults)
    guard policy.enabled else { return }
    let last = shots.first?.id
    history.record(data, capacity: defaults.integer(forKey: "historyCapacity"), scale: scale)
    guard let id = shots.first?.id, last != id else { return }
    prune()
    if let image { associations.setObject(id as NSUUID, forKey: image) }
    var entry = origin ?? CaptureDetails.detect(region: region, policy: policy)
    entry.text = nil
    if !policy.application { entry.application = nil; entry.frameTime = nil }
    entry.address = policy.address ? webAddress(entry.address) : nil
    entry.pending = policy.text
    index[id] = entry
    guard policy.text else { return }
    let job = BlockOperation()
    job.addExecutionBlock { [weak self, weak job] in
      guard job?.isCancelled == false else { return }
      let result = autoreleasepool {
        NSBitmapImageRep(data: data)?.cgImage.flatMap { try? recognizeText($0, barcodes: false) }
      }
      DispatchQueue.main.async {
        guard let self, self.jobs.removeValue(forKey: id) != nil,
          CollectionPolicy(self.defaults).text, var entry = self.index[id]
        else { return }
        entry.pending = false
        entry.failed = result == nil
        entry.text = result
        self.index[id] = entry
      }
    }
    jobs[id] = job
    queue.addOperation(job)
  }

  func applyPolicy() {
    let policy = CollectionPolicy(defaults)
    guard policy.enabled else { clear(); return }
    for (id, var entry) in index {
      if !policy.text {
        jobs.removeValue(forKey: id)?.cancel()
        entry.text = nil
        entry.pending = false
        entry.failed = false
      }
      if !policy.application { entry.application = nil; entry.frameTime = nil }
      if !policy.address { entry.address = nil }
      index[id] = entry
    }
  }

  private func prune() {
    let live = Set(shots.map(\.id))
    for id in index.keys where !live.contains(id) {
      jobs.removeValue(forKey: id)?.cancel()
      thumbnails.removeObject(forKey: id as NSUUID)
      index.removeValue(forKey: id)
    }
  }

  func remove(_ id: UUID) { history.remove(id); prune() }
  func trim(_ capacity: Int) { history.trim(capacity); prune() }
  func clear() {
    jobs.values.forEach { $0.cancel() }
    jobs.removeAll()
    thumbnails.removeAllObjects()
    associations.removeAllObjects()
    history = CaptureHistory()
    index.removeAll()
  }
}
