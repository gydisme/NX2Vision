// The simulator app supplies the same button name and lifecycle as DmGamepad.
// Append this fixture to PhoneRoomHost.swift for access to its private methods.
@MainActor @Observable final class Room {
  var invite: URL?
  var status = ""
  var open = false
  var connected = false
  var unread = false
  var guests = [Int]()
  var participantCount: Int { 1 + (connected ? guests.count : 0) }
  var occupancy: String { "\(participantCount)/\(SeatMap.maxGuests + 1)" }
  func cancelInvite() { open = false; invite = nil }
  var quality = false
  var route: Int32 = 0
  var active = true
  var waiting = false
  func enterLibrary() { waiting = true }
  func resumeGame() { waiting = false }
  var canRetryLAN = false
  func retryLAN() { canRetryLAN = false }
  func prepareInvite() {
    open = true
    status = "Waiting for P2"
    invite = URL(string: "https://example.invalid/#test")
  }
  func close() { open = false; connected = false; invite = nil; status = ""; route = 0 }
}
enum SeatMap { static let maxGuests = 11 }
struct RoomToasts: View {
  let room: Room
  var body: some View { EmptyView() }
}
struct RoomChat: View {
  let room: Room
  let showMembers: Bool
  let close: () -> Void
  var body: some View { Text("Chat") }
}
struct RoomPanel: View {
  let resume: () -> Void
  let share: (URL) -> Void
  let room: Room
  let openMembers: () -> Void
  var body: some View { Button("Done", action:resume) }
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
    let manage = host.section().children[0] as! UIAction
    let invite = host.section().children[1] as! UIAction
    let japanese = UserDefaults.standard.string(forKey: "TestLanguage") == "ja"
    precondition(invite.title == (japanese ? "友達を招待" : "Invite a friend") && invite.image != nil)
    let presenter = UIButton()
    presenter.addAction(manage, for: .primaryActionTriggered)
    NotificationCenter.default.post(name: Notification.Name("DMGearMenuWillDisplay"), object: gear)
    presenter.sendActions(for: .primaryActionTriggered)
    await wait(150)
    precondition(host.manager == nil && root.presentedViewController == nil)
    NotificationCenter.default.post(name: Notification.Name("DMGearMenuDidDismiss"), object: gear)
    await wait(900)
    precondition(host.manager != nil && root.presentedViewController === host.manager)
    let dismissed = host.manager!
    host.room.guests = Array(1...11)
    precondition(host.section().children.count == 1)
    await withCheckedContinuation { done in root.dismiss(animated:false) { done.resume() } }
    pass("manager waits for gear dismissal; guest invitation available until eleven peers")
    host.showManager()
    for _ in 0..<30 where root.presentedViewController == nil { await wait(100) }
    precondition(root.presentedViewController != nil && root.presentedViewController !== dismissed)
    await withCheckedContinuation { done in root.dismiss(animated:false) { done.resume() } }
    let blocker = UIViewController()
    await withCheckedContinuation { done in root.present(blocker,animated:false) { done.resume() } }
    host.showManager()
    await withCheckedContinuation { done in root.dismiss(animated:false) { done.resume() } }
    NotificationCenter.default.post(name: Notification.Name("DMGearMenuWillDisplay"), object: gear)
    NotificationCenter.default.post(name: Notification.Name("DMGearMenuDidDismiss"), object: gear)
    await wait(500)
    precondition(root.presentedViewController == nil)
    pass("dismissed panel can reopen; a blocked request cannot open from another gear action")
    host.room.guests = []
    if UserDefaults.standard.bool(forKey: "PanelOnly") {
      stop()
      precondition(gear.menu?.children.count == 1 && current == nil)
      pass("panel teardown restores original menu")
      return
    }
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
    let waiting = host.section().children[1] as! UIMenu
    precondition(waiting.title == host.room.status && waiting.children.count == 3)
    host.room.canRetryLAN = true
    precondition((host.section().children[1] as! UIMenu).children.count == 4)
    background()
    precondition(host.room.invite != nil && host.room.open)
    host.room.canRetryLAN = false
    pass("direct fallback action and pending share survive messaging switch")
    while host.sheet?.isBeingPresented == true { await wait(100) }
    root.dismiss(animated: false)
    await wait(400)
    precondition(host.room.open && host.room.invite != nil)
    precondition(host.countLabel.text == "1/12" && !host.countLabel.isHidden)
    precondition(!host.countLabel.isUserInteractionEnabled && host.countLabel.superview === gear)
    precondition(gear.tintColor == UIColor.systemBlue)
    pass("invite action presents share panel, waiting tint and share/copy/close")
    host.share(host.room.invite!)
    await wait(900)
    while host.sheet?.isBeingPresented == true { await wait(100) }
    precondition(root.presentedViewController is UIActivityViewController)
    host.room.guests = [1]
    await wait(400)
    precondition(root.presentedViewController == nil)
    precondition(host.room.open && host.room.invite != nil)
    pass("arrival dismisses share panel while the same URL stays available")
    precondition(host.countLabel.text == "1/12")
    host.room.connected = true
    host.room.cancelInvite()
    host.room.status = ""
    await wait(400)
    precondition(gear.tintColor == UIColor.systemGreen && manage.title == (japanese ? "コントローラと画面" : "Controllers & Displays"))
    precondition(host.section().children.count == 2)
    precondition(host.countLabel.text == "2/12" && !host.countLabel.isHidden)
    precondition(host.chatButton.superview === pad && host.toastHost?.view.isUserInteractionEnabled == false)
    precondition(host.chatButton.frame.minY >= gear.frame.maxY + 8)
    let block = CGRect(x:80,y:90,width:90,height:90)
    let clear = freePoint(CGPoint(x:120,y:125),in:CGRect(x:22,y:22,width:280,height:420),avoiding:[block])
    precondition(!block.contains(clear))
    pass("chat position avoids covered game controls")
    host.chatButton.sendActions(for:.touchUpInside)
    await wait(850)
    precondition(root.presentedViewController == nil && host.chatHost?.parent === root)
    precondition(host.chatHost?.view.window === window)
    host.chatHost?.rootView.close()
    precondition(host.chatHost == nil)
    host.showManager()
    await wait(850)
    guard let panel = host.manager as? UIHostingController<RoomPanel> else { fatalError() }
    panel.rootView.openMembers()
    await wait(900)
    precondition(host.chatHost?.rootView.showMembers == true && root.presentedViewController == nil)
    host.closeChat()
    pass("chat and member list use child overlay without modal input gate")
    host.room.guests = Array(1...11)
    await wait(200)
    precondition(host.countLabel.text == "12/12")
    host.room.close()
    await wait(400)
    precondition(host.countLabel.isHidden && host.chatButton.superview == nil && host.toastHost == nil)
    pass("noninteractive counter: 1/12, 2/12, 12/12, hidden on close")
    precondition(gear.tintColor == UIColor.white)
    host.room.open = true
    background()
    precondition(!host.room.open)
    stop()
    precondition(gear.menu?.children.count == 1 && current == nil)
    pass("background and teardown restore original menu")
    install(in:window)
    await wait(450)
    let previous = current!.room
    previous.open = true
    previous.connected = true
    previous.guests = [1]
    returnToLibrary()
    precondition(previous.waiting && current?.lobby.window === window)
    install(in:window)
    await wait(450)
    precondition(current?.room === previous && !previous.waiting && previous.connected)
    stop()
    pass("library to next game keeps room and removes library button")
  }
}
