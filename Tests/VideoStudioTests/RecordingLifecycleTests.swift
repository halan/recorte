import Testing
import VideoStudio

@Test func stopDuringTransitionPublishesOnce() {
  for restart in [false, true] {
    var state = RecordingLifecycle()
    #expect(state.start() == true)
    #expect(state.started() == true)
    #expect(state.interrupt(restart: restart) == true)
    #expect(state.stop() == .wait)
    #expect(state.finishedPart() == .finish)
    #expect(state.stop() == .ignore)
    #expect(state.finishedPart() == .ignore)
    state.complete()
    #expect(state.start() == false)
    #expect(state.started() == false)
  }
}

@Test func restartAndResumeRequireNewSourceConfirmation() {
  var state = RecordingLifecycle()
  for restart in [false, true] {
    #expect(state.start() == true)
    #expect(state.started() == true)
    #expect(state.interrupt(restart: restart) == true)
    #expect(state.finishedPart() == (restart ? .restart : .pause))
    #expect(state.phase == .paused)
  }
  #expect(state.stop() == .finish)
  #expect(state.finishedPart() == .ignore)
}
