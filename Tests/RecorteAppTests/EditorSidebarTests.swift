import AppKit
import ImageEditing
import Testing

@testable import RecorteApp

@Test func toolRailTightensSpacingBeforeShrinkingButtons() {
  let count = AnnotationTool.drawingTools.count + 3
  #expect(count == 13)
  for height in 250...700 {
    let rail = ToolRailLayout(height: CGFloat(height), count: count)
    let total =
      CGFloat(count) * rail.rowHeight + CGFloat(count + 1) * rail.spacing + 2
      * (rail.inset + rail.dividerHeight)
    #expect((28...33).contains(rail.rowHeight))
    if height >= 398 { #expect(total <= CGFloat(height) + 0.001) }
    if height >= 463 { #expect(rail.rowHeight == 33) }
    if height >= 491 { #expect(rail.spacing == 2) }
  }
}

@Test func sidebarHintsFollowScrollAndResize() {
  func hints(_ offset: CGFloat, _ height: CGFloat = 300) -> SidebarScrollMetrics {
    SidebarScrollMetrics(offset: offset, content: 500, viewport: height)
  }
  for offset: CGFloat in [-8, 0, 0.5] {
    #expect(!hints(offset).above && hints(offset).below)
    #expect(!hints(offset, 500).above && !hints(offset, 500).below)
  }
  #expect(hints(100).above && hints(100).below)
  #expect(hints(200).above && !hints(200).below)
  #expect(hints(210).above && !hints(210).below)
  #expect(!hints(0, 600).above && !hints(0, 600).below)
  #expect(hints(0, 499).below)
}

@Test func sidebarPagesKeepContextAndReachBothEnds() {
  let properties = SidebarScrollMetrics(offset: 0, content: 435, viewport: 232)
  #expect(properties.pageAnchor(up: false) < 1)
  let compact = SidebarScrollMetrics(offset: 0, content: 464, viewport: 261)
  #expect(compact.pageAnchor(up: false) == 1)
  let objects = SidebarScrollMetrics(offset: 244, content: 1300, viewport: 300)
  #expect(objects.pageAnchor(up: true) == 0)
  #expect(objects.pageAnchor(up: false) == 0.488)
  let end = SidebarScrollMetrics(offset: 203, content: 464, viewport: 261)
  #expect(end.pageAnchor(up: true) == 0)
}

@Test func oneShapesButtonKeepsGeometrySeparateFromFill() {
  let variants = AnnotationTool.rectangle.options.map(\.tool)
  #expect(variants == [.rectangle, .ellipse])
  #expect(variants.map { $0.presentation.shortcut } == ["r", "o"])
  #expect(variants.allSatisfy { $0.group == .rectangle && AnnotationTool.openingTools.contains($0) })
  #expect(AnnotationTool.drawingTools.filter { $0.group == .rectangle } == [.rectangle])
}

@Test func shapeFilterLevelsAreIndependentAndClampedToWholeSourcePixels() {
  var fill = ShapeAppearance(style: .pixelate)
  fill.level = 37.6
  fill.style = .blur
  #expect(fill.level == 12)
  fill.level = 100
  #expect(fill.level == 80)
  fill.style = .pixelate
  #expect(fill.level == 38)
  fill.level = -1
  #expect(fill.level == 2)
  fill.level = .nan
  #expect(fill.level == 2)
  fill.style = .blur
  #expect(fill.level == 80)
}

@Test @MainActor func copyAreaAndPreviewsUseDistinctSymbols() {
  let copy = AnnotationTool.copyArea.presentation.symbol
  let previews = SettingsPage.quick.item.1
  #expect(copy == "rectangle.on.rectangle")
  #expect(previews == PreviewStack.symbol)
  #expect(previews != copy && previews != "pip")
  #expect(SettingsPage.allCases.allSatisfy { $0.item.1 != copy })
  #expect(NSImage(systemSymbolName: previews, accessibilityDescription: nil) != nil)
}
