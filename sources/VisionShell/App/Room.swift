import SwiftUI

@MainActor @Observable
final class Guest: Identifiable {
  nonisolated let id: Int
  let peer = RoomPeer()
  var mode: Int
  var ready = false
  @ObservationIgnored var input = DeviceInput()
  @ObservationIgnored var lastSeen: TimeInterval
  @ObservationIgnored var revision = 0
  @ObservationIgnored var lastSync = -Double.infinity

  init(id: Int, mode: Int, time: TimeInterval) {
    self.id = id
    self.mode = mode
    self.lastSeen = time
  }
}

@MainActor @Observable
final class Room {
  private(set) var invite: URL?
  private(set) var guests = [Guest]()
  private(set) var map = SeatMap()
  private(set) var names = [Int:String]()
  private(set) var flashes = [Int:String]()
  private(set) var motion = Set<Int>()
  private(set) var railSources = Set<Int>()
  private(set) var missingGyro = Set<Int>()
  @ObservationIgnored private var sourceGenerations = [Int:UInt64]()
  @ObservationIgnored private var lastMotion = [Int:TimeInterval]()
  @ObservationIgnored private var epoch: Int32 = 0
  private(set) var unsupported = Set<Int>()
  private(set) var status = ""
  private var lookup: Task<Void, Never>?
  private var server: RoomServer?
  @ObservationIgnored private var timer: Task<Void, Never>?
  @ObservationIgnored private var deadlines = [Int:TimeInterval]()
  @ObservationIgnored private var nextScan = 0.0
  private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
  var open: Bool { server != nil || lookup != nil }
  var connected: Bool { guests.contains { $0.ready } }
  var badge: String { connected ? "手把與畫面 · \(guests.count)" : "手把與 AirDrop" }
  var active = true { didSet { if active != oldValue { apply() } } }
  var editing = false { didSet { if editing != oldValue { apply() } } }
  private(set) var mirror = false {
    didSet {
      if mirror != oldValue { for guest in guests { sync(guest, changed: true) } }
    }
  }

  private func sendMap() -> Int32 {
    epoch &+= 1
    return GameSeat(10,map.packed,(!active || editing) ? 1 : 0,map.modes,map.rights,epoch)
  }

  func setUpright(_ enabled: Bool, for id: Int) {
    guard map.canChangeGrip(id), map.isUpright(id) != enabled else { return }
    map.setUpright(enabled, for:id)
    apply()
  }

  func style(_ id:Int, _ style:PadStyle) {
    map.configure(id,as:style)
    apply()
  }

  @discardableResult func pair(_ id:Int, with target:Int) -> Bool {
    guard map.pair(id,with:target) else { return false }
    apply()
    return true
  }

  func separate(_ id:Int) {
    guard map.separate(id) else { return }
    apply()
  }

  func recenter(_ id:Int) {
    guard let seat = map.index(id) else { return }
    if GameSeat(Int32(21+seat),0,0,0,0,0) == 1 {
      flashes[id] = "✓"
      deadlines[id] = now+1.35
    }
  }

  @discardableResult func start() -> Bool {
    guard timer == nil else { return true }
    scan()
    guard sendMap() != 0 else {
      status = roomText("Disable controller merging.", vision: "請先關閉合併手把模式。")
      return false
    }
    timer = Task { [weak self] in
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
        self?.tick()
      }
    }
    return true
  }

  func move(_ id: Int, to seat: Int?) {
    guard map.sources.contains(id) else { return }
    map.move(id, to: seat)
    apply()
  }

  func mode(_ mode: Int, for guest: Guest) {
    guard (0...2).contains(mode), mode != guest.mode else { return }
    guest.mode = mode
    streams()
    sync(guest, changed: true)
  }

  private func streams() {
    let watching = guests.filter { $0.ready && $0.mode != 2 }
    for guest in watching { guest.peer.configureQuality(guest.mode == 1) }
    GameStream(watching.map(\.peer))
  }

  private func identify(_ id: Int, _ bits: UInt64, railShoulders: Bool = false) {
    guard editing, bits != 0 else { return }
    let keys = Key.allCases.filter { bits & $0.mask != 0 }.map { key in
      if railShoulders && key == .l { return "SL" }
      if railShoulders && key == .r { return "SR" }
      return key.label
    }
    guard !keys.isEmpty else { return }
    flashes[id] = keys.joined(separator: " ")
    deadlines[id] = now + 1.35
  }

  private func identifyMotion(_ id: Int, _ events: UInt32) {
    guard editing, events & 1 != 0 else { return }
    lastMotion[id] = now
    if !motion.contains(id) { motion.insert(id) }
    if events & 2 != 0 && flashes[id] == nil {
      flashes[id] = "↻"
      deadlines[id] = now + 0.6
    }
  }

  private func scan() {
    var local = [Int:String]()
    var detected = [Int:PadStyle]()
    var generations = [Int:UInt64]()
    var rails = Set<Int>()
    var noGyro = Set<Int>()
    var replaced = Set<Int>()
    var reconnected = false
    #if !os(visionOS)
    mirror = GameSeat(40,0,0,0,0,0) == 1
    #endif
    #if os(iOS)
    local[0] = roomText("Touch", vision: "觸控")
    identifyMotion(0, UInt32(bitPattern: GameSeat(29,0,0,0,0,0)))
    let layout = GameSeat(39,0,0,0,0,0)
    for guest in guests { guest.peer.updateHostLayout(layout) }
    #endif
    for slot in 0..<8 {
      var keys: UInt64 = 0
      if let name = GameSource(Int32(slot), &keys) {
        let id = slot+1
        local[id] = name
        if keys & (1 << 34) != 0 { detected[id] = .left }
        if keys & (1 << 35) != 0 { detected[id] = .right }
        if keys & (1 << 36) != 0 { detected[id] = .dual }
        if detected[id] != nil && keys & (1 << 37) != 0 && keys & (1 << 38) == 0 {
          noGyro.insert(id)
        }
        if keys & (1 << 39) != 0 { rails.insert(id) }
        let generation = keys >> 40
        generations[id] = generation
        let differentProfile = names[id] != name || map.detected[id] != detected[id]
        if let previous = sourceGenerations[id], previous != generation || differentProfile {
          reconnected = true
          if differentProfile { replaced.insert(id) }
          for source in Set([id, map.identifiedHalf(id,right:true)]) {
            flashes[source] = nil
            deadlines[source] = nil
            motion.remove(source)
            lastMotion[source] = nil
          }
        }
        if map.isVirtualHalf(id) && !replaced.contains(id) {
          let left = Key.left.mask | Key.up.mask | Key.right.mask | Key.down.mask |
                     Key.l.mask | Key.zl.mask | Key.ls.mask | Key.minus.mask
          identify(id,keys & left)
          identify(map.identifiedHalf(id,right:true),keys & 0xffff & ~left)
        } else {
          identifyMotion(id, UInt32((keys >> 32) & 3))
          identify(id,keys & 0xffff,railShoulders:keys & (1 << 39) != 0)
        }
      }
    }
    for (id, time) in lastMotion where now-time > 0.65 || local[id] == nil {
      motion.remove(id)
      lastMotion[id] = nil
    }
    sourceGenerations = generations
    if railSources != rails { railSources = rails }
    if missingGyro != noGyro { missingGyro = noGyro }
    if names != local || reconnected {
      names = local
      map.update(0, inputs: local.keys.sorted(), detected:detected, replaced:replaced)
      apply()
    }
  }

  private func apply() {
    guard timer != nil else { return }
    _ = sendMap()
    unsupported = Set(map.seats.indices.filter { map.seats[$0] != nil && GameSeat(Int32(31+$0),0,0,0,0,0) == 0 })
    for guest in guests {
      guest.input.expire(now)
      publish(guest)
      sync(guest, changed: true)
    }
  }

  private func sync(_ guest: Guest, changed: Bool = false) {
    guard guest.ready else { return }
    if changed { guest.revision += 1 }
    else if now - guest.lastSync < 0.65 { return }
    guest.lastSync = now
    let slots = (0...4).map { (map.index(guest.id*10+$0) ?? -1) + 1 }
    let message: [String:Any] = ["room": guest.revision, "device": guest.id,
      "slots": slots, "stream": guest.mode, "tv": mirror, "paused": editing || !active,
      "touchStyle": map.style(guest.id*10).rawValue]
    if let data = try? JSONSerialization.data(withJSONObject: message) {
      guest.peer.sendControl(data)
    }
  }
  func prepareInvite() {
    guard !open, guests.count < SeatMap.maxGuests, start() else { return }
    status = roomText("Preparing invitation…", vision: "正在準備邀請…")
    lookup = Task { [weak self] in
      do {
        let address = try await RoomServer.wifi()
        try Task.checkCancellation()
        self?.listen(at: address)
      } catch is CancellationError {
        return
      } catch RoomServer.LookupError.permission {
        self?.cancelInvite(roomText("Allow local network access in Settings.", vision: "請在「設定」的「隱私權與安全性」中允許 NX2Vision 使用本機網路。"))
      } catch RoomServer.LookupError.noAddress {
        self?.cancelInvite(roomText("No local address. Try again.", vision: "Wi-Fi 已連線，但未取得可分享的區網位址。請稍後再試。"))
      } catch {
        self?.cancelInvite(roomText("Connect both devices to the same Wi-Fi.", vision: "目前找不到可用的 Wi-Fi 網路。請確認兩台裝置連上同一個 Wi-Fi。"))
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
        self?.status = roomText("Waiting for a guest", vision: "等待朋友 加入・邀請限用一次，5 分鐘有效")
      }
      service.onFailure = { [weak self] error in self?.cancelInvite(error) }
      service.onOffer = { [weak self] sdp, reply in self?.join(sdp, reply: reply) }
      service.start()
    } catch { cancelInvite(roomText("Check Wi-Fi and local network access.", vision: "無法開放區網連線，請檢查 Wi-Fi 和本機網路權限。")) }
  }

  func cancelInvite(_ message: String = "") {
    lookup?.cancel()
    lookup = nil
    server?.stop()
    server = nil
    invite = nil
    status = message
  }

  private func join(_ sdp: String, reply: @escaping @Sendable (String?) -> Void) {
    guard let id = (1...SeatMap.maxGuests).first(where: { n in !guests.contains { $0.id == n } }) else {
      reply(nil)
      return
    }
    invite = nil
    status = roomText("Connecting…", vision: "連線中…")
    let guest = Guest(id: id, mode: (mirror || guests.filter { $0.mode != 2 }.count >= 3) ? 2 : 0, time: now)
    #if os(iOS)
    guest.peer.updateHostLayout(GameSeat(39,0,0,0,0,0))
    #endif
    guests.append(guest)
    guest.peer.onInput = { [weak self, weak guest] bytes in
      let time = ProcessInfo.processInfo.systemUptime
      DispatchQueue.main.async {
        guard let self, let guest, self.guests.contains(where: { $0 === guest }),
              self.now - time < 0.22 else { return }
        let old = guest.input
        guard guest.input.receive(bytes, now: time) else { return }
        guest.lastSeen = time
        if old.mask != guest.input.mask || !self.map.sources.contains(id*10) {
          let ids = (0...4).filter { guest.input.mask & (1 << $0) != 0 }.map { id*10+$0 }
          self.map.update(id, inputs: ids)
          self.apply()
        }
        if guest.input.revision == guest.revision & 65535 {
          self.mode(guest.input.requested, for: guest)
        }
        for i in 0...4 {
          self.identify(id*10+i, guest.input.pads[i].buttons & ~old.pads[i].buttons)
        }
        self.publish(guest)
      }
    }
    guest.peer.answer(sdp, reply: reply)
  }

  private func publish(_ guest: Guest) {
    guard guest.ready && active && !editing else { return }
    for (seat, source) in map.seats.enumerated() {
      guard let source else { continue }
      for (half,id) in [source,map.partners[source]].enumerated() {
        guard let id, id/10 == guest.id else { continue }
        let p = guest.input.pads[id % 10]
        let result = GameSeat(Int32(seat+1+10*half),p.buttons,Pad.axis(p.left.x),Pad.axis(p.left.y),
                              Pad.axis(p.right.x),Pad.axis(p.right.y))
        if unsupported.contains(seat) != (result == 2) {
          if result == 2 { unsupported.insert(seat) } else { unsupported.remove(seat) }
        }
      }
    }
  }

  private func tick() {
    let t = now
    if t >= nextScan {
      nextScan = t + (editing ? 0.05 : 0.25)
      scan()
      for (id, deadline) in deadlines where deadline <= t {
        flashes[id] = nil
        deadlines[id] = nil
      }
    }
    for guest in guests {
      if guest.peer.failed || t - guest.lastSeen > (guest.ready ? 8 : 20) {
        disconnect(guest)
        continue
      }
      if !guest.ready && guest.peer.connected {
        guest.ready = true
        cancelInvite()
        streams()
        sync(guest, changed: true)
      }
      guest.input.expire(t)
      publish(guest)
      sync(guest)
    }
    let watching = guests.filter { $0.ready && $0.mode != 2 }
    if !watching.isEmpty {
      for _ in 0..<2 {
        guard let packet = GameAudio() else { break }
        for guest in watching { guest.peer.sendAudio(packet) }
      }
    }
  }

  func disconnect(_ guest: Guest) {
    if !guest.ready { cancelInvite() }
    guests.removeAll { $0 === guest }
    map.update(guest.id, inputs: [])
    streams()
    guest.peer.close()
    apply()
  }

  func close() {
    cancelInvite()
    timer?.cancel()
    timer = nil
    GameStream(nil)
    _ = GameSeat(0,0,0,0,0,0)
    for guest in guests { guest.peer.close() }
    guests.removeAll()
    map = SeatMap()
    names.removeAll()
    flashes.removeAll()
    motion.removeAll()
    missingGyro.removeAll()
    railSources.removeAll()
    mirror = false
    sourceGenerations.removeAll()
    lastMotion.removeAll()
    deadlines.removeAll()
    unsupported.removeAll()
    editing = false
  }
}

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
