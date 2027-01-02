import SwiftUI
import AVFAudio

// A short, tapered glide. Use the existing game audio session and route.
private enum RoomChime {
  static let arrival = wave(rising: true)
  static let departure = wave(rising: false)

  private static func wave(rising: Bool) -> Data {
    let rate = 24000, count = rate / 8
    var data = Data("RIFF".utf8)
    func append<T: FixedWidthInteger>(_ value: T) {
      var little = value.littleEndian
      withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
    append(UInt32(36 + count * 2))
    data.append(contentsOf: "WAVEfmt ".utf8)
    append(UInt32(16))
    append(UInt16(1)) // PCM
    append(UInt16(1)) // mono
    append(UInt32(rate))
    append(UInt32(rate * 2))
    append(UInt16(2))
    append(UInt16(16))
    data.append(contentsOf: "data".utf8)
    append(UInt32(count * 2))
    var phase = 0.0
    for i in 0..<count {
      let t = Double(i) / Double(count)
      let frequency = rising ? 540 + 340 * t : 820 - 340 * t
      phase += 2 * Double.pi * frequency / Double(rate)
      let envelope = min(1, 15 * t) * (1 - t) * (1 - t)
      append(Int16(5200 * envelope * sin(phase)))
    }
    return data
  }
}

// Preserve the existing wire values for 540p, 720p and controller-only.
enum StreamMode: Int, CaseIterable {
  case controller = 2, p480 = 3, p540 = 0, p720 = 1

  var height: Int32 {
    switch self {
    case .controller: return 0
    case .p480: return 480
    case .p540: return 540
    case .p720: return 720
    }
  }
}

enum StreamRate: Int32, CaseIterable {
  case fps15 = 15, fps24 = 24, fps30 = 30, fps60 = 60
}

@MainActor @Observable
final class Guest: Identifiable {
  nonisolated let id: Int
  let peer: RoomPeer
  let source: String?
  var pathReport = 0
  var metrics: [String] = []
  var controllerOnly = false
  var ready = false
  var name = GuestName()
  var displayName: String { name.display(for: id) }
  @ObservationIgnored var input = DeviceInput()
  @ObservationIgnored var lastSeen: TimeInterval
  @ObservationIgnored var revision = 0
  @ObservationIgnored var lastSync = -Double.infinity

  init(id: Int, time: TimeInterval, page: Data? = nil, source: String? = nil) {
    self.source = source
    peer = RoomPeer(controllerPage: page)
    self.id = id
    self.lastSeen = time
  }
}

struct RoomMember: Identifiable {
  let id: Int
  let name: String
  let seats: [Int]
  var position: String { seats.map { "P\($0)" }.joined(separator: " · ") }
}

struct RoomLine: Identifiable {
  // Connection IDs survive renaming, seat swaps and controller changes.
  static let palette = [
    0x71F0CF, 0xFFBC73, 0x8CCBFF, 0xFF91BC, 0xCEAAFF, 0xEEE477,
    0x85E995, 0xFF9685, 0x89F0FF, 0xA9B5FF, 0xD2F48A, 0xF19AEE
  ]
  let id = UUID()
  let authorRGB: Int?
  let author: String
  let text: String
  let date = Date()
  let time = ProcessInfo.processInfo.systemUptime
}

@MainActor @Observable
final class Room {
  private(set) var invite: URL?
  private(set) var guests = [Guest]()
  private(set) var map = SeatMap()
  private(set) var chat: [RoomLine] = []
  var chatDraft = ""
  private(set) var announcement = ""
  private(set) var hostName = UserDefaults.standard.string(forKey:"room.hostName") ?? "Player 1"
  private(set) var waiting = false
  @ObservationIgnored private var enumerateUntil: TimeInterval = 0
  @ObservationIgnored private var mapPending = false

  func renameHost(_ raw: String) {
    let name = GuestName.cleanName(raw)
    guard name.utf16.count <= 20, name.utf8.count <= 64 else { return }
    let next = name.isEmpty ? "Player 1" : name
    guard next != hostName else { return }
    if connected { appendLine(hostName, "→ " + next) }
    hostName = next
    UserDefaults.standard.set(next,forKey:"room.hostName")
    broadcastState()
  }

  func pin(_ raw: String) {
    let value = GuestName.cleanName(raw)
    guard value.utf16.count <= 160, announcement != value else { return }
    announcement = value
    appendLine("📌",value.isEmpty ? roomText("Unpinned",vision:"已取消釘選") : value)
    broadcastState()
  }

  private func broadcastState() {
    for guest in guests { sync(guest,changed:true) }
  }

  private var streamDescription: String {
    globalMode == .controller ? roomText("Controller only",vision:"純手把") :
      "\(globalMode.height)p · \(streamRate.rawValue) fps"
  }
  private func streamChanged() {
    if connected { appendLine("⚙",streamDescription) }
    streams()
    broadcastState()
  }
  var chatVisible = false { didSet { if chatVisible { unread = false } } }
  private(set) var unread = false

  var members: [RoomMember] {
    let ids = [0] + guests.filter(\.ready).map(\.id)
    return ids.map { id in
      let seats = map.seats.indices.filter { i in map.seats[i].map(SeatMap.device) == id }
      let name = guests.first { $0.id == id }?.displayName ?? hostName
      return RoomMember(id:id, name:name, seats:seats.map { $0 + 1 })
    }
  }

  // Each device owns its short-lived feed. Joining never replays old lines.
  @discardableResult private func appendLine(_ author: String, _ text: String, color: Int? = nil) -> RoomLine {
    let line = RoomLine(authorRGB:color, author:author, text:text)
    chat.append(line)
    if chat.count > 40 { chat.removeFirst(chat.count - 40) }
    return line
  }

  func say(_ raw: String, from guest: Guest? = nil) {
    guard connected, raw.utf16.count <= 160 else { return }
    if let guest, !guest.ready || !guests.contains(where: { $0 === guest }) { return }
    let safe = raw.unicodeScalars.filter { !$0.properties.isBidiControl &&
      ($0 == "\u{200D}" || !CharacterSet.controlCharacters.contains($0)) }
    let text = String(safe).trimmingCharacters(in:.whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    let author = guest?.displayName ?? hostName
    let color = RoomLine.palette[guest?.id ?? 0]
    let line = appendLine(author,text,color:color)
    let message: [Any] = [author,text,color,Int64(line.date.timeIntervalSince1970 * 1000)]
    guard let data = try? JSONSerialization.data(withJSONObject:message) else { return }
    if guest != nil && !chatVisible { unread = true }
    for member in guests where member.ready { member.peer.sendChat(data) }
  }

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
  var participantCount: Int { 1 + guests.filter(\.ready).count }
  var occupancy: String { "\(participantCount)/\(SeatMap.maxGuests + 1)" }
  var badge: String { invite != nil || connected ? "手把與畫面 · \(occupancy)" : "手把與 AirDrop" }
  @ObservationIgnored private var chime: AVAudioPlayer?

  private func playChime(joining: Bool) {
    #if os(iOS) || os(visionOS)
    chime = try? AVAudioPlayer(data: joining ? RoomChime.arrival : RoomChime.departure)
    chime?.play()
    #endif
  }

  var active = true {
    didSet {
      guard active != oldValue else { return }
      if active {
        // Do not charge a suspended host's elapsed time against its guests.
        for guest in guests where guest.ready { guest.lastSeen = now; guest.input.resync() }
      }
      for guest in guests { guest.input.expire(.infinity) }
      apply()
      streams()
    }
  }

  // Retain only room state and transports while the game framework is detached.
  func enterLibrary() {
    guard connected || open || !guests.isEmpty else { close(); return }
    waiting = true
    GameStream(nil)
    _ = GameSeat(0,0,0,0,0,0)
    for guest in guests { guest.input.expire(.infinity) }
    editing = false
    broadcastState()
  }

  func resumeGame() {
    guard waiting else { return }
    waiting = false
    enumerateUntil = now + 1.5
    for guest in guests {
      guest.peer.reloadGameLayout()
      guest.input.resync()
    }
    scan()
    apply()
    streams()
  }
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
    let before = members
    map.move(id, to: seat)
    if connected {
      for member in members where before.first(where:{ $0.id == member.id })?.seats != member.seats {
        appendLine("↔",member.name + " → " + (member.seats.isEmpty ? roomText("Watching",vision:"旁觀") : member.position))
      }
    }
    apply()
  }

  var streamRate = StreamRate.fps30 {
    didSet {
      guard oldValue != streamRate else { return }
      streamChanged()
    }
  }

  var globalMode: StreamMode = .p540 {
    didSet {
      guard globalMode != oldValue else { return }
      streamChanged()
    }
  }

  func effectiveMode(_ guest: Guest) -> StreamMode { guest.controllerOnly ? .controller : globalMode }

  func mode(_ raw: Int, for guest: Guest) {
    // Guests can opt out of media, never negotiate a resolution.
    guard globalMode != .controller, raw == 0 || raw == 2, guest.controllerOnly != (raw == 2) else { return }
    guest.controllerOnly = raw == 2
    streams()
    sync(guest, changed: true)
  }

  private var viewers: [Guest] {
    active && !waiting ? guests.filter { $0.ready && effectiveMode($0) != .controller } : []
  }

  private func streams() {
    guard !waiting else { return }
    let watching = viewers
    for guest in watching { guest.peer.configureHeight(effectiveMode(guest).height, fps:streamRate.rawValue) }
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
    // The new game enumerates controllers asynchronously. Keep old seats
    // briefly while waiting for matching devices, then honor real removals.
    if now < enumerateUntil && names.keys.contains(where:{ local[$0] == nil }) { return }
    enumerateUntil = 0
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
    guard !waiting else { broadcastState(); return }
    mapPending = sendMap() == 0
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
      "members": members.map { [$0.id, $0.name, $0.seats, RoomLine.palette[$0.id]] as [Any] },
      "waiting": waiting, "away": !active && !editing, "pin": announcement, "preset": globalMode.rawValue,
      "occupancy": occupancy, "name": guest.displayName, "nameSeq": guest.name.sequence,
      "fps": streamRate.rawValue, "slots": slots, "stream": effectiveMode(guest).rawValue, "locked": globalMode == .controller,
      "tv": mirror, "paused": waiting || editing || !active, "editingControls": editing,
      "touchStyle": map.style(guest.id*10).rawValue]
    if let data = try? JSONSerialization.data(withJSONObject: message) {
      guest.peer.sendControl(data)
    }
  }
  private(set) var canRetryLAN = false

  func retryLAN() {
    guard invite != nil, canRetryLAN else { return }
    cancelInvite()
    prepareInvite(localOnly: true)
  }

  func prepareInvite(localOnly: Bool = false) {
    guard !open, guests.count < SeatMap.maxGuests, start() else { return }
    status = roomText("Preparing invitation…", vision: "正在準備邀請…")
    lookup = Task { [weak self] in
      do {
        let route = try await RoomServer.inviteRoute(localOnly: localOnly)
        guard !Task.isCancelled, let self else {
          route.signal?.stop()
          return
        }
        self.listen(on: route)
      } catch is CancellationError {
        return
      } catch RoomServer.LookupError.permission {
        self?.cancelInvite(roomText("Allow local network access in Settings.", vision: "請在「設定」的「隱私權與安全性」中允許 NX2Apple 使用本機網路。"))
      } catch RoomServer.LookupError.noAddress {
        self?.cancelInvite(roomText("No local address. Try again.", vision: "Wi-Fi 已連線，但未取得可分享的區網位址。請稍後再試。"))
      } catch {
        self?.cancelInvite(roomText("Connect both devices to the same Wi-Fi.", vision: "目前找不到可用的 Wi-Fi 網路。請確認兩台裝置連上同一個 Wi-Fi。"))
      }
    }
  }

  private func listen(on route: RoomServer.Route) {
    lookup = nil
    guard let page = Bundle.main.url(forResource: "Controller", withExtension: "html") else {
      status = roomText("Controller page missing. Rebuild the app.", vision: "找不到手機手把網頁，請重新建置。")
      return
    }
    do {
      let service = try RoomServer(page: page, route: route)
      server = service
      status = roomText("Preparing invitation…", vision: "正在建立邀請…")
      service.onURL = { [weak self] url in
        self?.canRetryLAN = route.canRetryLAN
        self?.invite = url
        self?.status = route.direct
          ? roomText("P2P · Shared link", vision: "P2P 直連・共用連結開放中")
          : roomText("Wi-Fi only · Shared link", vision: "限同一個 Wi-Fi・共用連結開放中")
      }
      service.onFailure = { [weak self] error in self?.cancelInvite(error) }
      service.isFull = { [weak self] source in self?.full(for: source) ?? true }
      service.onOffer = { [weak self] source, sdp, reply in
        self?.join(sdp, source: source, reply: reply)
      }
      service.start()
    } catch {
      cancelInvite(route.direct
        ? roomText("Direct connection failed. Try Wi-Fi.", vision: "直連失敗，請改用同一個 Wi-Fi。")
        : roomText("Check Wi-Fi and local network access.", vision: "無法開放區網連線，請檢查 Wi-Fi 和本機網路權限。"))
    }
  }

  func cancelInvite(_ message: String = "") {
    lookup?.cancel()
    lookup = nil
    server?.stop()
    server = nil
    canRetryLAN = false
    invite = nil
    status = message
  }

  private func full(for source: String?) -> Bool {
    if let source, guests.contains(where: { $0.source == source }) { return false }
    return guests.count >= SeatMap.maxGuests
  }

  private func join(_ sdp: String, source: String? = nil, reply: @escaping @Sendable (String?) -> Void) {
    if let source, let guest = guests.first(where: { $0.source == source }) {
      guest.peer.answer(sdp, reply: reply)
      return
    }
    guard let id = (1...SeatMap.maxGuests).first(where: { n in !guests.contains { $0.id == n } }) else {
      reply(nil)
      return
    }
    let guest = Guest(id: id, time: now, page: server?.controllerPage, source: source)
    #if os(iOS)
    if !waiting { guest.peer.updateHostLayout(GameSeat(39,0,0,0,0,0)) }
    #endif
    guests.append(guest)
    guest.peer.onChat = { [weak self, weak guest] data in
      guard data.count <= 640, let text = String(data:data, encoding:.utf8) else { return }
      DispatchQueue.main.async {
        guard let self, let guest else { return }
        self.say(text, from:guest)
      }
    }
    guest.peer.onInput = { [weak self, weak guest] bytes in
      let time = ProcessInfo.processInfo.systemUptime
      DispatchQueue.main.async {
        guard let self, let guest, self.guests.contains(where: { $0 === guest }),
              self.now - time < 0.22 else { return }
        if bytes.count == 68 {
          let prior = guest.displayName
          if guest.name.receive(bytes), guest.ready {
            if prior != guest.displayName { self.appendLine(prior, "→ " + guest.displayName) }
            for member in self.guests { self.sync(member, changed:true) }
          }
          return
        }
        guard self.active && !self.waiting else {
          // Resume resets the sequence so even a long pause cannot lock out a peer.
          guest.lastSeen = time
          return
        }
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
    guard guest.ready && active && !editing && !waiting && !mapPending else { return }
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

  @ObservationIgnored private var nextMetrics: TimeInterval = 0
  private func tick() {
    let t = now
    guard active else { return }
    if !waiting && t >= nextScan {
      nextScan = t + (editing ? 0.05 : 0.25)
      scan()
      if mapPending { apply() }
      for (id, deadline) in deadlines where deadline <= t {
        flashes[id] = nil
        deadlines[id] = nil
      }
    }
    for guest in guests {
      let limit: TimeInterval = guest.ready ? (guest.source == nil ? 8 : 35) : 20
      if guest.peer.failed || t - guest.lastSeen > limit {
        disconnect(guest)
        continue
      }
      if !guest.ready && guest.peer.connected {
        guest.ready = true
        playChime(joining: true)
        appendLine("＋", guest.displayName)
        streams()
        for member in guests { sync(member, changed: true) }
      }
      let report = Int(guest.peer.pathReport)
      if guest.pathReport != report {
        let changedNetwork = (guest.pathReport >= 65536) != (report >= 65536)
        guest.pathReport = report
        if changedNetwork { streams() }
      }
      guest.input.expire(t)
      publish(guest)
      sync(guest)
    }
    let watching = viewers
    if t >= nextMetrics {
      nextMetrics = t + 1
      for guest in watching {
        guest.peer.sampleStream()
        guest.metrics = guest.peer.streamMetrics
      }
    }
    if !watching.isEmpty {
      for _ in 0..<2 {
        guard let packet = GameAudio() else { break }
        RoomSendAudio(watching.map(\.peer), packet)
      }
    }
  }

  func disconnect(_ guest: Guest) {
    guard let index = guests.firstIndex(where: { $0 === guest }) else { return }
    guests.remove(at: index)
    if guest.ready {
      playChime(joining: false)
      if !connected { chat.removeAll(); chatDraft = ""; unread = false }
      appendLine("−", guest.displayName)
    }
    map.update(guest.id, inputs: [])
    streams()
    guest.peer.close()
    apply()
  }

  func close() {
    cancelInvite()
    timer?.cancel()
    timer = nil
    if !waiting {
      GameStream(nil)
      _ = GameSeat(0,0,0,0,0,0)
    }
    for guest in guests { guest.peer.close() }
    guests.removeAll()
    chime = nil
    chat.removeAll()
    announcement = ""
    chatDraft = ""
    unread = false
    chatVisible = false
    globalMode = .p540
    streamRate = .fps30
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
    waiting = false
    mapPending = false
    enumerateUntil = 0
  }
}

// Share the URL itself so AirDrop preserves the invitation fragment and opens Safari.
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
