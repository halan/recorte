import Testing

@testable import RecorteApp

@Test func timelineTicksUseSimpleIntervalsAndLeaveRoomForLabels() {
  #expect(timelineInterval(duration: 20, width: 1072) == 2)
  #expect(timelineInterval(duration: 20, width: 672) == 5)
  #expect(timelineInterval(duration: 0.5, width: 672) == 0.1)
  #expect(timelineInterval(duration: 3600, width: 900) == 500)
}
