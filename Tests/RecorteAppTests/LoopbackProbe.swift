import Darwin
import Foundation
import Testing

/// Probe the operating system independently. A failure in TemporaryLink must never
/// be interpreted as a reason to skip its integration test.
enum LoopbackProbe {
  static let denied = permissionDenied(error: bindError())
  static let shouldSkip = skip(denied: denied, environment: ProcessInfo.processInfo.environment)

  static func permissionDenied(error: Int32) -> Bool {
    error == EPERM || error == EACCES
  }

  static func skip(denied: Bool, environment: [String: String]) -> Bool {
    denied && environment["CI"] == nil && environment["RECORTE_REQUIRE_LOOPBACK"] != "1"
  }

  private static func bindError() -> Int32 {
    let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
    guard fd >= 0 else { return errno }
    defer { close(fd) }
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
    let size = socklen_t(address.sin_len)
    return withUnsafePointer(to: &address) { pointer in
      pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(fd, $0, size) == 0 ? 0 : errno
      }
    }
  }
}

@Test func loopbackProbeOnlySkipsExplicitLocalPermissionDenials() {
  for error in [Int32(0), EADDRINUSE, EADDRNOTAVAIL, EMFILE, EINVAL] {
    #expect(!LoopbackProbe.permissionDenied(error: error))
  }
  #expect(LoopbackProbe.permissionDenied(error: EPERM))
  #expect(LoopbackProbe.permissionDenied(error: EACCES))
  #expect(!LoopbackProbe.skip(denied: false, environment: [:]))
  #expect(LoopbackProbe.skip(denied: true, environment: [:]))
  #expect(!LoopbackProbe.skip(denied: true, environment: ["CI": "true"]))
  #expect(!LoopbackProbe.skip(denied: true, environment: ["RECORTE_REQUIRE_LOOPBACK": "1"]))
}
