// Compile with the actual Room model using Tests/manager.sh. Deterministic
// doubles stand in for the native bridge, invitation service and peer IO.
import Foundation
import Observation

@MainActor var hardware: [Int32:UInt64] = [0:0]
@MainActor var activePlayers = [Int32:UInt64]()
@MainActor var externalDisplay = false
@MainActor var viewers = 0
@MainActor var flags: UInt64 = 0
@MainActor func GameSource(_ slot:Int32, _ out:inout UInt64) -> String? {
  guard let button = hardware[slot] else { return nil }
  out = button
  hardware[slot] = button & ~0x3ffffffff
  return "Local"
}
@MainActor func GameSeat(_ p:Int32,_ key:UInt64,_ x:Int32,_ y:Int32,_ z:Int32,_ w:Int32) -> Int32 {
  if p == 40 { return externalDisplay ? 1 : 0 }
  if p == 10 || p == 0 { flags = key; activePlayers.removeAll() }
  else if p <= 18 { activePlayers[p] = key }
  return 1
}
@MainActor func GameStream(_ targets:[RoomPeer]?) { viewers = targets?.count ?? 0 }
func GameAudio() -> Data? { nil }
func roomText(_ text:String, vision:String) -> String { text }
@MainActor final class RoomServer {
  enum LookupError: Error { case permission, noAddress }
  var isFull: ((String?) -> Bool)?
  var onOffer: ((String?,String,@escaping @Sendable (String?)->Void)->Void)?
  var onURL: ((URL)->Void)?
  var onFailure: ((String)->Void)?
  var controllerPage: Data? { nil }
  struct Route { var direct = false, canRetryLAN = false; var signal: RoomServer? }
  init(page:URL,route:Route) throws {}
  static func inviteRoute(localOnly: Bool) async throws -> Route { Route() }
  func start() {}
  func stop() {}
}
final class RoomPeer {
  var pathReport: Int32 = 0
  init(controllerPage: Data? = nil) {}
  var failed = false, connected = true
  var onChat: ((Data)->Void)?
  var messages = [Data]()
  func sendChat(_ data:Data) { messages.append(data) }
  var onInput: ((Data)->Void)?
  func answer(_ sdp:String,reply: @escaping @Sendable (String?)->Void) { reply("OK") }
  var state = [String:Any]()
  func sendControl(_ packet:Data) { state = try! JSONSerialization.jsonObject(with: packet) as! [String:Any] }
  func sendAudio(_ packet:Data) {}
  var height: Int32 = 0
  var fps: Int32 = 0
  func configureHeight(_ target:Int32, fps:Int32) { height = target; self.fps = fps }
  func close() { connected = false }
}
extension Room {
  func verifyRoomLink() {
    precondition(start())
    precondition(occupancy == "1/12")
    for data in [RoomChime.arrival, RoomChime.departure] {
      let player = try! AVAudioPlayer(data: data)
      precondition(abs(player.duration - 0.125) < 0.001)
    }
    precondition(RoomChime.arrival != RoomChime.departure)
    join("test", source:"pending") { _ in }
    precondition(occupancy == "1/12")
    disconnect(guests[0])
    for n in 1...SeatMap.maxGuests { fakeJoin("browser-\(n)") }
    let first = guests[0]
    precondition(full(for:"extra") && !full(for:"browser-1"))
    fakeJoin("browser-1")
    fakeJoin("extra")
    precondition(guests.count == 11 && guests[0] === first && guests.last?.source == "browser-11" && occupancy == "12/12")
    precondition(guests.allSatisfy { $0.peer.state["occupancy"] as? String == "12/12" })
    precondition(guests.last?.peer.state["name"] as? String == "Player 12")
    precondition(members.count == 12 && members.first?.name == "Player 1")
    precondition((first.peer.state["members"] as? [[Any]])?.count == 12)
    let leaving = guests[1]
    say("  hello 👏  ",from:leaving)
    precondition(unread && chat.last?.author == "Player 3" && chat.last?.text == "hello 👏")
    precondition(guests.allSatisfy { $0.peer.messages.count == 1 })
    precondition(Set(RoomLine.palette).count == SeatMap.maxGuests + 1)
    let packet = try! JSONSerialization.jsonObject(with:first.peer.messages[0]) as! [Any]
    precondition(packet[2] as? Int == RoomLine.palette[leaving.id] && chat.last?.authorRGB == packet[2] as? Int)
    chatVisible = true
    precondition(!unread)
    disconnect(leaving)
    precondition(occupancy == "11/12")
    precondition(guests.allSatisfy { $0.peer.state["occupancy"] as? String == "11/12" })
    fakeJoin("extra")
    disconnect(leaving)
    precondition(occupancy == "12/12")
    precondition(guests.last?.peer.messages.isEmpty == true)
    say("stale",from:leaving)
    say("  ")
    say(String(repeating:"a", count:161))
    precondition(guests.last?.peer.messages.isEmpty == true)
    for _ in 0..<45 { say("test") }
    precondition(chat.count == 40 && guests.last?.peer.messages.count == 45)
    precondition(chat.last?.authorRGB == RoomLine.palette[0])
    precondition(guests.last?.id == 2 && guests.last?.source == "extra")
    cancelInvite()
    precondition(guests.allSatisfy { $0.peer.connected })
    close()
    precondition(chat.isEmpty && !unread)
    print("PASS: chat sender, no replay, stale source, bounds, unread, teardown, roster")
    print("PASS: eleven sources, pending excluded, chimes decoded, full, restart, freed slot, revoke without kicking guests")
  }
  func scanNow() { scan() }
  func fakeJoin(_ source: String? = nil) {
    join("test",source:source) { _ in }
    tick()
  }
}
@main struct ManagerTest {
  @MainActor static func main() async {
    Room().verifyRoomLink()
    var manual = SeatMap()
    manual.update(1,inputs:[10,11,12])
    manual.move(11,to:5)
    manual.move(12,to:7)
    manual.update(1,inputs:[10,12])
    precondition(manual.index(10) == nil && manual.index(12) == 7)
    manual.update(1,inputs:[10])
    precondition(manual.index(10) == 7)
    manual.move(10,to:nil)
    manual.update(1,inputs:[10,11])
    precondition(manual.index(10) == nil && manual.index(11) == nil)
    let room = Room()
    precondition(room.start())
    room.fakeJoin()
    externalDisplay = true
    room.scanNow()
    for _ in 0..<6 { room.fakeJoin() }
    precondition(room.guests.count == 7 && viewers == 7 && room.globalMode == nil)
    precondition(room.guests.allSatisfy { $0.mode == .p540 && $0.peer.height == 540 })
    precondition(room.streamRate == .fps30 && StreamRate.allCases.map(\.rawValue) == [15,24,30,60])
    for rate in StreamRate.allCases {
      room.streamRate = rate
      room.globalMode = .p480
      precondition(room.guests.allSatisfy { $0.peer.fps == rate.rawValue && $0.peer.height == 480 })
      room.globalMode = nil
      room.mode(1,for:room.guests[0])
      precondition(room.guests.allSatisfy { $0.peer.fps == rate.rawValue && $0.peer.state["fps"] as? Int32 == rate.rawValue })
    }
    room.streamRate = .fps30
    print("PASS: host FPS independent of global and individual resolution")
    room.mode(3,for:room.guests[0])
    room.mode(1,for:room.guests[1])
    for guest in room.guests.dropFirst(2) { room.mode(2,for:guest) }
    precondition(viewers == 2 && room.guests[0].peer.height == 480 && room.guests[1].peer.height == 720)
    for preset in StreamMode.allCases {
      room.globalMode = preset
      room.mode(0,for:room.guests[0])
      precondition(viewers == (preset == .controller ? 0 : 7))
      precondition(room.guests.allSatisfy { room.effectiveMode($0) == preset && (preset == .controller || $0.peer.height == preset.height) })
    }
    room.globalMode = nil
    precondition(viewers == 2 && room.guests[0].mode == .p480 && room.guests[1].mode == .p720)
    room.mode(2,for:room.guests[1])
    print("PASS: unrestricted 540p default, mixed settings, all four locks, blocked guest override and restored choices")
    externalDisplay = false
    room.scanNow()
    precondition(!room.mirror && viewers == 1)
    let g = room.guests
    func deliver(_ i:Int,_ seq:UInt8,_ buttons:[UInt8]) {
      var bytes = Data(repeating:0,count:56)
      bytes[0] = seq
      bytes[2] = UInt8((1 << buttons.count)-1)
      bytes[3] = 255
      for (j,b) in buttons.enumerated() { bytes[6+j*10] = b }
      g[i].peer.onInput?(bytes)
    }
    room.chatVisible = true
    room.active = false
    precondition(g.allSatisfy { $0.peer.state["paused"] as? Bool == true &&
      $0.peer.state["editingControls"] as? Bool == false })
    room.active = true
    room.chatVisible = false
    room.editing = true
    precondition(g.allSatisfy { $0.peer.state["editingControls"] as? Bool == true })
    hardware[0] = 1 | (3 << 32)
    deliver(0,1,[0,2,4])
    deliver(1,1,[1])
    for i in 2...6 { deliver(i,1,[8]) }
    await withCheckedContinuation { resume in DispatchQueue.main.async { resume.resume() } }
    room.scanNow()
    precondition(room.map.seats == [1,11,12,20,30,40,50,60] && room.motion.contains(1))
    precondition(room.flashes[1] == "A" && room.flashes[11] == "B" && room.flashes[12] == "X")
    precondition(activePlayers.isEmpty)
    room.move(12,to:1)
    precondition(g.allSatisfy { $0.peer.state["editingControls"] as? Bool == true })
    room.editing = false
    precondition(g.allSatisfy { $0.peer.state["editingControls"] as? Bool == false })
    print("PASS: host controller panel signalled separately from chat and background pauses")
    precondition(activePlayers[2] == 4 && activePlayers[3] == 2 && activePlayers[4] == 1)
    room.chatVisible = true
    deliver(0,2,[0,8,1])
    await withCheckedContinuation { resume in DispatchQueue.main.async { resume.resume() } }
    precondition(activePlayers[2] == 1 && activePlayers[3] == 8)
    deliver(0,3,[0,2,4])
    await withCheckedContinuation { resume in DispatchQueue.main.async { resume.resume() } }
    room.chatVisible = false
    print("PASS: remote input while host types; sender IDs have distinct colors")
    precondition(!room.pair(12,with:11))
    precondition(activePlayers[2] == 4 && activePlayers[3] == 2 && activePlayers[12] == nil)
    room.move(70,to:2)
    precondition(activePlayers[8] == 8 && activePlayers[3] == 8)
    room.mode(1,for:g[1])
    precondition(viewers == 2)
    room.disconnect(g[0])
    precondition(viewers == 1 && flags == 0xffffffffffff0002 && room.map.seats == [1,nil,70,20,30,40,50,60])
    room.mode(2,for:g[1])
    precondition(viewers == 0)
    room.mode(1,for:g[1])
    precondition(viewers == 1)
    room.disconnect(g[1])
    precondition(viewers == 0 && g[2].peer.connected && activePlayers[5] == 8)
    room.close()
    precondition(flags == 0 && room.guests.isEmpty)
    hardware = [0: (1 << 34) | (1 << 40)]
    precondition(room.start())
    precondition(room.map.style(1) == .left && room.map.index(1) == 0)
    room.setUpright(true, for:1)
    precondition(room.map.modes == (1 | 1 << 16))
    hardware[0] = (1 << 35) | (2 << 40)
    room.scanNow()
    precondition(room.map.style(1) == .right && !room.map.isUpright(1))
    hardware[1] = (1 << 34) | (1 << 40)
    room.scanNow()
    precondition(room.map.index(1) == 0 && room.map.index(2) == 1)
    room.setUpright(true, for:1)
    precondition(room.pair(2, with:1))
    precondition(!room.map.canChangeGrip(1) && !room.map.canChangeGrip(2))
    precondition(room.map.modes == 3 && room.map.rights == 2)
    room.separate(1)
    room.scanNow()
    precondition(flags == 0 && room.map.rights == 0 && room.map.modes == 0)
    precondition(room.map.index(1) == nil && room.map.index(2) == nil)
    room.move(1,to:0)
    room.move(2,to:7)
    precondition(room.map.index(1) == 0 && room.map.index(2) == 7)
    room.setUpright(true, for:2)
    precondition(room.map.modes == (2 | 1 << 14 | 1 << 16 | 1 << 23))
    room.close()
    hardware = [0: (1 << 35) | (1 << 40)]
    print("PASS: L alone, slot reused by R, R then L, pair and split, P1/P8 grip flags")

    precondition(room.start())
    room.move(1,to:4)
    hardware[0] = (1 << 35) | (2 << 40)
    room.scanNow()
    precondition(room.map.index(1) == 4 && room.map.style(1) == .right)
    room.editing = true
    hardware[0]! |= (1 << 39) | Key.l.mask | Key.r.mask | Key.x.mask
    room.scanNow()
    precondition(room.flashes[1] == "X SL SR")
    hardware[0]! &= ~(1 << 39)
    hardware[0]! |= Key.l.mask | Key.r.mask | Key.zr.mask
    room.scanNow()
    precondition(room.flashes[1] == "L R ZR")
    hardware[1] = (1 << 34) | (1 << 40)
    room.scanNow()
    precondition(room.map.style(2) == .left && room.map.sources.contains(2))
    precondition(room.map.index(1) == 4 && room.map.index(2) == nil)
    hardware[1] = nil
    hardware[0] = (1 << 36) | (3 << 40)
    room.scanNow()
    precondition(room.map.index(1) == nil && room.map.style(1) == .dual)
    room.move(1,to:0)
    precondition(!room.map.canChangeGrip(1))
    room.separate(1)
    room.scanNow()
    precondition(flags == 0 && room.map.index(1) == nil && room.map.index(1001) == nil)
    room.move(1001,to:1)
    room.move(1,to:0)
    precondition(room.map.isUpright(1) && room.map.isUpright(1001))
    room.setUpright(false, for:1001)
    precondition(room.map.modes == (9 | 1 << 16))
    room.editing = true
    hardware[0]! |= Key.a.mask | Key.up.mask
    room.scanNow()
    precondition(room.flashes[1] == "↑" && room.flashes[1001] == "A")
    room.close()
    print("PASS: same-profile reconnect keeps its seat, a new profile does not inherit it, combined button flashes follow the correct half")
    print("PASS: 7 peers, P8, guest isolation, manual seat recovery, motion detection, controller-only defaults, editing isolation, last viewer switching or disconnecting without dropping remaining input")
  }
}
