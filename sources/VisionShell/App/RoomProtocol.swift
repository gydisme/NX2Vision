import Foundation
import CryptoKit

// Name updates use their own sequence on the unordered, unreliable channel.
// A zero-length name restores this connection's default, independent of seat.
struct GuestName {
  private(set) var sequence = 0
  private(set) var text = ""

  func display(for device: Int) -> String {
    text.isEmpty ? "Player \(device + 1)" : text
  }

  mutating func receive(_ packet: Data) -> Bool {
    guard packet.count == 68 else { return false }
    let bytes = [UInt8](packet)
    let next = Int(bytes[2]) | (Int(bytes[3]) << 8)
    let size = Int(bytes[1])
    guard bytes[0] == 1, next > sequence, size <= 64,
          let raw = String(bytes: bytes[4..<(4 + size)], encoding: .utf8),
          raw.utf16.count <= 20 else { return false }
    text = Self.cleanName(raw)
    sequence = next
    return true
  }

  static func cleanName(_ raw: String) -> String {
    var clean = ""
    for scalar in raw.unicodeScalars {
      if scalar.properties.isBidiControl || scalar.properties.isWhitespace {
        clean.append(" ")
      } else if !CharacterSet.controlCharacters.contains(scalar) || scalar == "\u{200D}" {
        clean.unicodeScalars.append(scalar)
      }
    }
    return clean.split(separator: " ").joined(separator: " ")
  }
}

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
  let fragment = UUID().uuidString
  private var offers = Set<SHA256.Digest>()

  // The room link is reusable. Replaying an identical handshake never reserves another seat.
  mutating func accept(_ key: String, offer: String) -> Bool {
    key == fragment && offers.insert(SHA256.hash(data: Data(offer.utf8))).inserted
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
  mutating func resync() {
    sequence = nil
    expire(.infinity)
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
  // Spectators share the room without consuming a game seat.
  static let maxGuests = 11
  private(set) var seats = [Int?](repeating: nil, count: capacity)
  private(set) var sources = Set<Int>()
  private(set) var partners = [Int:Int]()
  private(set) var detected = [Int:PadStyle]()
  private var touchStyles = [Int:PadStyle]()
  private var uprightOverrides = [Int:Bool]()
  private var splitComposites = Set<Int>()
  private var manual = Set<Int>()

  // Logical right halves of system-combined Joy-Cons have their own IDs.
  private static let virtualOffset = 1000
  static func device(_ id: Int) -> Int { id >= virtualOffset ? 0 : id / 10 }
  static func isTouch(_ id: Int) -> Bool { id < virtualOffset && id % 10 == 0 }
  private func physical(_ id: Int) -> Int { id >= Self.virtualOffset ? id - Self.virtualOffset : id }
  func isVirtualHalf(_ id: Int) -> Bool { splitComposites.contains(physical(id)) }
  func identifiedHalf(_ id: Int, right: Bool) -> Int {
    splitComposites.contains(id) && right ? id + Self.virtualOffset : id
  }
  func isSystemPair(_ id: Int) -> Bool { detected[id] == .dual && !isVirtualHalf(id) }
  func primary(_ id: Int) -> Int { partners.first(where: { $0.value == id })?.key ?? id }
  func index(_ id: Int) -> Int? { seats.firstIndex(of: primary(id)) }
  func style(_ id: Int) -> PadStyle {
    if isVirtualHalf(id) { return id == physical(id) ? .left : .right }
    let first = primary(id)
    if partners[first] != nil { return .dual }
    return detected[first] ?? touchStyles[first] ?? .pro
  }

  func canChangeGrip(_ id: Int) -> Bool {
    sources.contains(id) && (style(id) == .left || style(id) == .right)
  }

  func isUpright(_ id: Int) -> Bool {
    // Split halves of an extended controller already have native axes.
    uprightOverrides[id] ?? isVirtualHalf(id)
  }

  mutating func setUpright(_ enabled: Bool, for id: Int) {
    guard canChangeGrip(id) else { return }
    uprightOverrides[id] = enabled
  }

  mutating func move(_ id: Int, to index: Int?) {
    guard sources.contains(id), index.map(seats.indices.contains) ?? true else { return }
    let first = primary(id)
    manual.insert(Self.device(first))
    let old = seats.firstIndex(of: first)
    if let old { seats[old] = index.flatMap { seats[$0] } }
    if let index {
      if let displaced = seats[index] { manual.insert(Self.device(displaced)) }
      seats[index] = first
    }
  }

  mutating func configure(_ id: Int, as style: PadStyle) {
    guard sources.contains(id), Self.isTouch(id) else { return }
    manual.insert(Self.device(id))
    touchStyles[id] = style
  }

  func canPair(_ id: Int, with target: Int) -> Bool {
    guard id != target, sources.contains(id), sources.contains(target),
          Self.device(id) == 0, Self.device(target) == 0,
          primary(id) == id, primary(target) == target,
          partners[id] == nil, partners[target] == nil else { return false }
    if isVirtualHalf(id) || isVirtualHalf(target) { return physical(id) == physical(target) }
    return (detected[id] == .left && detected[target] == .right)
        || (detected[id] == .right && detected[target] == .left)
  }

  @discardableResult mutating func pair(_ id: Int, with target: Int) -> Bool {
    guard canPair(id, with:target) else { return false }
    let seat = index(target) ?? index(id) ?? seats.firstIndex(of:nil)
    if let index = index(id) { seats[index] = nil }
    if let index = index(target) { seats[index] = nil }
    manual.insert(0)
    let left = style(id) == .left ? id : target
    let right = left == id ? target : id
    if isVirtualHalf(left) {
      splitComposites.remove(left)
      sources.remove(right)
      uprightOverrides[left] = nil
      uprightOverrides[right] = nil
    } else {
      partners[left] = right
    }
    if let seat { seats[seat] = left }
    return true
  }

  @discardableResult mutating func separate(_ id: Int) -> Bool {
    let first = primary(id)
    guard sources.contains(first), isSystemPair(first) || partners[first] != nil else { return false }
    // Clear the shared seat before unlinking so neither half inherits it.
    move(first, to:nil)
    if isSystemPair(first) {
      splitComposites.insert(first)
      sources.insert(first + Self.virtualOffset)
    } else {
      partners[first] = nil
    }
    return true
  }

  mutating func update(_ device: Int, inputs: [Int], detected: [Int:PadStyle] = [:],
                       replaced: Set<Int> = []) {
    let touch = device * 10
    let old = sources.filter { $0 < Self.virtualOffset && Self.device($0) == device }
    let current = Set(inputs)
    let changed = old.intersection(current).filter { replaced.contains($0) || self.detected[$0] != detected[$0] }
    guard old != current || !changed.isEmpty else { return }
    var gone = old.subtracting(current).union(changed)
    for id in splitComposites.intersection(gone) {
      splitComposites.remove(id)
      gone.insert(id + Self.virtualOffset)
    }
    for (left,right) in partners where gone.contains(left) || gone.contains(right) {
      partners[left] = nil
      if gone.contains(left) && !gone.contains(right) {
        if let position = seats.firstIndex(of:left) { seats[position] = right }
      }
    }
    for id in gone {
      uprightOverrides[id] = nil
      self.detected[id] = nil
      touchStyles[id] = nil
    }
    for id in current { self.detected[id] = detected[id] }
    let lost = seats.indices.filter { seats[$0].map(gone.contains) ?? false }
    sources.subtract(gone)
    sources.formUnion(current)
    for i in lost { seats[i] = nil }
    if current.isEmpty { manual.remove(device); return }
    if manual.contains(device) {
      // Return the vacated seat to the visitor's touch controls when their
      // last seated controller drops out. Preserve every other assignment.
      if device > 0, let seat = lost.first, current.contains(touch),
         !current.contains(where: { index($0) != nil }) {
        seats[seat] = touch
      }
      return
    }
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
      return result | (UInt64(Self.device(id) == 0 ? physical(id)+1 : 255) << (row.offset*8))
    }
  }
  var modes: Int32 {
    seats.enumerated().reduce(0) { bits, row in
      guard let id = row.element else { return bits }
      // The low 16 bits retain the original two-bit controller styles.
      // Bits 16...23 request an upright grip, one bit per seat.
      let grip: Int32 = canChangeGrip(id) && isUpright(id) ? 1 << (16 + row.offset) : 0
      return bits | grip | (Int32(style(id).rawValue) << (row.offset*2))
    }
  }
  var rights: Int32 {
    seats.enumerated().reduce(0) { bits, row in
      guard let id = row.element else { return bits }
      let right = isVirtualHalf(id) ? 14 : partners[id].map { $0+1 } ?? 0
      return bits | (Int32(right) << (row.offset*4))
    }
  }
}
