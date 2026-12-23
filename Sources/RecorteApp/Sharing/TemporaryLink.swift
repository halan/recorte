import Network
import SwiftUI

struct LocalEndpoint {
  let address: IPv4Address
  let mask: Data
  func contains(_ peer: IPv4Address) -> Bool {
    zip(zip(address.rawValue, peer.rawValue), mask).allSatisfy { pair, bits in
      (pair.0 & bits) == (pair.1 & bits)
    }
  }

  static func first() -> Self? {
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0 else { return nil }
    defer { freeifaddrs(list) }
    var next = list
    while let entry = next?.pointee {
      next = entry.ifa_next
      guard String(cString: entry.ifa_name).hasPrefix("en"),
        let ip = entry.ifa_addr, ip.pointee.sa_family == AF_INET,
        let mask = entry.ifa_netmask
      else { continue }
      func bytes(_ pointer: UnsafeMutablePointer<sockaddr>) -> Data {
        pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { p in
          withUnsafeBytes(of: p.pointee.sin_addr) { Data($0) }
        }
      }
      let data = bytes(ip)
      guard
        data[0] == 10 || (data[0] == 192 && data[1] == 168)
          || (data[0] == 172 && (16...31).contains(data[1])),
        let address = IPv4Address(data)
      else { continue }
      return LocalEndpoint(address: address, mask: bytes(mask))
    }
    return nil
  }
}

struct LinkGrant {
  enum Reply: Equatable {
    case receiveMore, close, send(Data)
  }

  static let headerLimit = 8192
  private static let terminator = Data("\r\n\r\n".utf8)
  let path = "/" + UUID().uuidString
  let deadline: ContinuousClock.Instant

  func reply(to request: Data, finished: Bool, png: Data, now: ContinuousClock.Instant = .now) -> Reply {
    guard now < deadline, request.count <= Self.headerLimit else { return .close }
    guard request.range(of: Self.terminator) != nil else {
      return finished || request.count == Self.headerLimit ? .close : .receiveMore
    }
    guard let line = String(data: request, encoding: .utf8)?.components(separatedBy: "\r\n").first,
      line == "GET \(path) HTTP/1.1" || line == "GET \(path) HTTP/1.0"
    else { return .close }
    let headers =
      "HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: \(png.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
    return .send(Data(headers.utf8) + png)
  }
}

@MainActor final class TemporaryLink: ObservableObject {
  @Published private(set) var link = ""
  @Published private(set) var status = ""
  private var listener: NWListener?
  private var connections = [NWConnection]()
  private var timer: Task<Void, Never>?
  private var grant: LinkGrant?

  func stop() {
    grant = nil
    timer?.cancel()
    listener?.cancel()
    listener = nil
    for peer in connections { peer.cancel() }
    connections.removeAll()
    link = ""
    status = L("Link closed")
  }

  func start(_ data: Data, endpoint: LocalEndpoint) throws {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(endpoint.address), port: .any)
    let server = try NWListener(using: parameters)
    listener = server
    grant = LinkGrant(deadline: .now.advanced(by: .seconds(300)))
    status = L("Starting…")
    server.stateUpdateHandler = { [weak self] state in
      Task { @MainActor in
        guard let self, let server = self.listener else { return }
        switch state {
        case .ready:
          if let port = server.port, let grant = self.grant {
            self.link = "http://\(endpoint.address):\(port.rawValue)\(grant.path)"
            self.status = L("Expires in five minutes")
          }
        case .failed(let error):
          self.stop()
          self.status = error.localizedDescription
        default: break
        }
      }
    }
    server.newConnectionHandler = { [weak self] connection in
      Task { @MainActor in
        guard let self, self.grant != nil, self.connections.count < 8,
          case let .hostPort(.ipv4(ip), _) = connection.endpoint, endpoint.contains(ip)
        else { connection.cancel(); return }
        self.accept(connection, data: data)
      }
    }
    server.start(queue: .main)
    timer = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(300)) } catch { return }
      self?.stop()
    }
  }

  private func accept(_ peer: NWConnection, data: Data) {
    connections.append(peer)
    peer.stateUpdateHandler = { [weak self, weak peer] state in
      if case .cancelled = state {
        Task { @MainActor in self?.connections.removeAll { $0 === peer } }
      }
    }
    peer.start(queue: .main)
    Task { [weak peer] in
      try? await Task.sleep(for: .seconds(20))
      peer?.cancel()
    }
    receive(peer, data: data, prefix: Data())
  }

  private func receive(_ peer: NWConnection, data: Data, prefix: Data) {
    let remaining = LinkGrant.headerLimit - prefix.count
    peer.receive(minimumIncompleteLength: 1, maximumLength: remaining) { [weak self] chunk, _, done, error in
      Task { @MainActor in
        guard let self, let chunk, error == nil, let grant = self.grant else { peer.cancel(); return }
        let bytes = prefix + chunk
        switch grant.reply(to: bytes, finished: done, png: data) {
        case .receiveMore:
          self.receive(peer, data: data, prefix: bytes)
        case .close:
          peer.cancel()
        case .send(let response):
          peer.send(content: response, completion: .contentProcessed { _ in peer.cancel() })
        }
      }
    }
  }
}

struct LinkPanel: View {
  @ObservedObject var service: TemporaryLink
  @State private var copied = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(service.status).font(.headline)
      if !service.link.isEmpty {
        Text(verbatim: service.link).textSelection(.enabled).font(.system(.body, design: .monospaced))
        HStack {
          Button(copied ? L("Copied") : L("Copy")) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(service.link, forType: .string)
            copied = true
          }
          Button(L("Revoke")) { service.stop() }
        }
      }
    }.padding(20).frame(width: 440, height: 170)
  }
}

private final class LinkWindow: NSWindow {
  let service = TemporaryLink()
  override func close() { service.stop(); super.close() }
}

extension Editor {
  func shareTemporarily(_ data: Data) {
    guard let owner = router as? AppController else { return }
    guard let endpoint = LocalEndpoint.first() else { info(L("No private network found.")); return }
    let alert = NSAlert()
    alert.messageText = L("Expiring link…")
    alert.informativeText = L(
      "Anyone on this subnet with the link can download this PNG for five minutes over unencrypted HTTP. Use only on a trusted network."
    )
    alert.addButton(withTitle: L("Cancel"))
    alert.addButton(withTitle: L("Share…"))
    guard alert.runModal() == .alertSecondButtonReturn else { return }
    let window = LinkWindow(
      contentRect: CGRect(x: 0, y: 0, width: 440, height: 170),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    do {
      try window.service.start(data, endpoint: endpoint)
      window.title = L("Expiring link…")
      window.contentView = NSHostingView(rootView: LinkPanel(service: window.service))
      window.center()
      owner.presentWindow(window)
    } catch { NSApp.presentError(error) }
  }
}
