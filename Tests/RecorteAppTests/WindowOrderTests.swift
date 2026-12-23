import Testing

@testable import RecorteApp

struct WindowOrderTests {
  @Test func dockAppearsWithFirstWindowAndLeavesWithLast() {
    var windows = WindowOrder<String>()
    #expect(!windows.needsDockIcon)
    #expect(windows.target { _ in false } == nil)
    windows.open("editor")
    windows.open("studio")
    windows.open("ai")
    windows.open("privacy")
    #expect(windows.needsDockIcon)
    #expect(windows.target { _ in true } == "privacy")
    for window in ["studio", "privacy", "ai"] {
      windows.close(window)
      #expect(windows.needsDockIcon)
    }
    windows.close("editor")
    #expect(!windows.needsDockIcon)
    #expect(windows.target { _ in true } == nil)
  }

  @Test func reopeningPrioritizesMinimizedWindowsInFocusOrder() {
    var windows = WindowOrder<String>()
    windows.open("editor")
    windows.open("studio")
    windows.open("privacy")
    windows.focus("editor")
    #expect(windows.target { _ in false } == "editor")
    #expect(windows.target { $0 != "editor" } == "privacy")
    windows.close("privacy")
    #expect(windows.target { $0 != "editor" } == "studio")
    windows.close("studio")
    #expect(windows.target { _ in false } == "editor")
  }

  @Test func focusDoesNotRegisterOverlaysOrResurrectClosedWindows() {
    var windows = WindowOrder<Int>()
    windows.focus(9)
    #expect(!windows.needsDockIcon)
    windows.open(1)
    windows.open(2)
    windows.open(1)
    windows.focus(9)
    #expect(windows.items == [2, 1])
    #expect(windows.registrationOrder == [1, 2])
    windows.close(1)
    windows.focus(1)
    #expect(windows.items == [2])
  }
}
