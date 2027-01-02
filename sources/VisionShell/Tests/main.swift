import Foundation

var grips = SeatMap()
grips.update(0, inputs:[0])
grips.configure(0,as:.right)
grips.setUpright(true,for:0)
precondition(grips.modes == 2 | 1 << 16)
grips.configure(0,as:.dual)
precondition(!grips.canChangeGrip(0) && grips.modes == 3)
grips.configure(0,as:.pro)
precondition(!grips.canChangeGrip(0) && grips.modes == 0)
grips.update(1,inputs:[10])
grips.configure(10,as:.left)
grips.setUpright(true,for:10)
precondition(grips.modes == 4 | 1 << 17)
print("PASS: local and guest touch grip, dual/Pro exclude orientation")

var remote = RemotePad()
var packet = Data([255, 255, 1, 0, 0, 128, 255, 127, 0, 0, 0, 0])
precondition(!remote.receive(packet.dropLast(), now: 0))
precondition(remote.receive(packet, now: 0))
precondition(remote.state.has(.a) && remote.state.left == SIMD2(-1, 1))
precondition(!remote.receive(packet, now: 0.1))
packet[0] = 0
packet[1] = 0
precondition(remote.receive(packet, now: 0.2))
packet[0] = 254
packet[1] = 255
precondition(!remote.receive(packet, now: 0.3))
precondition(!remote.expire(0.4) && remote.expire(0.43) && remote.state == Pad())
var invitation = Invitation(now: 10)
let key = invitation.fragment!
precondition(!invitation.consume("invalid", now: 11))
precondition(invitation.consume(key, now: 11) && !invitation.consume(key, now: 12))
var expired = Invitation(now: 0)
precondition(!expired.consume(expired.fragment!, now: 300))
let authority = "127.0.0.1:8000"
let header =
  "POST /join HTTP/1.1\r\nHost: \(authority)\r\nOrigin: http://\(authority)\r\nContent-Type: application/json\r\nContent-Length: 2\r\n\r\n"
func parse(_ text: String) -> RoomRequest? {
  try? RoomRequest.parse(Data(text.utf8), authority: authority)
}
precondition(parse(header + "{") == nil && parse(header + "{}")?.body == Data("{}".utf8))
precondition(
  parse(header.replacingOccurrences(of: "Origin: http://", with: "Origin: http://foreign.") + "{}")
    == nil)
precondition(parse(header.replacingOccurrences(of: "Host: ", with: "Host: foreign.") + "{}") == nil)
precondition(
  parse(header + "{}trailing") == nil && parse(String(repeating: "a", count: 65537)) == nil)
print(
  "PASS: P2 axes, sequence wrap, duplicate/stale drop, timeout reset, invite expiry/replay, HTTP origin and size bounds"
)

var seats = SeatMap()
seats.update(0, inputs:[0])
seats.update(1, inputs:[10,11,12])
seats.update(2, inputs:[20])
seats.update(3, inputs:[30])
precondition(seats.seats == [0,11,12,20,30,nil,nil,nil] && seats.packed == 0xffffffff01)
seats.move(12,to:0)
precondition(seats.seats == [12,11,0,20,30,nil,nil,nil])
seats.move(11,to:nil)
seats.move(30,to:1)
seats.update(1, inputs:[10,12])
precondition(seats.seats == [12,30,0,20,nil,nil,nil,nil])
seats.update(1, inputs:[])
precondition(seats.seats == [nil,30,0,20,nil,nil,nil,nil])
seats.move(12,to:1)
precondition(seats.seats[1] == 30)
var input = DeviceInput()
var multi = Data(repeating:0,count:56)
multi[0]=255; multi[1]=255; multi[2]=7
multi[6]=1; multi[16]=2; multi[26]=4
precondition(input.receive(multi,now:0))
precondition(input.pads[0].has(.a) && input.pads[1].has(.b) && input.pads[2].has(.x))
precondition(!input.receive(multi,now:0.01))
multi[0]=0; multi[1]=0; multi[2]=5
precondition(input.receive(multi,now:0.02) && input.pads[1] == Pad() && input.pads[2].has(.x))
multi[0]=255; multi[1]=255
precondition(!input.receive(multi,now:0.03))
input.expire(0.25)
precondition(input.pads.allSatisfy { $0 == Pad() })
print("PASS: 3 guests, 4 seats, two gamepads on one guest, swap/standby/disconnect, device mask, stale input and release")

var eight = SeatMap()
eight.update(0, inputs:Array(1...8),detected:[1:.left,2:.right])
precondition(eight.packed == 0x0908070605040302 && eight.modes == 9)
precondition(eight.pair(1,with:2) && eight.index(1)==1 && eight.index(2)==1)
eight.move(2,to:7)
precondition(eight.index(1)==7 && eight.index(2)==7 && eight.rights == 0x30000000)
let others = Array(eight.seats[1...6])
precondition(!eight.separate(3))
precondition(eight.separate(1))
precondition(eight.index(1) == nil && eight.index(2) == nil && eight.style(2) == .right)
precondition(eight.rights == 0 && eight.modes == 0 && Array(eight.seats[1...6]) == others)
precondition(!eight.separate(2))
eight.move(1,to:7)
eight.move(2,to:0)
eight.update(7,inputs:[70,71,72])
eight.configure(71,as:.dual)
precondition(eight.style(71) == .pro && !eight.pair(1,with:71))
precondition(eight.pair(2,with:1) && eight.index(2)==7)
eight.update(0,inputs:Array(2...8),detected:[2:.right])
precondition(eight.index(2)==7 && eight.style(2) == .right && eight.partners.isEmpty)
precondition(!eight.pair(71,with:72))

var composite = SeatMap()
composite.update(0,inputs:[1,2],detected:[1:.dual,2:.right])
precondition(composite.separate(1))
precondition(composite.style(1) == .left && composite.style(101) == .right)
precondition(composite.index(1) == nil && composite.index(101) == nil && composite.index(2) == 1)
precondition(composite.packed == 0x0300 && composite.rights == 0)
composite.move(101,to:7)
composite.move(1,to:0)
precondition(composite.index(1)==0 && composite.index(101)==7)
precondition(composite.packed == 0x0200000000000302 && UInt32(bitPattern:composite.rights) == 0xe000000e)
precondition(!composite.pair(1,with:2))
precondition(composite.pair(1,with:101) && composite.index(1)==7 && composite.isSystemPair(1))
composite.move(1,to:nil)
precondition(composite.separate(1))
precondition(composite.index(1) == nil && composite.index(101) == nil)
composite.update(0,inputs:[1,2],detected:[1:.left,2:.right],replaced:[1])
precondition(!composite.sources.contains(101) && composite.style(1) == .left && composite.index(1)==nil)
print("PASS: target seat, paired moves, independent split, disconnect and promotion, system split/rejoin, slot replacement, physical Pro")
