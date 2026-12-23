import AppKit
import AVFoundation
import Testing

@testable import RecorteApp

@Test func screenGuideOnlyClaimsAChangeForAnIncompatibleKnownGrant() {
  let previous = Data([1])
  #expect(ScreenGrantHistory.hint(previous: previous, local: true, matches: { _ in false }) == .changed)
  #expect(ScreenGrantHistory.hint(previous: previous, local: false, matches: { _ in true }) == .normal)
  #expect(ScreenGrantHistory.hint(previous: previous, local: true, matches: { _ in nil }) == .normal)
  #expect(ScreenGrantHistory.hint(previous: nil, local: true, matches: { _ in false }) == .unknownLocalBuild)
  #expect(ScreenGrantHistory.hint(previous: nil, local: false, matches: { _ in false }) == .normal)
}

@Test @MainActor func revokedWhileOpenReturnsToHubBeforeAnyScreenRead() {
  var authorization: Bool? = true
  var events = [String]()
  let probe = ScreenAccessProbe(current: { true }, fresh: { authorization })
  let access = ScreenCapturePermission(preflight: probe.allowed)
  access.willRequest = { events.append("cancel") }
  access.guide = { panes in
    #expect(panes == [.screen])
    events.append("hub")
  }
  func attempt() {
    if access.ensureAccess() { events.append("capture") }
  }
  attempt()
  authorization = false
  attempt()
  #expect(access.status == .blocked)
  authorization = nil
  attempt()
  authorization = true
  attempt()
  #expect(events == ["capture", "cancel", "hub", "cancel", "hub", "capture"])
}

@Test func deniedScreenAccessDoesNotStartAnotherProcess() {
  var called = false
  let probe = ScreenAccessProbe(
    current: { false },
    fresh: {
      called = true; return true
    })
  #expect(!probe.allowed())
  #expect(!called)
}

@Test @MainActor func screenHubCancelsBeforeAnImmediateGrant() {
  var events = [String]()
  var allowed = false
  let permission = ScreenCapturePermission(preflight: { allowed })
  permission.guide = { _ in
    events.append("hub")
    allowed = true
  }
  permission.willRequest = { events.append("cancel") }
  #expect(!permission.ensureAccess())
  #expect(events == ["cancel", "hub"])
  #expect(permission.ensureAccess())
}

@Test @MainActor func microphonePromptCancelsAndBlocksReentryUntilAnswered() throws {
  let permission = ScreenCapturePermission(preflight: { true })
  var events = [String]()
  var answer: (() -> Void)?
  permission.willRequest = { events.append("cancel") }
  let allowed = try permission.ensureMicrophone(status: .notDetermined) { finished in
    events.append("prompt")
    answer = finished
  }
  #expect(!allowed)
  #expect(events == ["cancel", "prompt"])
  #expect(permission.isRequesting)
  #expect(!permission.ensureAccess())
  answer?()
  #expect(!permission.isRequesting)
  #expect(try permission.ensureMicrophone(status: .authorized))
  #expect(throws: RecordingFailure.self) { try permission.ensureMicrophone(status: .denied) }
  #expect(events == ["cancel", "prompt"])
}

@Test @MainActor func requestingAutoScrollCancelsBeforePostingEvents() {
  let permission = ScreenCapturePermission(preflight: { true })
  var events = [String]()
  permission.willRequest = { events.append("close") }
  let requested = permission.requestScrollingAccess {
    events.append("prompt")
    return true
  }
  #expect(requested)
  #expect(
    !permission.requestScrollingAccess {
      events.append("repeat"); return false
    })
  #expect(events == ["close", "prompt"])
}

@Test @MainActor func interruptedSelectionDiscardsTheLateSnapshot() async {
  let center = NotificationCenter()
  var events = [String]()
  let ready = await SelectionPreparation().prepare(
    notifications: center, preflight: { true },
    load: {
      events.append("read")
      center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
      await Task.yield()
      events.append("returned")
    }, cancel: { events.append("cancel") })
  #expect(!ready)
  center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
  #expect(events == ["read", "cancel", "returned"])
}

@Test @MainActor func selectionRequiresUninterruptedAccessAndACompleteRead() async {
  let center = NotificationCenter()
  var cancellations = 0
  var reads = 0
  var granted = false
  func prepare(_ load: () async throws -> Void) async -> Bool {
    await SelectionPreparation().prepare(
      notifications: center, preflight: { granted },
      load: {
        reads += 1; try await load()
      }, cancel: { cancellations += 1 })
  }
  let denied = await prepare {}
  #expect(!denied && reads == 0)
  granted = true
  let failed = await prepare { throw CancellationError() }
  #expect(!failed)
  let revoked = await prepare { granted = false }
  #expect(!revoked)
  granted = true
  let ready = await prepare {}
  #expect(ready && reads == 3 && cancellations == 3)
  center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
  #expect(cancellations == 3)
}

@Test @MainActor func reportCancelsBeforeShowingAndWaitsForAllow() {
  var events = [String]()
  let access = ScreenCapturePermission(preflight: { false })
  access.willRequest = { events.append("cancel") }
  access.guide = { panes in
    events.append(panes == [.screen] ? "screen report" : "scroll report")
    if panes.count > 1 { #expect(panes == [.screen, .accessibility]) }
  }
  #expect(!access.ensureAccess())
  #expect(
    access.requestScrollingAccess {
      events.append("unexpected prompt"); return false
    })
  #expect(events == ["cancel", "screen report", "cancel", "scroll report"])
  #expect(PermissionPane.screen.url.absoluteString.hasSuffix("Privacy_ScreenCapture"))
  #expect(PermissionPane.accessibility.url.absoluteString.hasSuffix("Privacy_Accessibility"))
}

@Test func reportOnlyIncludesSelectedInputs() {
  #expect(PermissionPane.recording(camera: false, microphone: false) == [.screen])
  #expect(PermissionPane.recording(camera: true, microphone: false) == [.screen, .camera])
  #expect(PermissionPane.recording(camera: false, microphone: true) == [.screen, .microphone])
  #expect(PermissionPane.recording(camera: true, microphone: true) == [.screen, .camera, .microphone])
}

@Test func permissionGuideTracksBottomOfSettings() {
  let size = CGSize(width: 532, height: 110)
  for width in [800, 1440, 2560] {
    let visible = CGRect(x: -width, y: 20, width: width, height: 880)
    for y in [210, 240] {
      let settings = CGRect(x: -width + 40, y: y, width: 700, height: 600)
      let card = PermissionPane.accessibility.position(size: size, settings: settings, visible: visible)
      #expect(visible.contains(card))
      #expect(card.maxX == settings.maxX - 12)
      #expect(card.maxY < settings.midY)
      #expect(card.maxY + PermissionArrow.peakAboveCard + 8 <= settings.minY)
    }
  }
}

@Test func compactAccessibilityGuideStaysLeftOfList() {
  for width in [800, 1440, 2560] {
    let visible = CGRect(x: -width, y: 20, width: width, height: 720)
    for gap in [0, 40, 130] {
      let settings = CGRect(x: -width + 40, y: 20 + gap, width: 700, height: 570)
      let pane = PermissionPane.accessibility
      #expect(pane.besideList(settings: settings, visible: visible))
      let card = pane.position(size: CGSize(width: 160, height: 210), settings: settings, visible: visible)
      #expect(visible.contains(card))
      #expect(card.maxX + PermissionArrow.peakAboveCard + 12 < settings.minX + 200)
    }
  }
}

@Test func permissionArrowHopsBeyondTheCardAndRestsWithReducedMotion() {
  let normal = [0.0, 0.39, 0.78, 0.92, 1.2].map {
    PermissionArrow.height(at: $0, reduceMotion: false)
  }
  #expect(normal == [0, 34, 0, 5, 0])
  for t in [0.0, 0.39, 1.2, 5.0] {
    #expect(PermissionArrow.height(at: t, reduceMotion: true) == 12)
  }
}

@Test func screenGuideTargetsScreenListInsteadOfAudioOnly() {
  let visible = CGRect(x: -1440, y: 0, width: 1440, height: 1200)
  for height in [686, 920] {
    let settings = CGRect(x: -1300, y: 64, width: 740, height: height)
    let firstListBottom = settings.maxY - 447
    let audioOnlyTop = settings.maxY - 519
    let card = PermissionPane.screen.position(
      size: CGSize(width: 532, height: 106),
      settings: settings, visible: visible, listDepth: 447)
    let tip = card.maxY - 40 + 8 + 27 + PermissionArrow.height(at: 0.39, reduceMotion: false)
    #expect((44...48).contains(firstListBottom - card.maxY))
    #expect(tip + 12 <= firstListBottom)
    #expect(tip > audioOnlyTop)
    #expect(settings.contains(card))
  }
}

@Test func withoutAXTheGuideClearsTheRowsAndStaysAboveAudioOnly() {
  for (height, listDepth): (CGFloat, CGFloat) in [(500, 302), (686, 447), (920, 447)] {
    let settings = CGRect(x: -880, y: 20, width: 740, height: height)
    let card = PermissionPane.screen.position(
      size: CGSize(width: 532, height: 106),
      settings: settings, visible: settings)
    let bottomOfList = settings.maxY - listDepth
    let peak = card.maxY + PermissionArrow.peakAboveCard
    #expect((44...48).contains(bottomOfList - card.maxY))
    #expect(peak + 12 <= bottomOfList)
    #expect(settings.contains(card))
  }
}

@Test func screenGuideUsesShorterListGeometryWhenAvailable() {
  let window = CGRect(x: 50, y: 20, width: 740, height: 700)
  let row = CGRect(x: 265, y: 558, width: 460, height: 40)
  let list = CGRect(x: 265, y: 398, width: 460, height: 200)
  let audio = CGRect(x: 265, y: 140, width: 460, height: 190)
  #expect(PermissionPane.firstListDepth([row, audio], in: window.size) == nil)
  let depth = PermissionPane.firstListDepth([row, list, audio], in: window.size)
  #expect(depth == 302)
  let card = PermissionPane.screen.position(
    size: CGSize(width: 532, height: 106),
    settings: window, visible: window, listDepth: depth)
  #expect(card.maxY == window.minY + list.minY - 46)
}

@Test @MainActor func onlyASingleMissingScreenPermissionCanOpenSettingsAutomatically() {
  let report = PermissionReport([.screen], granted: [], automatic: true)
  #expect(report.openingScreenSettings && report.granted.isEmpty)
  #expect(!PermissionReport([.screen], granted: [.screen], automatic: true).openingScreenSettings)
  #expect(!PermissionReport([.screen], granted: [], automatic: false).openingScreenSettings)
  for panes: [PermissionPane] in [
    [.accessibility], [.camera], [.microphone],
    [.screen, .accessibility], [.screen, .camera, .microphone],
  ] {
    #expect(!PermissionReport(panes, granted: [], automatic: true).openingScreenSettings)
  }
}

@Test @MainActor func aNewProcessReadsScreenAccessBeforeOpeningTheHub() {
  var granted = false
  var reports = 0
  func freshProcess() -> ScreenCapturePermission {
    let access = ScreenCapturePermission(preflight: { granted })
    access.guide = { panes in
      #expect(panes == [.screen])
      reports += 1
    }
    return access
  }
  #expect(!freshProcess().ensureAccess())
  #expect(reports == 1)
  granted = true
  #expect(freshProcess().ensureAccess())
  #expect(reports == 1)
}

@Test @MainActor func removalNeedsStableEvidenceAndNeverGrantsPermission() {
  let steps = ScreenListRecovery(.changed)
  let before = ScreenListSample(rows: 8, containsRecorte: true, depth: 447)
  let after = ScreenListSample(rows: 7, containsRecorte: false, depth: 407)
  steps.update(before)
  for _ in 0..<2 { steps.update(.init(rows: 8, containsRecorte: false, depth: 447)) }
  #expect(!steps.adding)
  steps.update(.init(rows: 7, containsRecorte: true, depth: 407))
  steps.update(before)
  steps.update(after)
  steps.update(nil)
  steps.update(after)
  #expect(!steps.adding)
  steps.update(after)
  #expect(steps.adding && !steps.watching)
  steps.toggleStep()
  steps.update(after)
  #expect(!steps.adding && !steps.watching)
  steps.toggleStep()
  #expect(steps.adding)
  #expect(!ScreenListRecovery(.normal).watching)
}

@Test @MainActor func lastRowRequiresPositiveFooterEvidence() {
  let steps = ScreenListRecovery(.changed)
  let empty = ScreenListSample(rows: 0, containsRecorte: false, depth: 126)
  steps.update(empty)
  steps.update(empty)
  #expect(!steps.adding)
  steps.update(.init(rows: 1, containsRecorte: true, depth: 166))
  steps.update(nil)
  steps.update(empty)
  #expect(!steps.adding)
  steps.update(empty)
  #expect(steps.adding)
}

@Test @MainActor func alreadyAbsentRequiresTwoCompleteReadings() {
  let steps = ScreenListRecovery(.unknownLocalBuild)
  let sample = ScreenListSample(rows: 7, containsRecorte: false, depth: 407)
  steps.update(sample)
  steps.update(nil)
  steps.update(sample)
  #expect(!steps.adding)
  steps.update(sample)
  #expect(steps.adding)
}

@Test @MainActor func renderedArrowNeverPaintsTheListFooter() throws {
  // Clip the drawing to the footer itself. Any nonzero alpha is a collision.
  for scale in [1, 2] {
    let display = CGRect(x: -1440, y: -200, width: 1440, height: 1100)
    for (height, depth): (CGFloat, CGFloat) in [(500, 302), (686, 447), (920, 447)] {
      let settings = CGRect(x: -1000, y: -190, width: 700, height: height)
      let guide = PermissionPane.screen.position(
        size: CGSize(width: 532, height: 138),
        settings: settings, visible: display, listDepth: depth)
      let gap = settings.maxY - depth - guide.maxY
      func paintsFooter(_ gap: CGFloat, _ offset: CGFloat) throws -> Bool {
        let width = 64 * scale, height = 24 * scale
        let context = try #require(
          CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        PermissionArrow.draw(
          at: CGPoint(
            x: 32,
            y: PermissionArrow.baseInset + offset
              - PermissionArrow.cardOverlap - gap))
        let data = try #require(context.data)
        return UnsafeRawBufferPointer(start: data, count: width * height * 4).contains { $0 != 0 }
      }
      let peak = PermissionArrow.height(at: 0.39, reduceMotion: false)
      #expect(try paintsFooter(12, peak))  // Previous placement must fail this pixel check.
      for offset in [peak, PermissionArrow.height(at: 0.39, reduceMotion: true), 0] {
        #expect(try !paintsFooter(gap, offset))
      }
    }
  }
}

@Test @MainActor func scrollingRechecksTrustOnRetryAndRevocation() {
  var trusted = false
  var prompts = 0
  var events = 0
  let point = CGPoint(x: 110, y: 80)
  func makeSession() -> ScrollSession {
    let session = ScrollSession()
    session.rect = CGRect(x: 0, y: 0, width: 240, height: 180)
    session.authorizeAuto = { trusted }
    session.showScrollingGuide = { done in
      prompts += 1; done()
    }
    session.targetAt = { _ in ScrollTarget(pid: 123, window: 456) }
    session.postWheel = { _, _, _, _ in
      events += 1
      return true
    }
    return session
  }
  let denied = makeSession()
  #expect(!denied.armSuggestedScroll(at: point))
  trusted = true
  #expect(denied.closed && prompts == 1 && events == 0)
  let retry = makeSession()
  #expect(retry.armSuggestedScroll(at: point))
  #expect(retry.automatic && prompts == 1 && events == 0)
  retry.close()
  trusted = false
  let manual = makeSession()
  manual.count = 1
  manual.toggleAuto()
  #expect(prompts == 2, "Auto must open the permissions hub immediately")
  #expect(manual.needsAccessibility && !manual.automatic && events == 0)
  trusted = true
  manual.toggleAuto()
  #expect(!manual.needsAccessibility && manual.automatic && events == 1)
  manual.close()
  trusted = false
  #expect(!makeSession().armSuggestedScroll(at: point))
  #expect(prompts == 3 && events == 1)
}

@Test @MainActor func accessibilityPreferencesRecheckBeforeRouting() {
  let permission = ScreenCapturePermission(preflight: { true })
  var allowed = false
  var hubs = 0
  var urls: [URL] = []
  permission.accessibilityAllowed = { allowed }
  permission.guide = { panes in
    #expect(panes == [.screen, .accessibility])
    hubs += 1
  }
  for state in [false, true, false] {
    allowed = state
    permission.openAccessibilityPreferences { urls.append($0) }
  }
  #expect(hubs == 2)
  #expect(urls == [PermissionPane.accessibility.url])
}
