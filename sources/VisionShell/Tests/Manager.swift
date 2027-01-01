// Compile with the actual Room model using Tests/manager.sh. Deterministic
// doubles stand in for the native bridge, invitation service and peer IO.
import Foundation
import Observation

@MainActor var hardware: [Int32:UInt64] = [0:0]
@MainActor var activePlayers = [Int32:UInt64]()
@MainActor var viewers = 0
@MainActor var flags: UInt64 = 0
@MainActor func GameSource(_ slot:Int32, _ out:inout UInt64) -> String? {
  guard let button = hardware[slot] else { return nil }
  out = button
  hardware[slot] = 0
  return "Local"
}
@MainActor func GameSeat(_ p:Int32,_ key:UInt64,_ x:Int32,_ y:Int32,_ z:Int32,_ w:Int32) -> Int32 {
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
    let room = Room()
    precondition(room.start())
    room.fakeJoin()
    room.mirror = true
    for _ in 0..<7 { room.fakeJoin() }
    precondition(room.guests.count == 7 && viewers == 1)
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
    room.pair(12,11)
    precondition(activePlayers[2] == 4 && activePlayers[12] == 2)
    room.move(70,to:2)
    precondition(activePlayers[8] == 8 && activePlayers[3] == 8)
    room.mode(1,for:g[1])
    precondition(viewers == 2)
    room.disconnect(g[0])
    precondition(viewers == 1 && flags == 0xffffffffffff0002 && room.map.seats == [1,nil,70,20,30,40,50,60])
    room.mode(2,for:g[1])
    precondition(viewers == 0)
    room.close()
    precondition(flags == 0 && room.guests.isEmpty)
    print("PASS: 7 peers + cap, P8, paired guests, motion detection, controller-only defaults, local/guest button identification, editing isolation, swapped input, independent stream membership and disconnect")
  }
}
