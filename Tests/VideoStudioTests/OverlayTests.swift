import Foundation
import Testing
import VideoStudio

@Test(arguments: [CGSize(width: 320, height: 180), CGSize(width: 1200, height: 2000)])
func cameraAvoidsPointerAndFocusWithoutBouncing(size: CGSize) {
  let first = VideoOverlay.Corner.bottomRight
  let box = first.box(in: size)
  let mouse = CGPoint(x: box.midX, y: box.midY)
  let field = VideoOverlay.Corner.bottomLeft.box(in: size)
  let next = first.avoiding(mouse, focus: field, in: size)
  #expect(!next.bottom)
  #expect(next.avoiding(.zero, focus: nil, in: size) == next)
  #expect(CGRect(origin: .zero, size: size).contains(next.box(in: size)))
  #expect(first.avoiding(.zero, focus: box, in: size) != first)
}
