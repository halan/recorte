import AppKit

/// Only the active operation can release the slot. Cancellation keeps it
/// reserved while the operation restores desktop state.
@MainActor
final class CaptureWork {
  enum Phase { case idle, checkingAccess, ruler, screenshot, cancelling }
  private(set) var phase = Phase.idle
  private var task: Task<Void, Never>?

  typealias ObserveActivation = (@escaping @MainActor @Sendable () -> Void) -> () -> Void
  private let observeActivation: ObserveActivation
  private var stopObserving: (() -> Void)?

  init(observeActivation: @escaping ObserveActivation) {
    self.observeActivation = observeActivation
  }

  convenience init(events: NotificationCenter = NSWorkspace.shared.notificationCenter) {
    self.init { cancel in
      let token = events.addObserver(
        forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
      ) { _ in
        MainActor.assumeIsolated { cancel() }
      }
      return { events.removeObserver(token) }
    }
  }

  /// Observe from the moment the command is accepted, including the time
  /// before the first suspension. Release before handing off to a timed ruler.
  func checkAccess(
    probe: @escaping @MainActor () async -> Bool,
    completion: @escaping @MainActor (Bool) -> Void
  ) {
    guard phase == .idle else { return }
    phase = .checkingAccess
    let check = Task {
      let granted = await probe()
      stopObserving?()
      stopObserving = nil
      release()
      completion(granted && !Task.isCancelled)
    }
    task = check
    stopObserving = observeActivation { [weak self] in
      // A queued notification from a previous check must not cancel a retry.
      guard self?.task == check else { return }
      self?.cancel()
    }
  }

  func waitForCurrentOperation() async {
    await task?.value
  }

  private func release() {
    phase = .idle
    task = nil
  }

  @discardableResult
  func start(_ next: Phase, operation: @escaping @MainActor () async -> Void) -> Bool {
    guard phase == .idle, next == .ruler || next == .screenshot else { return false }
    phase = next
    task = Task {
      defer { self.release() }
      await operation()
    }
    return true
  }

  func cancel() {
    guard let task else { return }
    phase = .cancelling
    task.cancel()
  }
}
