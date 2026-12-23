import AppKit
import Testing
@testable import RecorteApp

private struct SettingsList {
  var rows = 8
  var recorte: Int? = 7
  var top: CGFloat = 102
  var rowHeight: CGFloat = 40
  var footer: CGFloat = 24
  var windowHeight: CGFloat = 686
  var labels = true
  var descriptionOnly = false
  var toggleRole = "AXSwitch"
  var missing: Int?
  var mergedButtons = false
  var footerVisible = true

  func read() -> ScreenListSample? {
    let bounds = CGRect(x: -1320, y: -730, width: 700, height: windowHeight)
    let height = CGFloat(rows) * rowHeight + footer
    let list = CGRect(x: 220, y: windowHeight - top - height, width: 460, height: height)
    let scroll = CGRect(x: 200, y: 0, width: 500, height: windowHeight - 40)
    struct Node {
      let id: Int
      let attributes: [String: String]
    }
    return ScreenListSample.interpret(
      bounds: bounds, frames: [list, scroll],
      item: { x, screenY -> Node? in
        let localY = screenY - bounds.minY - top
        guard localY >= 0, localY < height else { return nil }
        let index = Int(localY / rowHeight)
        if index >= rows {
          guard footerVisible, x < list.minX + 52 else { return nil }
          return Node(
            id: mergedButtons || x < list.minX + 25 ? -1 : -2,
            attributes: [kAXRoleAttribute: kAXButtonRole])
        }
        guard index != missing else { return nil }
        let name = index == recorte ? "Recorte" : "Demo \(index)"
        if abs(x - (list.maxX - 28)) <= 14 {
          var attributes = [kAXRoleAttribute: toggleRole]
          if !labels { attributes[descriptionOnly ? kAXDescriptionAttribute : kAXTitleAttribute] = name }
          return Node(id: index, attributes: attributes)
        }
        guard labels, (list.minX + 40...list.minX + 100).contains(x) else { return nil }
        return Node(
          id: index + 100, attributes: [kAXRoleAttribute: kAXStaticTextRole, kAXValueAttribute: name])
      }, string: { $0.attributes[$1] },
      centerY: {
        bounds.minY + top + (CGFloat($0.id) + 0.5) * rowHeight
      }, same: { $0.id == $1.id })
  }
}

@Test func readSettingsControlsFromLabelsTitlesAndDescriptions() {
  for count in [1, 8, 24] {
    for style in 0...2 {
      let fixture = SettingsList(
        rows: count, recorte: count - 1, windowHeight: 1200,
        labels: style == 0, descriptionOnly: style == 2, toggleRole: style == 1 ? kAXCheckBoxRole : "AXSwitch"
      )
      #expect(fixture.read() == .init(rows: count, containsRecorte: true, depth: CGFloat(count * 40 + 126)))
    }
  }
  #expect(SettingsList(rows: 0).read()?.rows == 0)
  #expect(SettingsList(rows: 0, mergedButtons: true).read() == nil)
  #expect(SettingsList(recorte: nil).read()?.containsRecorte == false)
}

@Test func incompleteOrScrolledListCannotProveRemoval() {
  #expect(SettingsList(top: 32).read() == nil)
  #expect(SettingsList(rowHeight: 44).read() == nil)
  // Both layouts have an apparently valid multiple of 40 pt. A fixed stride
  // would skip Recorte in the first, and count a switch twice in the second.
  #expect(SettingsList(rows: 10, recorte: 4, rowHeight: 36).read() == nil)
  #expect(SettingsList(rows: 10, recorte: 4, rowHeight: 44).read() == nil)
  #expect(SettingsList(rows: 25, windowHeight: 1400).read() == nil)
  #expect(SettingsList(rows: 16).read() == nil)
  #expect(SettingsList(missing: 4).read() == nil)
  #expect(SettingsList(toggleRole: kAXButtonRole).read() == nil)
  #expect(SettingsList(footerVisible: false).read() == nil)
  #expect(SettingsList(mergedButtons: true).read() == nil)
}

@Test @MainActor func removingAnotherAppAndScrollingDoNotAdvanceRecovery() {
  let steps = ScreenListRecovery(.changed)
  steps.update(SettingsList().read())
  for _ in 0..<2 {
    steps.update(SettingsList(rows: 7, recorte: 6).read())
    steps.update(SettingsList(rows: 6, recorte: nil, top: 62).read())
    steps.update(SettingsList(rows: 6, recorte: nil, missing: 3).read())
  }
  #expect(!steps.adding)
  for _ in 0..<2 { steps.update(SettingsList(rows: 6, recorte: nil).read()) }
  #expect(steps.adding)
}
