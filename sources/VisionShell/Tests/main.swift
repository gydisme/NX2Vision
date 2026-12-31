import Foundation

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
