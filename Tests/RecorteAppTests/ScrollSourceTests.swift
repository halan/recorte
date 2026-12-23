import AppKit
import Testing
@testable import RecorteApp

@Test @MainActor func delayedScrollSourceUsesOnlyTheSelectedDisplay() async throws {
  let selected: CGDirectDisplayID = 7
  var calls = 0
  let display = try await ScrollSource.resolve { () -> CGDirectDisplayID? in
    calls += 1
    let displays: [CGDirectDisplayID] = calls == 1 ? [1] : [1, selected]
    let windows: Set<CGWindowID> = calls < 3 ? [21] : [21, 22, 23]
    guard ScrollSource.canExcludeWindows(controls: [21, 22], available: windows) else { return nil }
    return displays.first { $0 == selected }
  }
  #expect(display == selected && calls == 3)
}

@Test @MainActor func scrollExclusionRequiresBothOutlineAndControls() {
  #expect(!ScrollSource.canExcludeWindows(controls: [], available: [21, 22]))
  #expect(!ScrollSource.canExcludeWindows(controls: [21], available: [21, 22]))
  #expect(!ScrollSource.canExcludeWindows(controls: [21, 22], available: [22, 23]))
  #expect(ScrollSource.canExcludeWindows(controls: [21, 22], available: [22, 21, 23]))
}

@Test @MainActor func scrollSourceRetriesUnsupportedButPropagatesDenial() async throws {
  var calls = 0
  do {
    let _: Int = try await ScrollSource.resolve {
      calls += 1
      throw CocoaError(calls == 1 ? .featureUnsupported : .fileReadNoPermission)
    }
    Issue.record("Unexpected source")
  } catch let error as CocoaError {
    #expect(error.code == .fileReadNoPermission)
  }
  #expect(calls == 2)
}

@Test @MainActor func scrollSourceLimitsMissingDisplayRetries() async throws {
  var calls = 0
  do {
    let _: Int = try await ScrollSource.resolve {
      calls += 1
      return nil
    }
    Issue.record("Unexpected source")
  } catch ScrollSourceError.unavailable {
    #expect(calls == 4)
  }
}

@Test @MainActor func scrollSourceIgnoresLateResultAfterCancel() async throws {
  let task = Task { @MainActor in
    try await ScrollSource.resolve { () -> Int? in
      withUnsafeCurrentTask { $0?.cancel() }
      return 7
    }
  }
  do {
    _ = try await task.value
    Issue.record("Used a cancelled source")
  } catch is CancellationError {}
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["RECORTE_CHECK_SCROLL_WINDOW"] == "1"))
@MainActor func liveScrollSourceCanCancelDuringPreparation() async throws {
  let screen = try #require(NSScreen.main)
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: screen.frame.midX, y: 160, width: 240, height: 200)
  var calls = 0
  session.request = { _ in Issue.record("Sampled before preparation") }
  session.loadScrollFilter = { [weak session] _, controls in
    calls += 1
    let available = Set(NSApp.windows.filter(\.isVisible).compactMap { CGWindowID(exactly: $0.windowNumber) })
    #expect(ScrollSource.canExcludeWindows(controls: controls, available: available))
    session?.close()
    return nil
  }
  session.targetAt = { _ in ScrollTarget(pid: 42, window: 17) }
  session.authorizeAuto = { true }
  try #require(session.armSuggestedScroll(at: CGPoint(x: session.rect.midX, y: session.rect.midY)))
  session.prepare(screen)
  #expect(session.message == L("Preparing capture…"))
  for _ in 0..<20 where !session.closed { try await Task.sleep(for: .milliseconds(20)) }
  #expect(calls == 1)
  #expect(session.closed && session.panel == nil && session.border == nil)
}
