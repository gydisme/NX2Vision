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
  var onOffer: ((String,@escaping @Sendable (String?)->Void)->Void)?
  var onURL: ((URL)->Void)?
  var onFailure: ((String)->Void)?
  init(page:URL,address:String) throws {}
  static func wifi() async throws -> String { "" }
  func start() {}
  func stop() {}
}
final class RoomPeer {
  var failed = false, connected = true
  var onInput: ((Data)->Void)?
  func answer(_ sdp:String,reply: @escaping @Sendable (String?)->Void) { reply("OK") }
  func sendControl(_ packet:Data) {}
  func sendAudio(_ packet:Data) {}
  func configureQuality(_ quality:Bool) {}
  func close() { connected = false }
}
extension Room {
  func scanNow() { scan() }
  func fakeJoin() {
    join("test") { _ in }
    tick()
  }
}
@main struct ManagerTest {
  @MainActor static func main() async {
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
    for _ in 0..<7 { room.fakeJoin() }
    precondition(room.guests.count == 7 && viewers == 1)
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
    room.editing = true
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
    room.editing = false
    precondition(activePlayers[2] == 4 && activePlayers[3] == 2 && activePlayers[4] == 1)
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
    precondition(flags == 0 && room.map.index(1) == nil && room.map.index(101) == nil)
    room.move(101,to:1)
    room.move(1,to:0)
    precondition(room.map.isUpright(1) && room.map.isUpright(101))
    room.setUpright(false, for:101)
    precondition(room.map.modes == (9 | 1 << 16))
    room.editing = true
    hardware[0]! |= Key.a.mask | Key.up.mask
    room.scanNow()
    precondition(room.flashes[1] == "↑" && room.flashes[101] == "A")
    room.close()
    print("PASS: same-profile reconnect keeps its seat, a new profile does not inherit it, combined button flashes follow the correct half")
    print("PASS: 7 peers + cap, P8, guest isolation, manual seat recovery, motion detection, controller-only defaults, editing isolation, last viewer switching or disconnecting without dropping remaining input")
  }
}
