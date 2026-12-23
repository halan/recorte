import AppKit
import Testing

@testable import RecorteApp

@Test func openingFrameIncludesChromeAndHonorsDisplayOrigin() {
  for screen in [
    CGRect(x: 0, y: 40, width: 1512, height: 915),
    CGRect(x: -1280, y: -250, width: 1280, height: 760),
    CGRect(x: 1512, y: 560, width: 2560, height: 1400),
  ] {
    let chrome = CGSize(width: 330, height: 130)
    for size in [
      CGSize(width: 300, height: 180), CGSize(width: 5000, height: 2000),
      CGSize(width: 900, height: 14000),
    ] {
      let frame = EditorSizing.openingFrame(on: screen, paper: size, chrome: chrome)
      #expect(screen.contains(frame))
      #expect(frame.width <= screen.width * 2 / 3 && frame.height <= screen.height * 2 / 3)
      let space = CGSize(width: frame.width - chrome.width, height: frame.height - chrome.height)
      let zoom = EditorSizing.zoom(paper: size, viewport: space)
      #expect(zoom <= 1 && zoom > 0)
      #expect(size.width * zoom <= space.width && size.height * zoom <= space.height)
      if size.width <= space.width && size.height <= space.height { #expect(zoom == 1) }
    }
  }
}

@Test @MainActor func screenshotScaleAppliesExactlyOnce() throws {
  let bitmap = try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 800,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32))
  let source = try #require(bitmap.cgImage)
  for originalDensity: CGFloat in [1, 2] {
    let png = try #require(source.pngData(scale: originalDensity))
    #expect(AIShare(image: source, scale: originalDensity).transfer.png == png)
    for scale: CGFloat in [1, 2] {
      let image = try #require(NSImage(captureData: png, scale: scale))
      #expect(image.size == CGSize(width: 1200 / scale, height: 800 / scale))
      #expect(image.pixelScale == scale)
      #expect(image.representations.first?.pixelsWide == 1200)
      #expect(image.representations.first?.pixelsHigh == 800)
    }
  }
}

@Test @MainActor func grantingAccessCannotResumeTheOriginalCapture() {
  var granted = false
  var requests = 0
  let access = ScreenCapturePermission(preflight: { granted })
  access.guide = { _ in
    requests += 1
    granted = true
  }
  #expect(!access.ensureAccess())
  #expect(access.status == .blocked)
  #expect(access.ensureAccess())
  #expect(access.status == .authorized)
  #expect(requests == 1)
}

@Test @MainActor func screenPermissionReopensTheHubAndRechecksAfterChanges() {
  var requests = 0
  var authorized = false
  let access = ScreenCapturePermission(preflight: { authorized })
  access.guide = { _ in requests += 1 }
  access.refresh()
  #expect(requests == 0 && access.status == .notRequested)
  #expect(!access.ensureAccess())
  #expect(access.status == .blocked)
  #expect(!access.ensureAccess())
  #expect(requests == 2)
  authorized = true
  #expect(access.ensureAccess())
  #expect(requests == 2)
  let allowed = ScreenCapturePermission(preflight: { true })
  allowed.guide = { _ in requests += 1 }
  #expect(allowed.ensureAccess())
  #expect(requests == 2)
}
