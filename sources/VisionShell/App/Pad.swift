import Foundation

// Values match dm/host/dm_input.h.
enum Key: Int, CaseIterable {
  case a, b, x, y, ls, rs, l, r, zl, zr, plus, minus, left, up, right, down
  var mask: UInt64 { 1 << rawValue }
  var label: String {
    ["A", "B", "X", "Y", "L3", "R3", "L", "R", "ZL", "ZR", "+", "−", "←", "↑", "→", "↓"][rawValue]
  }
}

struct Pad: Equatable {
  var buttons: UInt64 = 0
  var left = SIMD2<Float>.zero
  var right = SIMD2<Float>.zero
  mutating func press(_ key: Key) { buttons |= key.mask }
  func has(_ key: Key) -> Bool { buttons & key.mask != 0 }
  static func axis(_ x: Float) -> Int32 { Int32((min(1, max(-1, x)) * 32767).rounded()) }
}
