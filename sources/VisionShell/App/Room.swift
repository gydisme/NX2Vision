import SwiftUI

@MainActor @Observable
final class Room {
  private(set) var invite: URL?
  private(set) var connected = false
  private(set) var received: UInt64 = 0
  private(set) var route: Int32 = 0
  private(set) var quality = false

  #if os(visionOS)
  var badge: String {
    if !connected { return open ? "等待 P2" : "AirDrop 邀請" }
    let key = Key.allCases.first(where: { received & $0.mask != 0 })
    let suffix = key.map { " · " + $0.label } ?? ""
    switch route {
    case 2: return "P2 等待雙人模式" + suffix
    case 3: return "P2 輸入暫停" + suffix
    case 4: return "P2 確認手把" + suffix
    case 0: return "P2 等待輸入"
    default: return "P2 已連線" + suffix
    }
  }
  #endif

  private(set) var status = ""
  var open: Bool { server != nil || lookup != nil }
  private var lookup: Task<Void, Never>?
  private var server: RoomServer?
  private var peer: RoomPeer?
  @ObservationIgnored private var timer: Task<Void, Never>?
  @ObservationIgnored private var pad = RemotePad()
  @ObservationIgnored private var lastSeen: TimeInterval = 0
  private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
  var active = true {
    didSet {
      guard oldValue != active, peer != nil else { return }
      if active {
        _ = pad.expire(now)
        publish(refreshStatus: true)
      } else {
        received = 0
        _ = GamePlayer2(1, 0, 0, 0, 0, 0)
      }
    }
  }

  func prepareInvite() {
    guard !open else { return }
    status = roomText("Preparing invitation…", vision: "正在準備邀請…")
    lookup = Task { [weak self] in
      do {
        let address = try await RoomServer.wifi()
        try Task.checkCancellation()
        self?.listen(at: address)
      } catch is CancellationError {
        return
      } catch RoomServer.LookupError.permission {
        self?.close(roomText("Allow local network access in Settings.", vision: "請在「設定」的「隱私權與安全性」中允許 NX2Vision 使用本機網路。"))
      } catch RoomServer.LookupError.noAddress {
        self?.close(roomText("No local address. Try again.", vision: "Wi-Fi 已連線，但未取得可分享的區網位址。請稍後再試。"))
      } catch {
        self?.close(roomText("Connect both devices to the same Wi-Fi.", vision: "目前找不到可用的 Wi-Fi 網路。請確認兩台裝置連上同一個 Wi-Fi。"))
      }
    }
  }

  private func listen(at address: String) {
    lookup = nil
    guard let page = Bundle.main.url(forResource: "Controller", withExtension: "html") else {
      status = roomText("Controller page missing. Rebuild the app.", vision: "找不到手機手把網頁，請重新建置。")
      return
    }
    do {
      let service = try RoomServer(page: page, address: address)
      server = service
      status = roomText("Preparing invitation…", vision: "正在開啟區網邀請…")
      service.onURL = { [weak self] url in
        self?.invite = url
        self?.status = roomText("Waiting for P2", vision: "等待 P2 加入・邀請限用一次，5 分鐘有效")
      }
      service.onFailure = { [weak self] error in self?.close(error) }
      service.onOffer = { [weak self] sdp, reply in self?.join(sdp, reply: reply) }
      service.start()
    } catch { close(roomText("Check Wi-Fi and local network access.", vision: "無法開放區網連線，請檢查 Wi-Fi 和本機網路權限。")) }
  }

  private func join(_ sdp: String, reply: @escaping @Sendable (String?) -> Void) {
    invite = nil
    guard GamePlayer2(1, 0, 0, 0, 0, 0) != 0 else {
      reply(nil)
      status = roomText("Free the P2 slot or disable controller merging.", vision: "P2 已被占用或遊戲啟用合併手把。請先釋放 P2，再邀請朋友。")
      let current = server
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
        if let self, self.server === current { self.close(self.status) }
      }
      return
    }
    status = roomText("Connecting P2…", vision: "P2 連線中…")
    let remote = RoomPeer()
    peer = remote
    pad = RemotePad()
    lastSeen = now
    remote.onInput = { [weak self, weak remote] bytes in
      let time = ProcessInfo.processInfo.systemUptime
      DispatchQueue.main.async {
        guard let self, let remote, self.peer === remote, self.now - time < 0.22,
          self.pad.receive(bytes, now: time)
        else { return }
        self.lastSeen = time
        if self.active { self.publish() }
      }
    }
    remote.answer(sdp, reply: reply)
    timer = Task { [weak self] in
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
        self?.tick()
      }
    }
  }
  private func publish(refreshStatus: Bool = false) {
    let p = pad.state
    let accepted = GamePlayer2(
      1, p.buttons, Pad.axis(p.left.x), Pad.axis(p.left.y), Pad.axis(p.right.x), Pad.axis(p.right.y)
    )
    if received != p.buttons { received = p.buttons }
    guard refreshStatus || route != accepted else { return }
    if route != accepted { route = accepted }
    let text: String
    switch accepted {
    case 1: text = roomText("P2 connected", vision: "P2 已連線")
    case 2: text = roomText("Waiting for two-player mode", vision: "P2 已連線・等待遊戲啟用雙人模式")
    case 3: text = roomText("Return to the game to resume", vision: "P2 已連線・回到遊戲後恢復輸入")
    case 4: text = roomText("Checking controller…", vision: "P2 已連線・正在確認控制器")
    default: text = roomText("P2 controller unavailable", vision: "P2 控制器位置無法使用")
    }
    if connected && status != text { status = text }
  }
  private func tick() {
    guard let peer else { return }
    if peer.failed || now - lastSeen > (connected ? 8 : 20) {
      close(roomText("P2 disconnected. Invite again to reconnect.", vision: "P2 已離線，可以再次邀請朋友。"))
      return
    }
    if pad.expire(now), active { publish() }
    if peer.connected && !connected {
      connected = true
      status = roomText("P2 connected", vision: "P2 已連線")
      server?.stop()
      GameStream(peer)
      if active { publish(refreshStatus: true) }
    }
    if connected {
      let preset = peer.quality
      if quality != preset { quality = preset }
      for _ in 0..<2 {
        guard let packet = GameAudio() else { break }
        peer.sendAudio(packet)
      }
    }
  }
  func close(_ message: String = "") {
    lookup?.cancel()
    lookup = nil
    timer?.cancel()
    timer = nil
    if peer != nil {
      GameStream(nil)
      _ = GamePlayer2(0, 0, 0, 0, 0, 0)
      peer?.close()
      peer = nil
    }
    server?.stop()
    server = nil
    connected = false
    quality = false
    received = 0
    route = 0
    invite = nil
    status = message
  }
}

#if os(visionOS)
// Share the URL itself so AirDrop preserves the one-use fragment and opens Safari.
struct SharedInvite: Identifiable {
  let url: URL
  var id: URL { url }
}

struct RoomShare: UIViewControllerRepresentable {
  let url: URL
  let finished: @MainActor () -> Void
  func makeUIViewController(context: Context) -> UIActivityViewController {
    let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    sheet.completionWithItemsHandler = { _, _, _, _ in
      Task { @MainActor in finished() }
    }
    return sheet
  }
  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct RoomPanel: View {
  let resume: () -> Void
  let share: (URL) -> Void
  let room: Room
  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      HStack {
        Label("區網同樂", systemImage: "person.2.fill").font(.title.bold())
        Spacer()
        Button("回到遊戲", action: resume).tint(.mint)
      }
      Text("同一個 Wi-Fi・本機雙人遊戲・低延遲 540p60・高畫質 720p30").foregroundStyle(.secondary)
      Divider()
      Label("P1　你的 Vision Pro", systemImage: "visionpro")
      Label(
        room.status.isEmpty ? "P2　等待邀請" : room.status,
        systemImage: room.connected ? "checkmark.circle.fill" : "iphone"
      )
      .foregroundStyle(room.connected ? Color.mint : .primary)
      Text("只分享遊戲畫面與聲音。朋友在手機開啟連結，點「加入遊戲」即可操作 P2。請只在信任的網路分享給本人。")
        .font(.callout).foregroundStyle(.secondary)
      HStack {
        if let url = room.invite {
          Button {
            share(url)
          } label: {
            Label("再次分享", systemImage: "airdrop")
          }.tint(.mint)
          Button("複製連結") {
            UIPasteboard.general.setItems(
              [["public.utf8-plain-text": url.absoluteString]],
              options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
          }
        }
        if room.open {
          Button("關閉房間", role: .destructive) { room.close() }
        } else {
          Button {
            room.prepareInvite()
          } label: {
            Label("AirDrop 邀請", systemImage: "airdrop")
          }.tint(.mint)
        }
      }
    }.frame(width: 540).padding(30).glassBackgroundEffect()
  }
}
#endif
