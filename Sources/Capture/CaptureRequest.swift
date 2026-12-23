import CoreGraphics
import Foundation

package enum CaptureTarget: Equatable, Sendable {
  case region(CGRect)
  case window(omitShadow: Bool)
  case selectedWindow(id: CGWindowID, frame: CGRect, omitShadow: Bool)
  case display(Int)
  case allDisplays(Int)
  case launcher(windowID: Int)
}

package struct CaptureRequest: Equatable, Sendable {
  package let target: CaptureTarget
  package let sound: Bool
  package let delay: Int
  package let showPointer: Bool

  package init(
    target: CaptureTarget, sound: Bool = false, delay: Int = 0, showPointer: Bool = false
  ) {
    self.target = target
    self.sound = sound
    self.delay = max(0, delay)
    self.showPointer = showPointer
  }

  package static func canUseSnapshot(
    allInOne: Bool, delay: Int, showPointer: Bool, hideDesktop: Bool
  ) -> Bool {
    allInOne && delay == 0 && !showPointer && !hideDesktop
  }
}

package protocol ScreenCapturing: Sendable {
  func capture(_ request: CaptureRequest) throws -> [Data]
}
