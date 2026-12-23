import ApplicationServices
import Capture
import Vision

/// Read geometry only. Never request trust or collect titles, values or links.
package enum SelectionGeometryReader {
  package static func ancestors(pid: pid_t, point: CGPoint, display: CGRect) async -> [CGRect] {
    guard AXIsProcessTrusted(), pid != getpid(), !Task.isCancelled else { return [] }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.08)
    var element: AXUIElement?
    guard
      AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &element) == .success
    else { return [] }
    var frames: [CGRect] = []
    for _ in 0..<20 {
      guard let item = element, !Task.isCancelled else { break }
      AXUIElementSetMessagingTimeout(item, 0.08)
      func value(_ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, key as CFString, &result) == .success else {
          return nil
        }
        return result
      }
      var origin = CGPoint.zero
      var size = CGSize.zero
      if let position = value(kAXPositionAttribute), let dimensions = value(kAXSizeAttribute),
        CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID(),
        AXValueGetValue(position as! AXValue, .cgPoint, &origin),
        AXValueGetValue(dimensions as! AXValue, .cgSize, &size)
      {
        let rect = CGRect(origin: origin, size: size)
        if rect.contains(point) { frames.append(rect) }
      }
      guard let parent = value(kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID()
      else { break }
      element = (parent as! AXUIElement)
    }
    return frames.map {
      CGRect(
        x: $0.minX - display.minX, y: display.maxY - $0.maxY, width: $0.width, height: $0.height)
    }
  }

  package static func text(in image: CGImage, size: CGSize) async -> [CGRect] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .fast
    request.usesLanguageCorrection = false
    guard !Task.isCancelled else { return [] }
    do { try VNImageRequestHandler(cgImage: image).perform([request]) } catch { return [] }
    let lines = (request.results ?? []).prefix(512).map {
      let rect = $0.boundingBox
      return CGRect(
        x: rect.minX * size.width, y: rect.minY * size.height,
        width: rect.width * size.width, height: rect.height * size.height
      )
      .insetBy(dx: -2, dy: -2)
    }
    return lines + SelectionTargets.textBlocks(lines)
  }
}
