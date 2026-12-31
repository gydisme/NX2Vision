import Foundation
import Network

// The iPhone shell supplies RoomMenu.strings. Keep the existing visionOS UI copy.
func roomText(_ english: String, vision: String) -> String {
  #if os(iOS)
  return NSLocalizedString(english, tableName: "RoomMenu", comment: "")
  #else
  return vision
  #endif
}

// Serve only the bundled controller and a single SDP exchange on the selected LAN address.
@MainActor
final class RoomServer {
  var onURL: ((URL) -> Void)?
  var onOffer: ((String, @escaping @Sendable (String?) -> Void) -> Void)?
  var onFailure: ((String) -> Void)?
  private let page: Data
  private let address: String
  private let iceAddress: String
  private let listener: NWListener
  private var invite = Invitation(now: ProcessInfo.processInfo.systemUptime)
  private var authority = ""
  private var clients = [ObjectIdentifier: NWConnection]()
  private var stopped = false

  struct LANAddress {
    let name: String
    let type: Int32
    let ip: String
    var isV4: Bool { IPv4Address(ip) != nil }
    static func select(_ entries: [Self], interfaces: [String]) -> String? {
      let usable = entries.filter { item in
        let known = item.type == IFRTYPE_FUNCTIONAL_WIFI_INFRA
        let fallback = item.type <= 0 && interfaces.contains(item.name)
        guard known || fallback else { return false }
        if let v4 = IPv4Address(item.ip) {
          return !v4.isLoopback && !v4.isLinkLocal && !v4.isMulticast && v4 != .any
        }
        guard let v6 = IPv6Address(item.ip) else { return false }
        return !v6.isLoopback && !v6.isLinkLocal && !v6.isMulticast && v6 != .any
          && v6.interface == nil
      }
      for group in [usable.filter({ $0.isV4 }), usable] {
        for name in interfaces {
          if let entry = group.first(where: { $0.name == name }) { return entry.ip }
        }
        if let first = group.first { return first.ip }
      }
      return nil
    }
  }

  private static func addresses() -> [LANAddress] {
    var first: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&first) == 0, let first else { return [] }
    defer { freeifaddrs(first) }
    var entries = [LANAddress]()
    for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
      let link = ptr.pointee
      guard link.ifa_flags & UInt32(IFF_UP) != 0,
        link.ifa_flags & UInt32(IFF_LOOPBACK | IFF_POINTOPOINT) == 0,
        let addr = link.ifa_addr,
        addr.pointee.sa_family == AF_INET || addr.pointee.sa_family == AF_INET6
      else { continue }
      var ip = [CChar](repeating: 0, count: Int(NI_MAXHOST))
      if getnameinfo(
        addr, socklen_t(addr.pointee.sa_len), &ip, socklen_t(ip.count), nil, 0, NI_NUMERICHOST) == 0
      {
        entries.append(
          LANAddress(
            name: String(cString: link.ifa_name),
            type: RoomInterfaceType(link.ifa_name), ip: String(cString: ip)))
      }
    }
    return entries
  }

  enum LookupError: Error { case permission, noAddress, offline }
  static func wifi() async throws -> String {
    let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
    monitor.pathUpdateHandler = { _ in }
    monitor.start(queue: .main)
    var route: NWConnection?
    defer {
      monitor.cancel()
      route?.cancel()
    }
    // A path change and DHCP can finish after the user taps Invite.
    for _ in 0..<24 {
      try await Task.sleep(for: .milliseconds(200))
      let path = monitor.currentPath
      if path.unsatisfiedReason == .localNetworkDenied { throw LookupError.permission }
      let names = path.availableInterfaces.filter { $0.type == .wifi }.map(\.name)
      if let ip = LANAddress.select(addresses(), interfaces: names) { return ip }
      // When enumeration is unavailable, ask the OS for the source address
      // on the Wi-Fi route to the local router. No payload is sent.
      if route == nil, let gateway = path.gateways.first,
        case .hostPort(let host, _) = gateway
      {
        let params = NWParameters.udp
        params.requiredInterfaceType = .wifi
        route = NWConnection(host: host, port: 9, using: params)
        route?.start(queue: .main)
      }
      if let current = route?.currentPath {
        if current.unsatisfiedReason == .localNetworkDenied { throw LookupError.permission }
        if case .hostPort(let host, _) = current.localEndpoint, current.usesInterfaceType(.wifi) {
          let bytes: Data
          let family: Int32
          switch host {
          case .ipv4(let addr):
            bytes = addr.rawValue
            family = AF_INET
          case .ipv6(let addr):
            bytes = addr.rawValue
            family = AF_INET6
          default: continue
          }
          var ip = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
          let size = socklen_t(ip.count)
          guard bytes.withUnsafeBytes({ inet_ntop(family, $0.baseAddress, &ip, size) != nil })
          else { continue }
          let entry = LANAddress(
            name: "", type: IFRTYPE_FUNCTIONAL_WIFI_INFRA, ip: String(cString: ip))
          if let selected = LANAddress.select([entry], interfaces: []) { return selected }
        }
      }
    }
    throw monitor.currentPath.status == .satisfied ? LookupError.noAddress : LookupError.offline
  }

  static func authority(_ address: String, port: NWEndpoint.Port) -> String {
    let host = address.contains(":") ? "[\(address)]" : address
    return "\(host):\(port)"
  }

  init(page: URL, address: String, iceAddress: String? = nil) throws {
    self.page = try Data(contentsOf: page)
    self.address = address
    self.iceAddress = iceAddress ?? address
    let params = NWParameters.tcp
    // Safari scopes storage to host and port. Each room still has a fresh one-use key.
    params.allowLocalEndpointReuse = true
    params.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(address), port: 48627)
    params.acceptLocalOnly = true
    listener = try NWListener(using: params)
  }
  func start() {
    listener.stateUpdateHandler = { [weak self] state in
      MainActor.assumeIsolated {
        guard let self, !self.stopped else { return }
        switch state {
        case .ready:
          guard let port = self.listener.port, let key = self.invite.fragment else { return }
          self.authority = Self.authority(self.address, port: port)
          if let url = URL(string: "http://\(self.authority)/#\(key)") { self.onURL?(url) }
        case .failed(.posix(.EADDRINUSE)): self.onFailure?(roomText("Port busy. Try again.", vision: "邀請連接埠使用中，請稍後再試。"))
        case .failed: self.onFailure?(roomText("Allow local network access in Settings.", vision: "無法開啟區網邀請，請確認已允許 NX2Vision 使用本機網路。"))
        default: break
        }
      }
    }
    listener.newConnectionHandler = { [weak self] client in
      MainActor.assumeIsolated {
        guard let self, !self.stopped, self.clients.count < 10 else {
          client.cancel()
          return
        }
        let key = ObjectIdentifier(client)
        self.clients[key] = client
        client.stateUpdateHandler = { [weak self] state in
          MainActor.assumeIsolated {
            switch state {
            case .cancelled, .failed: self?.clients[key] = nil
            default: break
            }
          }
        }
        client.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak client] in client?.cancel() }
        self.read(client, Data())
      }
    }
    listener.start(queue: .main)
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
      if let self, !self.stopped, self.authority.isEmpty {
        self.onFailure?(roomText("Check Wi-Fi and local network access.", vision: "無法建立房間，請確認本機網路權限和 Wi-Fi。"))
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in
      if let self, !self.stopped, self.invite.fragment != nil {
        self.onFailure?(roomText("Invitation expired. Send a new invitation.", vision: "邀請已逾時，請再點一次 AirDrop 邀請。"))
      }
    }
  }
  func stop() {
    stopped = true
    listener.cancel()
    for client in clients.values { client.cancel() }
    clients.removeAll()
  }

  private func respond(_ c: NWConnection, _ status: Int, _ data: Data = Data(), html: Bool = false)
  {
    let type = html ? "text/html" : "text/plain"
    let options = [
      "HTTP/1.1 \(status) \(status == 200 ? "OK" : "Error")",
      "Content-Type: \(type); charset=utf-8",
      "Connection: close", "Cache-Control: no-store", "X-Content-Type-Options: nosniff",
      "Referrer-Policy: no-referrer", "Content-Length: \(data.count)",
      "Content-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; media-src blob:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'",
      "", "",
    ].joined(separator: "\r\n")
    c.send(content: Data(options.utf8) + data, completion: .contentProcessed { _ in c.cancel() })
  }
  private func read(_ client: NWConnection, _ previous: Data) {
    client.receive(minimumIncompleteLength: 1, maximumLength: 8192) {
      [weak self] data, _, end, error in
      MainActor.assumeIsolated {
        guard let self, !self.stopped, let data, error == nil else {
          client.cancel()
          return
        }
        let buffer = previous + data
        do {
          guard let req = try RoomRequest.parse(buffer, authority: self.authority) else {
            if end { client.cancel() } else { self.read(client, buffer) }
            return
          }
          if req.method == "GET", req.path == "/" {
            self.respond(client, 200, self.page, html: true)
            return
          }
          guard req.method == "POST", req.path == "/join",
            let fields = try JSONSerialization.jsonObject(with: req.body) as? [String: String],
            let key = fields["key"], let sdp = fields["sdp"], sdp.hasPrefix("v=0\r\n"),
            sdp.contains("m=video "), sdp.contains("m=application "), !sdp.contains("m=audio "),
            self.invite.consume(key, now: ProcessInfo.processInfo.systemUptime)
          else {
            self.respond(client, 403)
            return
          }
          // The browser initiates ICE against our Wi-Fi address. Do not dial
          // addresses in user-supplied SDP or expose other local interfaces.
          let offer = sdp.components(separatedBy: "\r\n").filter {
            !$0.hasPrefix("a=candidate:") && !$0.hasPrefix("a=end-of-candidates")
          }.joined(separator: "\r\n")
          self.onOffer?(offer) { [weak self] answer in
            DispatchQueue.main.async {
              guard let self, !self.stopped else {
                client.cancel()
                return
              }
              guard let answer else {
                self.respond(client, 409)
                return
              }
              let lines = answer.components(separatedBy: "\r\n").filter {
                guard $0.hasPrefix("a=candidate:") else { return true }
                guard let field = $0.split(separator: " ").dropFirst(4).first else { return false }
                if field == self.iceAddress { return true }
                guard let local = IPv6Address(self.iceAddress) else { return false }
                return IPv6Address(String(field))?.rawValue == local.rawValue
              }
              self.respond(client, 200, Data(lines.joined(separator: "\r\n").utf8))
            }
          }
        } catch { self.respond(client, 400) }
      }
    }
  }
}
