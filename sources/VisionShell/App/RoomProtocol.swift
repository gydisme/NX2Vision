import Foundation

// One packet holds a full controller snapshot. Packets may be lost or reordered.
struct RemotePad {
  private(set) var state = Pad()
  private var sequence: UInt16?
  private var last = -Double.infinity
  mutating func receive(_ data: Data, now: TimeInterval) -> Bool {
    guard data.count == 12 else { return false }
    let words = data.withUnsafeBytes { raw in
      (0..<6).map {
        UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self))
      }
    }
    if let previous = sequence {
      let step = words[0] &- previous
      guard step > 0, step < 32768 else { return false }
    }
    sequence = words[0]
    last = now
    func axis(_ i: Int) -> Float { max(-1, Float(Int16(bitPattern: words[i])) / 32767) }
    state = Pad(buttons: UInt64(words[1]), left: [axis(2), axis(3)], right: [axis(4), axis(5)])
    return true
  }
  mutating func expire(_ now: TimeInterval) -> Bool {
    guard now - last > 0.22, state != Pad() else { return false }
    state = Pad()
    return true
  }
}

struct RoomRequest {
  let method: String
  let path: String
  let body: Data
  enum Invalid: Error { case malformed }

  static func parse(_ data: Data, authority: String) throws -> RoomRequest? {
    guard data.count <= 65536 else { throw Invalid.malformed }
    guard let split = data.range(of: Data("\r\n\r\n".utf8)) else {
      if data.count > 8192 { throw Invalid.malformed }
      return nil
    }
    guard split.lowerBound <= 8192,
      let header = String(data: data[..<split.lowerBound], encoding: .utf8)
    else { throw Invalid.malformed }
    let lines = header.components(separatedBy: "\r\n")
    let first = lines[0].split(separator: " ")
    guard first.count == 3, first[2] == "HTTP/1.1" else { throw Invalid.malformed }
    var headers = [String: String]()
    for line in lines.dropFirst() {
      guard let colon = line.firstIndex(of: ":") else { throw Invalid.malformed }
      let key = line[..<colon].lowercased()
      guard headers[key] == nil else { throw Invalid.malformed }
      headers[key] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }
    guard headers["host"] == authority, headers["transfer-encoding"] == nil,
      let count = Int(headers["content-length"] ?? "0"), (0...57344).contains(count)
    else { throw Invalid.malformed }
    if first[0] == "POST" {
      guard headers["origin"] == "http://" + authority,
        headers["content-type"]?.lowercased() == "application/json"
      else { throw Invalid.malformed }
    }
    let body = data[split.upperBound...]
    guard body.count >= count else { return nil }
    guard body.count == count else { throw Invalid.malformed }
    return RoomRequest(method: String(first[0]), path: String(first[1]), body: Data(body))
  }
}

struct Invitation {
  private var secret: String? = UUID().uuidString
  let expires: TimeInterval
  init(now: TimeInterval) { expires = now + 300 }
  var fragment: String? { secret }
  mutating func consume(_ id: String, now: TimeInterval) -> Bool {
    guard let secret, id == secret, now < expires else { return false }
    self.secret = nil
    return true
  }
}
