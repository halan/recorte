/// All asynchronous source callbacks pass through the same recording state.
/// The controller performs the returned effect and owns the platform resources.
package struct RecordingLifecycle: Sendable {
  package enum Phase: Sendable {
    case preparing, starting, recording, pausing, paused, restarting, stopping, finishing, done
  }
  package enum Stop: Sendable { case cancel, wait, stopSource, finish, ignore }
  package enum Completion: Sendable { case pause, restart, finish, ignore }

  package private(set) var phase = Phase.preparing
  package private(set) var stopRequested = false
  package init() {}

  package mutating func start() -> Bool {
    guard phase == .preparing || phase == .paused else { return false }
    phase = .starting
    return true
  }

  package mutating func started() -> Bool {
    guard phase == .starting else { return false }
    phase = .recording
    return true
  }

  package mutating func interrupt(restart: Bool) -> Bool {
    guard phase == .recording else { return false }
    phase = restart ? .restarting : .pausing
    return true
  }

  package mutating func stop() -> Stop {
    switch phase {
    case .preparing:
      phase = .done
      return .cancel
    case .starting, .pausing, .restarting:
      stopRequested = true
      return .wait
    case .recording:
      phase = .stopping
      return .stopSource
    case .paused:
      phase = .finishing
      return .finish
    case .stopping, .finishing, .done: return .ignore
    }
  }

  package mutating func finishedPart() -> Completion {
    switch phase {
    case .preparing, .paused, .finishing, .done: return .ignore
    case .pausing where !stopRequested:
      phase = .paused
      return .pause
    case .restarting where !stopRequested:
      phase = .paused
      return .restart
    default:
      phase = .finishing
      return .finish
    }
  }

  package mutating func complete() { phase = .done }
}
