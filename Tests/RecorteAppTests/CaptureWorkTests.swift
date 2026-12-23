import AppKit
import Testing
@testable import RecorteApp

@Test @MainActor func cancellationKeepsCaptureSlotUntilCleanup() async {
  let work = CaptureWork()
  var cleaned = false
  let accepted = work.start(.screenshot) {
    #expect(Task.isCancelled)
    cleaned = true
  }
  #expect(accepted)
  work.cancel()
  #expect(work.phase == .cancelling)
  let overlapping = work.start(.ruler) { Issue.record("Overlapping capture") }
  #expect(!overlapping)
  await work.waitForCurrentOperation()
  #expect(cleaned && work.phase == .idle)
}

@Test @MainActor func focusChangeDuringAsyncPreflightPreventsLoading() async {
  let center = NotificationCenter()
  var cancelled = 0
  let result = await SelectionPreparation().prepare(
    notifications: center,
    preflight: {
      await Task.yield()
      center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
      return true
    }, load: { Issue.record("Stale selection read the screen") }, cancel: { cancelled += 1 })
  #expect(!result && cancelled == 1)
}

@Test @MainActor func delayedCaptureRechecksWithoutReusingGrant() async {
  var granted = true
  let gate = ScreenCapturePermission(preflight: { granted })
  #expect(await gate.revalidate())
  granted = false
  #expect(await !gate.revalidate())
  #expect(gate.status == .blocked)
}

@Test @MainActor func asynchronousAreaDenialShowsOneHubBeforePicking() async {
  var count = 0
  let gate = ScreenCapturePermission(
    preflight: { true },
    asyncProbe: {
      await Task.yield(); return false
    })
  gate.guide = { _ in count += 1 }
  let app = AppController(
    screenPermission: gate, captureWork: CaptureWork(events: NotificationCenter()),
    privacyRules: PrivacyRuleBook())
  defer { NSStatusBar.system.removeStatusItem(app.item) }
  app.chooseArea(.area)
  app.chooseArea(.area)
  #expect(app.busy && app.picker == nil)
  await app.captureWork.waitForCurrentOperation()
  #expect(!app.busy && app.picker == nil && count == 1)
}

@Test(arguments: [false, true]) @MainActor func switchingApplicationsWhileCheckingConsentCancelsAreaSelection(
  privateReview: Bool
) async {
  let events = NotificationCenter()
  let gate = ScreenCapturePermission(asyncProbe: {
    await Task.yield()
    events.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
    return true
  })
  gate.guide = { _ in Issue.record("Stale hub") }
  let app = AppController(
    screenPermission: gate, captureWork: CaptureWork(events: events), privacyRules: PrivacyRuleBook())
  defer { NSStatusBar.system.removeStatusItem(app.item) }
  if privateReview { app.choosePrivateArea() } else { app.chooseArea(.area) }
  await app.captureWork.waitForCurrentOperation()
  #expect(!app.busy && app.picker == nil && gate.status == .notRequested)
}

@Test @MainActor func pendingPermissionReservesCaptureSlot() async {
  let gate = ScreenCapturePermission(asyncProbe: {
    await Task.yield(); return true
  })
  let app = AppController(
    screenPermission: gate, captureWork: CaptureWork(events: NotificationCenter()),
    privacyRules: PrivacyRuleBook())
  defer { NSStatusBar.system.removeStatusItem(app.item) }
  var delivered = false
  app.beginSelection { _ in delivered = true }
  let overlapping = app.captureWork.start(.screenshot) {}
  #expect(!overlapping)
  await app.captureWork.waitForCurrentOperation()
  #expect(delivered && !app.busy)
}

@Test @MainActor func accessHandoffReleasesObserverBeforeCountdown() async {
  let events = NotificationCenter()
  let work = CaptureWork(events: events)
  var completed = false
  work.checkAccess(probe: { true }) { granted in
    #expect(granted && work.phase == .idle)
    work.start(.ruler) {
      events.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
      completed = !Task.isCancelled
    }
  }
  #expect(work.phase == .checkingAccess)
  await work.waitForCurrentOperation()
  await work.waitForCurrentOperation()
  #expect(completed && work.phase == .idle)
}

@Test @MainActor func cancelledProbeCannotUseLateGrantOrCancelRetry() async {
  let events = NotificationCenter()
  let work = CaptureWork(events: events)
  var decisions = [Bool]()
  work.checkAccess(probe: { true }) { decisions.append($0) }
  events.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
  #expect(work.phase == .cancelling)
  work.checkAccess(probe: { true }) { _ in Issue.record("Concurrent probe") }
  await work.waitForCurrentOperation()
  work.checkAccess(probe: { true }) { decisions.append($0) }
  await work.waitForCurrentOperation()
  #expect(decisions == [false, true])
}

@Test @MainActor func oldActivationCallbackCannotCancelNextCheck() async {
  var callbacks: [@MainActor @Sendable () -> Void] = []
  var removed = 0
  let work = CaptureWork { callback in
    callbacks.append(callback)
    return { removed += 1 }
  }
  work.checkAccess(probe: { true }) { granted in
    #expect(granted && removed == 1)
  }
  await work.waitForCurrentOperation()
  work.checkAccess(probe: { true }) { granted in
    #expect(granted && removed == 2)
  }
  callbacks.first?()
  #expect(work.phase == .checkingAccess)
  await work.waitForCurrentOperation()
  #expect(removed == 2 && work.phase == .idle)
}
