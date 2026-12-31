// The simulator app supplies the same button name and lifecycle as DmGamepad.
// Append this fixture to PhoneRoomHost.swift for access to its private methods.
@MainActor @Observable final class Room {
  var invite: URL?
  var status = ""
  var open = false
  var connected = false
  var quality = false
  var route: Int32 = 0
  var active = true
  func prepareInvite() {
    open = true
    status = "Waiting for P2"
    invite = URL(string: "https://example.invalid/#test")
  }
  func close() { open = false; connected = false; invite = nil; status = ""; route = 0 }
}
func PhoneRoomReady() -> Bool { true }
func dm_shell_active_game_id() -> UnsafePointer<CChar>? { ("0000000000000011" as NSString).utf8String }
@objc(DmFw_0000000000000011_DmMenuButton) final class TestGear: UIButton {}
@main final class GearCheck: UIResponder, UIApplicationDelegate {
  func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                   options: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: nil, sessionRole: session.role)
    config.delegateClass = GearScene.self
    return config
  }
}
final class GearScene: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
    let win = UIWindow(windowScene: scene as! UIWindowScene)
    window = win
    let vc = UIViewController()
    vc.view.backgroundColor = .systemIndigo
    win.rootViewController = vc
    win.makeKeyAndVisible()
    Task { await PhoneRoomHost.exercise(win, vc) }
  }
}
extension PhoneRoomHost {
  static func exercise(_ window: UIWindow, _ root: UIViewController) async {
    let log = URL.documentsDirectory.appending(path: "gear-test.txt")
    var results = ""
    func pass(_ text: String) {
      results += "PASS: " + text + "\n"
      try! results.write(to: log, atomically: true, encoding: .utf8)
    }
    func wait(_ ms: Int) async { try! await Task.sleep(for: .milliseconds(ms)) }
    install(in: window)
    await wait(150)
    let pad = UIView(frame: root.view.bounds)
    let gear = TestGear(frame: CGRect(x: pad.bounds.midX - 22, y: 90, width: 44, height: 44))
    gear.setImage(UIImage(systemName: "gearshape.fill"), for: .normal)
    gear.tintColor = .white
    gear.showsMenuAsPrimaryAction = true
    let original = UIMenu(title: "Settings", children: [UIDeferredMenuElement.uncached { done in
      done([UIAction(title: "Take Screenshot", image: UIImage(systemName: "camera")) { _ in },
            UIAction(title: "Controller layout") { _ in }])
    }])
    gear.menu = original
    pad.addSubview(gear)
    root.view.addSubview(pad)
    await wait(550)
    let host = current!
    precondition(host.gear === gear && gear.menu?.children.count == 2)
    precondition(pad.subviews.count == 1 && gear.frame.width == 44)
    pass("found late game gear, no extra controls, original deferred settings preserved")
    let invite = host.section().children[0] as! UIAction
    let japanese = UserDefaults.standard.string(forKey: "TestLanguage") == "ja"
    precondition(invite.title == (japanese ? "AirDropで招待" : "Invite via AirDrop") && invite.image != nil)
    gear.performPrimaryAction()
    await wait(4800)
    gear.contextMenuInteraction?.dismissMenu()
    await wait(1800)
    let proxy = UIButton()
    proxy.addAction(invite, for: .primaryActionTriggered)
    proxy.sendActions(for: .primaryActionTriggered)
    for _ in 0..<60 {
      if root.presentedViewController is UIActivityViewController { break }
      await wait(100)
    }
    await wait(800)
    precondition(host.lastURL == host.room.invite && host.sheet != nil)
    precondition(host.room.open && root.presentedViewController is UIActivityViewController)
    let waiting = host.section().children[0] as! UIMenu
    precondition(waiting.title == (japanese ? "P2の参加を待機中" : "Waiting for P2") && waiting.children.count == 3)
    while host.sheet?.isBeingPresented == true { await wait(100) }
    root.dismiss(animated: false)
    await wait(400)
    precondition(host.room.open && host.room.invite != nil)
    precondition(gear.tintColor == UIColor.systemBlue)
    pass("invite action presents share panel, waiting tint and share/copy/close")
    host.share(host.room.invite!)
    await wait(900)
    while host.sheet?.isBeingPresented == true { await wait(100) }
    precondition(root.presentedViewController is UIActivityViewController)
    host.room.invite = nil
    host.room.status = "Connecting P2…"
    await wait(400)
    precondition(root.presentedViewController == nil)
    pass("cancel retains room, re-share works, guest automatically dismisses share panel")
    host.room.connected = true
    host.room.route = 1
    await wait(400)
    let connected = host.section().children[0] as! UIMenu
    precondition(gear.tintColor == UIColor.systemGreen && connected.title == (japanese ? "P2が接続しました" : "P2 connected"))
    precondition(connected.children.count == 2 && connected.subtitle == (japanese ? "低遅延 · 540p60" : "Low latency · 540p60"))
    host.room.quality = true
    await wait(150)
    let updated = host.section().children[0] as! UIMenu
    precondition(updated.subtitle == (japanese ? "高画質 · 720p30" : "High quality · 720p30") && updated.children[0].title == updated.subtitle)
    pass("guest mode changes reflected in gear and connected submenu")
    let closeButton = UIButton()
    closeButton.addAction(connected.children[1] as! UIAction, for: .primaryActionTriggered)
    closeButton.sendActions(for: .primaryActionTriggered)
    await wait(200)
    precondition(!host.room.open && gear.tintColor == UIColor.white)
    pass("joined tint, disconnect and original tint restoration")
    host.room.open = true
    background()
    precondition(!host.room.open)
    stop()
    precondition(gear.menu?.children.count == 1 && current == nil)
    pass("background and teardown restore original menu")
  }
}
