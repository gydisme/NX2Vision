import GameController
import SwiftUI

struct Game: Identifiable {
  let id: String
  let name: String
  let version: String
  let framework: URL
  let modules: [String]
  let identity: RomfsIdentity
  var folder: URL {
    URL.documentsDirectory.appending(path: "games/\(id)", directoryHint: .isDirectory)
  }
  var image: URL { folder.appending(path: "romfs.img") }

  static func catalogue() -> [Game] {
    guard let url = Bundle.main.privateFrameworksURL,
      let files = try? FileManager.default.contentsOfDirectory(
        at: url, includingPropertiesForKeys: nil)
    else { return [] }
    return files.compactMap { file -> Game? in
      guard file.lastPathComponent.hasPrefix("DmGame"),
        let data = try? Data(contentsOf: file.appending(path: "game.manifest.json")),
        let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let id = info["title_id"] as? String, file.lastPathComponent == "DmGame\(id).framework",
        let name = info["name"] as? String, let version = info["display_version"] as? String,
        let modules = info["modules"] as? [String], let line = info["romfs_identity"] as? String,
        let identity = RomfsIdentity.parse(line)
      else { return nil }
      return Game(
        id: id, name: name, version: version, framework: file, modules: modules, identity: identity)
    }.sorted { $0.name < $1.name }
  }
  func matches(_ url: URL) -> Bool { RomfsIdentity.ofImage(at: url) == identity }

  func load(_ url: URL, finish: @escaping () -> Void) throws -> UIViewController {
    let fm = FileManager.default
    for dir in ["save", "temp", "cheats"] {
      try fm.createDirectory(at: folder.appending(path: dir), withIntermediateDirectories: true)
    }
    var env = [
      "DM_PROFILE": framework.appending(path: "profile.tsv").path,
      "DM_ROMFS": url.path, "DM_SAVE": folder.appending(path: "save").path,
      "DM_TEMP": folder.appending(path: "temp").path,
      "DM_CHEATS": folder.appending(path: "cheats").path,
      "DM_NVN_SHMAP": framework.appending(path: "dm/shader_map.tsv").path,
      "DM_CONTROL_NACP": framework.appending(path: "dm/control.nacp").path,
      "DM_FONT_DIR": Bundle.main.bundleURL.appending(path: "dm/font").path,
      "DM_MSL_DIR": framework.appending(path: "msl").path,
      "DM_LAUNCHER": "0", "DM_LANG": "zh-Hant", "DM_TOUCH_HAPTICS": "0",
    ]
    // Keep the desktop and iOS profiles intact. The TV host needs P1 on
    // Npad No. 1 when the multiplayer menu switches away from Handheld.
    if id == "0100D9F01D474000" { env["DM_OPMODE"] = "1" }
    env["DM_PAD_MERGE"] = "0"
    env["DM_PAD_PRESS_TO_JOIN"] = "0"
    env.merge(TouchSettings.read(game: folder, shared: .documentsDirectory)) { current, _ in current }
    let aoc = folder.appending(path: "aoc")
    if fm.fileExists(atPath: aoc.path) { env["DM_AOC_DIR"] = aoc.path }
    if let text = try? String(contentsOf: framework.appending(path: "dm/env.txt"), encoding: .utf8)
    {
      for line in text.split(separator: "\n") where line.hasPrefix("DM_") {
        let pair = line.split(separator: "=", maxSplits: 1)
        if pair.count == 2 && env[String(pair[0])] == nil { env[String(pair[0])] = String(pair[1]) }
      }
    }
    fm.changeCurrentDirectoryPath(URL.documentsDirectory.path)
    let args = ["dmhost", framework.appending(path: "dm").path] + modules
    var failure: NSError?
    guard let view = StartGame(framework, env, args, finish, &failure) else {
      throw failure ?? CocoaError(.executableLoad)
    }
    return view
  }
}

struct GameScreen: UIViewControllerRepresentable {
  let game: UIViewController
  func makeUIViewController(context: Context) -> UIViewController {
    let interaction = GCEventInteraction()
    interaction.handledEventTypes = .gamepad
    interaction.receivesEventsInView = false
    game.view.addInteraction(interaction)
    return game
  }
  func updateUIViewController(_ view: UIViewController, context: Context) {}
}
