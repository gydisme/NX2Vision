import Foundation

// The same touch preferences feed both the game host and PhoneLayout. Only
// read controller options from user files, never paths or launch arguments.
enum TouchSettings {
  static func read(game: URL, shared: URL, defaults: UserDefaults = .standard) -> [String: String] {
    let pairs = [
      ("touchSize", "DM_TOUCH_SIZE", "DM_TOUCH_SIZE_PORTRAIT", "medium"),
      ("touchStick", "DM_TOUCH_STICK", "DM_TOUCH_STICK_PORTRAIT", "corner"),
      ("touchMode", "DM_PROF_PAD_LAYOUT", "DM_PAD_LAYOUT_PORTRAIT", "3d"),
    ]
    let allowed = Set(pairs.flatMap { [$0.1, $0.2] } + ["DM_TOUCH_LAYOUT"])
    var env: [String: String] = [:]
    func mergeFile(_ folder: URL) {
      guard let text = try? String(contentsOf: folder.appending(path: "env.txt"), encoding: .utf8)
      else { return }
      for line in text.components(separatedBy: .newlines) {
        let fields = line.trimmingCharacters(in: .whitespaces)
          .split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard fields.count == 2, allowed.contains(String(fields[0])) else { continue }
        if env[String(fields[0])] == nil { env[String(fields[0])] = String(fields[1]) }
      }
    }
    mergeFile(game)
    let hasPortrait = pairs.contains { defaults.object(forKey: $0.0 + "Portrait") != nil }
    for (name, key, portrait, fallback) in pairs where env[key] == nil {
      let value = defaults.string(forKey: name)
      let upright = hasPortrait ? defaults.string(forKey: name + "Portrait") : value
      if let value, name == "touchMode" || value != fallback { env[key] = value }
      if env[portrait] == nil, upright != nil || env[key] != nil {
        env[portrait] = upright ?? fallback
      }
    }
    if env["DM_TOUCH_LAYOUT"] == nil { env["DM_TOUCH_LAYOUT"] = defaults.string(forKey: "touchLayout") }
    mergeFile(shared)
    return env
  }
}
