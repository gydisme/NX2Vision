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

// One unordered datagram is the whole device. No client can specify a player.
// Sequence, presence mask, requested preset, acknowledged revision, 5 × 10B.
struct DeviceInput {
  private(set) var pads = Array(repeating: Pad(), count: 5)
  private(set) var mask = 1
  private(set) var requested = 255
  private(set) var revision = 0
  private var sequence: UInt16?
  private var last = -Double.infinity

  mutating func receive(_ data: Data, now: TimeInterval) -> Bool {
    guard data.count == 56 else { return false }
    let bytes = Array(data)
    func word(_ i: Int) -> UInt16 { UInt16(bytes[i]) | UInt16(bytes[i+1]) << 8 }
    let seq = word(0)
    if let sequence {
      let step = seq &- sequence
      guard step > 0 && step < 32768 else { return false }
    }
    guard bytes[2] & 0xe1 == 1 else { return false }
    sequence = seq
    mask = Int(bytes[2])
    requested = Int(bytes[3])
    revision = Int(word(4))
    last = now
    func axis(_ n: Int) -> Float { max(-1, Float(Int16(bitPattern: word(n))) / 32767) }
    for i in pads.indices {
      let j = 6 + i*10
      pads[i] = mask & (1 << i) == 0 ? Pad() :
        Pad(buttons: UInt64(word(j)), left: [axis(j+2),axis(j+4)], right: [axis(j+6),axis(j+8)])
    }
    return true
  }
  mutating func expire(_ now: TimeInterval) {
    if now - last > 0.22 && pads.contains(where: { $0 != Pad() }) {
      pads = Array(repeating: Pad(), count: 5)
    }
  }
}

// IDs 0...8 are local. Each guest owns an independent block of ten IDs,
// starting with its touch surface followed by up to four Web Gamepads.
enum PadStyle: Int, CaseIterable {
  case pro, left, right, dual
  var label: String { ["Pro", "Joy-Con L", "Joy-Con R", "Joy-Con L + R"][rawValue] }
}

struct SeatMap {
  static let capacity = 8
  static let maxGuests = capacity - 1
  private(set) var seats = [Int?](repeating: nil, count: capacity)
  private(set) var sources = Set<Int>()
  private(set) var partners = [Int:Int]()
  private var styles = [Int:PadStyle]()
  private var manual = Set<Int>()

  func primary(_ id: Int) -> Int { partners.first(where: { $0.value == id })?.key ?? id }
  func index(_ id: Int) -> Int? { seats.firstIndex(of: primary(id)) }
  func style(_ id: Int) -> PadStyle { styles[primary(id)] ?? .pro }

  mutating func move(_ id: Int, to index: Int?) {
    guard sources.contains(id), index.map(seats.indices.contains) ?? true else { return }
    let first = primary(id)
    manual.insert(first / 10)
    let old = seats.firstIndex(of: first)
    if let old { seats[old] = index.flatMap { seats[$0] } }
    if let index {
      if let displaced = seats[index] { manual.insert(displaced/10) }
      seats[index] = first
    }
  }

  mutating func configure(_ id: Int, as style: PadStyle) {
    guard sources.contains(id) else { return }
    let first = primary(id)
    manual.insert(first/10)
    if let right = partners.removeValue(forKey:first) {
      styles[first] = .left
      styles[right] = .right
      if let free = seats.firstIndex(of:nil) { seats[free] = right }
    }
    styles[id] = style
  }

  mutating func pair(_ left: Int, _ right: Int) {
    guard left != right, sources.contains(left), sources.contains(right),
          primary(left) == left, primary(right) == right,
          partners[left] == nil, partners[right] == nil else { return }
    manual.formUnion([left/10,right/10])
    if let from = seats.firstIndex(of:right) {
      seats[from] = seats.contains(left) ? nil : left
    } else if !seats.contains(left), let free = seats.firstIndex(of:nil) {
      seats[free] = left
    }
    styles[left] = .dual
    partners[left] = right
  }

  mutating func update(_ device: Int, inputs: [Int], detected: [Int:PadStyle] = [:]) {
    let touch = device * 10
    let old = sources.filter { $0/10 == device }
    let current = Set(inputs)
    guard old != current else { return }
    let gone = old.subtracting(current)
    let added = current.subtracting(old)
    for id in added { styles[id] = detected[id] }
    for (left,right) in partners where gone.contains(left) || gone.contains(right) {
      partners[left] = nil
      if gone.contains(left) && !gone.contains(right) {
        if let position = seats.firstIndex(of:left) { seats[position] = right }
        styles[right] = .right
      } else if !gone.contains(left) { styles[left] = .left }
    }
    for id in gone { styles[id] = nil }
    let lost = seats.indices.filter { seats[$0].map(gone.contains) ?? false }
    sources.subtract(old)
    sources.formUnion(current)
    for i in lost { seats[i] = nil }
    if current.isEmpty { manual.remove(device); return }
    if manual.contains(device) { return }
    // Keep the original seat when the first gamepad takes over touch.
    let hardware = inputs.filter { $0 != touch }
    var preferred = lost
    if !hardware.isEmpty, let i = seats.firstIndex(of:touch) {
      seats[i] = nil
      preferred.insert(i,at:0)
    }
    for id in (hardware.isEmpty ? inputs : hardware) where index(id) == nil {
      if let i = preferred.first(where: { seats[$0] == nil }) ?? seats.firstIndex(of:nil) {
        seats[i] = id
      }
    }
  }

  var packed: UInt64 {
    seats.enumerated().reduce(0) { result, row in
      guard let id = row.element else { return result }
      return result | (UInt64(id < 10 ? id+1 : 255) << (row.offset*8))
    }
  }
  var modes: Int32 {
    seats.enumerated().reduce(0) { bits, row in
      guard let id = row.element else { return bits }
      return bits | (Int32(style(id).rawValue) << (row.offset*2))
    }
  }
  var rights: Int32 {
    seats.enumerated().reduce(0) { bits, row in
      guard let id = row.element, let right = partners[id] else { return bits }
      return bits | (Int32(right < 10 ? right+1 : 15) << (row.offset*4))
    }
  }
}
