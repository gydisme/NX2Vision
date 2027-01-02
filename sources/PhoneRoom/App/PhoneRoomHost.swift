import Observation
import UIKit
import SwiftUI

private func menuText(_ english: String) -> String {
  NSLocalizedString(english, tableName: "RoomMenu", comment: "")
}

// Keep the game framework's own gear, hit testing, drag behavior and uncached
// settings menu. The shell owns just the first section and the share sheet.
@MainActor @objc(PhoneRoomHost) final class PhoneRoomHost: NSObject {
  private static var current: PhoneRoomHost?
  private static let sectionID = UIMenu.Identifier("NX2Apple.PhoneRoom")
  private let room: Room
  private let lobby = UIButton(type:.system)
  private init(room:Room) { self.room = room; super.init() }
  private var geometry: NSKeyValueObservation?
  private var fade: Task<Void,Never>?
  private var dragOffset = CGPoint.zero
  private weak var gameWindow: UIWindow?
  private weak var gear: UIButton?
  private let countLabel = UILabel()
  private let chatButton = UIButton(type:.system)
  private var chatHost: UIHostingController<RoomChat>?
  private var toastHost: UIHostingController<RoomToasts>?
  private var original: UIMenu?
  private var originalTint: UIColor?
  private var originalValue: String?
  private weak var sheet: UIActivityViewController?
  private var pendingShare: Task<Void, Never>?
  private var lastURL: URL?
  private weak var manager: UIViewController?
  private var gearMenuVisible = false
  private var managerRequested = false
  private var gearObservers: [NSObjectProtocol] = []
  private var joined = false
  private var guestCount = 0
  private var announcedFailure = ""
  private var search: Task<Void, Never>?

  @objc(installIn:) static func install(in window: UIWindow) {
    let previous = current?.room.waiting == true ? current?.room : nil
    if previous != nil { current?.detach() } else { stop() }
    current = nil
    guard let root = window.rootViewController, PhoneRoomReady(),
          let game = dm_shell_active_game_id() else { previous?.close(); return }
    let host = PhoneRoomHost(room:previous ?? Room())
    host.gameWindow = window
    host.room.resumeGame()
    host.lastURL = host.room.invite
    current = host
    // The pad is created in viewDidAppear, sometimes after the shell callback.
    let name = "DmFw_\(String(cString: game))_DmMenuButton"
    host.search = Task { [weak root, weak host] in
      for _ in 0..<100 {
        guard let host, let root, current === host, !Task.isCancelled else { return }
        if let view = root.viewIfLoaded, let button = findGear(in: view, named: name),
           let menu = button.menu {
          host.attach(button, menu: menu)
          return
        }
        do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
      }
      NSLog("PhoneRoom: game menu unavailable")
    }
  }

  private static func findGear(in view: UIView, named name: String) -> UIButton? {
    if let button = view as? UIButton, NSStringFromClass(type(of: button)) == name {
      return button
    }
    for child in view.subviews {
      if let button = findGear(in: child, named: name) { return button }
    }
    return nil
  }

  private func attach(_ button: UIButton, menu: UIMenu) {
    gear = button
    countLabel.isUserInteractionEnabled = false
    countLabel.isAccessibilityElement = false
    countLabel.isHidden = true
    countLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
    countLabel.textAlignment = .center
    countLabel.textColor = .white
    countLabel.backgroundColor = UIColor.black.withAlphaComponent(0.8)
    countLabel.layer.cornerRadius = 7
    countLabel.clipsToBounds = true
    countLabel.translatesAutoresizingMaskIntoConstraints = false
    button.addSubview(countLabel)
    NSLayoutConstraint.activate([
      countLabel.centerXAnchor.constraint(equalTo: button.centerXAnchor),
      countLabel.centerYAnchor.constraint(equalTo: button.bottomAnchor),
      countLabel.widthAnchor.constraint(equalToConstant: 38),
      countLabel.heightAnchor.constraint(equalToConstant: 15)
    ])
    original = menu
    originalTint = button.tintColor
    originalValue = button.accessibilityValue
    let first = UIDeferredMenuElement.uncached { [weak self] done in
      guard let self else { done([]); return }
      done([self.section()])
    }
    button.menu = menu.replacingChildren([first] + menu.children)
    let center = NotificationCenter.default
    gearObservers = [
      center.addObserver(forName: Notification.Name("DMGearMenuWillDisplay"), object: button,
                         queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.managerRequested = false
          self?.gearMenuVisible = true
        }
      },
      center.addObserver(forName: Notification.Name("DMGearMenuDidDismiss"), object: button,
                         queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.gearMenuVisible = false
          self?.presentRequestedManager()
        }
      },
      center.addObserver(forName: UIScene.didActivateNotification, object: nil,
                         queue: .main) { [weak self] notice in
        MainActor.assumeIsolated {
          guard let self, let scene = notice.object as? UIWindowScene,
                scene === self.gear?.window?.windowScene else { return }
          self.presentRequestedManager()
        }
      }
    ]
    observe()
    refresh()
  }

  private func attachChat(to gear: UIButton) {
    guard let pad = gear.superview, let root = gear.window?.rootViewController else { return }
    chatButton.accessibilityLabel = menuText("Chat")
    chatButton.backgroundColor = .black.withAlphaComponent(0.58)
    chatButton.tintColor = .white
    chatButton.layer.cornerRadius = 19
    if chatButton.gestureRecognizers?.contains(where: { $0.name == "room.drag" }) != true {
      let hold = UILongPressGestureRecognizer(target:self,action:#selector(dragChat(_:)))
      hold.minimumPressDuration = 0.35
      hold.name = "room.drag"
      chatButton.addGestureRecognizer(hold)
      chatButton.addAction(UIAction { [weak self] _ in self?.showChat() },for:.touchUpInside)
    }
    chatButton.bounds.size = CGSize(width:38,height:38)
    pad.addSubview(chatButton)
    placeChat()
    geometry = pad.layer.observe(\.bounds,options:[.new]) { [weak self] _,_ in
      Task { @MainActor in self?.placeChat() }
    }
    wakeChat()
    let overlay = UIHostingController(rootView:RoomToasts(room:room))
    overlay.view.backgroundColor = .clear
    overlay.view.isUserInteractionEnabled = false
    overlay.view.translatesAutoresizingMaskIntoConstraints = false
    root.addChild(overlay)
    root.view.addSubview(overlay.view)
    overlay.didMove(toParent:root)
    let area = root.view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      overlay.view.topAnchor.constraint(equalTo:area.topAnchor, constant:8),
      overlay.view.leadingAnchor.constraint(equalTo:area.leadingAnchor,constant:10),
      overlay.view.trailingAnchor.constraint(equalTo:area.trailingAnchor,constant:-10),
      overlay.view.bottomAnchor.constraint(equalTo:area.bottomAnchor,constant:-8)
    ])
    toastHost = overlay
  }

  private func wakeChat() {
    fade?.cancel()
    chatButton.alpha = 1
    fade = Task { [weak self] in
      do { try await Task.sleep(for:.seconds(3)) } catch { return }
      guard let self, !room.unread else { return }
      UIView.animate(withDuration:0.35) { self.chatButton.alpha = 0.38 }
    }
  }

  static func freePoint(_ target:CGPoint, in area:CGRect, avoiding blocks:[CGRect]) -> CGPoint {
    func clamp(_ p:CGPoint) -> CGPoint {
      CGPoint(x:max(area.minX,min(area.maxX,p.x)),y:max(area.minY,min(area.maxY,p.y)))
    }
    let p = clamp(target)
    let xs = [p.x,area.minX,area.maxX] + blocks.flatMap { [$0.minX-1,$0.maxX+1] }
    let ys = [p.y,area.minY,area.maxY] + blocks.flatMap { [$0.minY-1,$0.maxY+1] }
    var best = p, distance = CGFloat.infinity
    for x in xs where x >= area.minX && x <= area.maxX {
      for y in ys where y >= area.minY && y <= area.maxY {
        let q = CGPoint(x:x,y:y)
        let d = hypot(x-p.x,y-p.y)
        if d < distance && !blocks.contains(where:{ $0.contains(q) }) {
          best = q; distance = d
          if d == 0 { return best }
        }
      }
    }
    return best
  }

  private func placeChat(drop:CGPoint? = nil) {
    guard let gear, let pad = chatButton.superview else { return }
    let b = pad.bounds
    let area = b.inset(by:pad.safeAreaInsets).insetBy(dx:22,dy:22)
    guard area.width > 0, area.height > 0 else { return }
    let key = b.width > b.height ? "chat.landscape" : "chat.portrait"
    let defaults = UserDefaults.standard
    var target = CGPoint(x:gear.frame.midX,y:gear.frame.maxY+31)
    if let saved = defaults.array(forKey:key) as? [Double],saved.count == 2 {
      target = CGPoint(x:saved[0]*b.width,y:saved[1]*b.height)
    }
    var blocks = [gear.frame.insetBy(dx:-24,dy:-24)]
    for view in pad.subviews where view !== chatButton && !view.isHidden && view.alpha > 0.01 {
      if view === countLabel || (view !== gear && view.frame.width < b.width*0.8) {
        blocks.append(view.frame.insetBy(dx:-23,dy:-23))
      }
    }
    if !countLabel.isHidden {
      blocks.append(countLabel.convert(countLabel.bounds,to:pad).insetBy(dx:-21,dy:-21))
    }
    // DmGamepad draws the keys and sticks as paths, not individual UIViews.
    for group in pad.layer.sublayers ?? [] where !group.isHidden && group.opacity > 0.01 {
      for case let shape as CAShapeLayer in group.sublayers ?? [] where !shape.isHidden && shape.opacity > 0.01 {
        guard let path = shape.path else { continue }
        let rect = shape.convert(path.boundingBoxOfPath,to:pad.layer)
        if !rect.isEmpty && rect.width < b.width * 0.75 { blocks.append(rect.insetBy(dx:-23,dy:-23)) }
      }
    }
    let point = Self.freePoint(drop ?? target,in:area,avoiding:blocks)
    if drop != nil {
      defaults.set([Double(point.x/b.width),Double(point.y/b.height)],forKey:key)
      UIView.animate(withDuration:0.22,delay:0,options:[.beginFromCurrentState,.allowUserInteraction]) {
        self.chatButton.center = point
      }
    } else { chatButton.center = point }
  }

  @objc private func dragChat(_ gesture:UILongPressGestureRecognizer) {
    guard let pad = chatButton.superview else { return }
    let p = gesture.location(in:pad)
    switch gesture.state {
    case .began:
      fade?.cancel()
      chatButton.alpha = 1
      dragOffset = CGPoint(x:chatButton.center.x-p.x,y:chatButton.center.y-p.y)
      UISelectionFeedbackGenerator().selectionChanged()
    case .changed: chatButton.center = CGPoint(x:p.x+dragOffset.x,y:p.y+dragOffset.y)
    case .ended: placeChat(drop:chatButton.center); wakeChat()
    case .cancelled,.failed: placeChat(); wakeChat()
    default: break
    }
  }

  private func detachChat() {
    geometry = nil
    fade?.cancel()
    closeChat()
    chatButton.removeFromSuperview()
    toastHost?.willMove(toParent:nil)
    toastHost?.view.removeFromSuperview()
    toastHost?.removeFromParent()
    toastHost = nil
  }

  // The game blocks every remote controller while the root presents a modal.
  // Keep chat in the existing game view hierarchy, including during typing.
  private func showChat(members: Bool = false) {
    guard chatHost == nil, room.connected || room.invite != nil,
          let root = (gear?.window ?? lobby.window)?.rootViewController, root.presentedViewController == nil else { return }
    wakeChat()
    let panel = UIHostingController(rootView:RoomChat(room:room,showMembers:members) { [weak self] in
      self?.closeChat()
    })
    chatHost = panel
    root.addChild(panel)
    panel.view.backgroundColor = .clear
    panel.view.frame = root.view.bounds
    panel.view.autoresizingMask = [.flexibleWidth,.flexibleHeight]
    root.view.addSubview(panel.view)
    panel.didMove(toParent:root)
  }

  private func closeChat() {
    guard let panel = chatHost else { return }
    panel.view.endEditing(true)
    panel.willMove(toParent:nil)
    panel.view.removeFromSuperview()
    panel.removeFromParent()
    chatHost = nil
  }

  private func showManager() {
    managerRequested = true
    presentRequestedManager()
  }

  private func presentRequestedManager() {
    guard managerRequested, !gearMenuVisible, room.active,
          let window = gear?.window,
          window.windowScene.map({ $0.activationState == .foregroundActive }) ?? true,
          let root = window.rootViewController else { return }
    if let presented = root.presentedViewController {
      if presented === manager, presented.isBeingDismissed,
         presented.transitionCoordinator?.animate(alongsideTransition: nil, completion: { [weak self] _ in
           self?.presentRequestedManager()
         }) == true { return }
      managerRequested = false
      return
    }
    managerRequested = false
    let view = RoomPanel(resume: { [weak self] in self?.manager?.dismiss(animated:true) },
                         share: { [weak self] url in self?.share(url) }, room:room,
                         openMembers: { [weak self] in
                           self?.manager?.dismiss(animated:true) { [weak self] in
                             self?.showChat(members:true)
                           }
                         })
    let panel = UIHostingController(rootView:view)
    panel.modalPresentationStyle = .formSheet
    panel.preferredContentSize = CGSize(width:610,height:660)
    manager = panel
    root.present(panel,animated:true) { [weak panel] in
      guard let panel, let view = panel.viewIfLoaded else { return }
      NSLog("PhoneRoom: controller panel attached=%d scene=%ld bounds=%@",
            view.window != nil ? 1 : 0, view.window?.windowScene?.activationState.rawValue ?? -1,
            NSCoder.string(for: view.frame))
    }
  }

  private func section() -> UIMenu {
    let manage = UIAction(title:menuText("Controllers & Displays"), image: UIImage(systemName:"gamecontroller.fill")) { [weak self] _ in
      self?.showManager()
    }
    manage.subtitle = room.invite != nil || room.connected ? room.occupancy : "P1 – P8"
    var items: [UIMenuElement] = [manage]
    if !room.open && room.guests.count < SeatMap.maxGuests {
      let invite = UIAction(title:menuText("Invite a friend"),image:UIImage(systemName:"square.and.arrow.up")) { [weak self] _ in
        self?.room.prepareInvite()
      }
      invite.subtitle = room.status.isEmpty ? menuText("AirDrop or Messages · Auto network") : room.status
      items.append(invite)
    } else if room.open {
      var actions = [UIAction]()
      if let url = room.invite {
        actions.append(UIAction(title: menuText("Share again")) { [weak self] _ in self?.share(url) })
        if room.canRetryLAN {
          actions.append(UIAction(title: menuText("Switch to Wi-Fi only")) { [weak self] _ in
            guard self?.room.invite == url else { return }
            self?.room.retryLAN()
          })
        }
        actions.append(UIAction(title: menuText("Copy invitation link")) { [weak self] _ in
          guard self?.room.invite == url else { return }
          UIPasteboard.general.setItems([["public.utf8-plain-text":url.absoluteString]],
            options:[.localOnly:true])
        })
      }
      actions.append(UIAction(title:room.invite == nil ? menuText("Cancel") : menuText("Stop sharing"),attributes:.destructive) { [weak self] _ in self?.room.cancelInvite() })
      items.append(UIMenu(title:room.status,subtitle:room.guests.count >= SeatMap.maxGuests ? menuText("Room full") : menuText("Anyone with the link can join"),
                          image:UIImage(systemName:"person.2"),children:actions))
    }
    return UIMenu(title:"",identifier:Self.sectionID,options:.displayInline,children:items)
  }

  private func observe() {
    // Avoid rebuilding UIKit menus on gamepad packets.
    withObservationTracking {
      _ = (room.open, room.invite, room.connected, room.status, room.guests.count, room.participantCount, room.unread)
    } onChange: { [weak self] in
      Task { @MainActor in
        guard let self, Self.current === self else { return }
        self.observe()
        self.refresh()
      }
    }
  }

  private func refresh() {
    if room.waiting {
      if !room.open && room.guests.isEmpty { Self.stop(); return }
      lobby.setTitle("  " + room.occupancy,for:.normal)
      return
    }
    guard let gear else { return }
    gear.tintColor = room.connected ? .systemGreen : room.open ? .systemBlue : originalTint
    countLabel.isHidden = room.invite == nil && !room.connected
    countLabel.text = room.occupancy
    if room.connected && chatButton.superview == nil { attachChat(to:gear) }
    if !room.connected && chatButton.superview != nil { detachChat() }
    chatButton.setImage(UIImage(systemName:room.unread ? "message.badge.fill" : "message.fill"),for:.normal)
    chatButton.tintColor = room.unread ? .systemMint : .white
    if room.unread { wakeChat() }
    let status = room.status.isEmpty ? originalValue : room.status
    gear.accessibilityValue = countLabel.isHidden ? status :
      [status, room.occupancy].compactMap { $0 }.joined(separator: " · ")
    gear.contextMenuInteraction?.updateVisibleMenu { [weak self] visible in
      guard let self, let first = visible.children.first as? UIMenu,
            first.identifier == Self.sectionID else { return visible }
      return visible.replacingChildren([self.section()] + visible.children.dropFirst())
    }
    if room.guests.count > guestCount { dismissShare() }
    guestCount = room.guests.count
    if joined != room.connected {
      joined = room.connected
      if joined { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
    if lastURL != room.invite {
      lastURL = room.invite
      if let url = lastURL { share(url) } else { dismissShare() }
    }
    if room.open || room.status.isEmpty { announcedFailure = "" }
    if !room.open && !room.status.isEmpty && room.active && announcedFailure != room.status {
      announcedFailure = room.status
      UIAccessibility.post(notification: .announcement, argument: room.status)
      if !room.connected, let root = gear.window?.rootViewController, root.presentedViewController == nil {
        let notice = UIAlertController(title: menuText("Multiplayer"), message: room.status, preferredStyle: .alert)
        notice.addAction(UIAlertAction(title: menuText("OK"), style: .default))
        root.present(notice, animated: true)
      }
    }
  }

  private func share(_ url: URL) {
    guard room.invite == url else { return }
    pendingShare?.cancel()
    // UIKit may still be dismissing the gear menu when the invitation URL arrives.
    pendingShare = Task { [weak self] in
      for _ in 0..<40 {
        guard let self, Self.current === self, self.room.invite == url, !Task.isCancelled else { return }
        if self.presentShare(url) { return }
        do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
      }
    }
  }

  private func presentShare(_ url: URL) -> Bool {
    if let sheet, sheet.presentingViewController != nil && !sheet.isBeingDismissed { return true }
    guard let gear,
          let base = gear.window?.rootViewController else { return false }
    let root = manager ?? base
    guard root.presentedViewController == nil, root.view.window != nil else { return false }
    let panel = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    let anchor = manager?.view ?? gear
    panel.popoverPresentationController?.sourceView = anchor
    panel.popoverPresentationController?.sourceRect = anchor === gear ? gear.bounds :
      CGRect(x:anchor.bounds.midX,y:anchor.bounds.maxY-40,width:1,height:1)
    sheet = panel
    root.present(panel, animated: true) { [weak self] in
      if self?.room.invite != url { self?.dismissShare() }
    }
    return true
  }

  private func dismissShare() {
    pendingShare?.cancel()
    pendingShare = nil
    if let sheet, !sheet.isBeingPresented, !sheet.isBeingDismissed {
      sheet.dismiss(animated: false)
      self.sheet = nil
    }
  }

  @objc static func active(_ enabled: Bool) {
    current?.room.active = enabled
    if enabled { current?.presentRequestedManager() }
  }
  @objc static func background() {
    // Switching to a messaging app must not invalidate the pending invitation.
    // The host still needs to return to the foreground to serve it.
    if current?.room.invite == nil { current?.room.cancelInvite() }
  }
  @objc static func returnToLibrary() {
    guard let host = current, let window = host.gameWindow,
          host.room.connected || host.room.open else { stop(); return }
    host.room.enterLibrary()
    host.detach()
    host.gear = nil
    host.original = nil
    host.manager = nil
    let lobby = host.lobby
    lobby.setImage(UIImage(systemName:"person.2.fill"),for:.normal)
    lobby.backgroundColor = .secondarySystemBackground
    lobby.layer.cornerRadius = 20
    lobby.showsMenuAsPrimaryAction = true
    lobby.menu = UIMenu(children:[
      UIAction(title:menuText("Chat"),image:UIImage(systemName:"message")) { [weak host] _ in
        host?.showChat()
      },
      UIAction(title:menuText("End room"),attributes:.destructive) { [weak host] _ in
        if current === host { stop() }
      }
    ])
    lobby.translatesAutoresizingMaskIntoConstraints = false
    window.addSubview(lobby)
    NSLayoutConstraint.activate([
      lobby.trailingAnchor.constraint(equalTo:window.safeAreaLayoutGuide.trailingAnchor,constant:-10),
      lobby.bottomAnchor.constraint(equalTo:window.safeAreaLayoutGuide.bottomAnchor,constant:-8),
      lobby.widthAnchor.constraint(greaterThanOrEqualToConstant:104),
      lobby.heightAnchor.constraint(equalToConstant:44)
    ])
    host.refresh()
  }

  @objc static func stop() {
    guard let host = current else { return }
    current = nil
    host.room.close()
    host.detach()
  }

  private func detach() {
    search?.cancel()
    for observer in gearObservers { NotificationCenter.default.removeObserver(observer) }
    gearObservers.removeAll()
    dismissShare()
    detachChat()
    lobby.removeFromSuperview()
    countLabel.removeFromSuperview()
    gear?.menu = original
    gear?.tintColor = originalTint
    gear?.accessibilityValue = originalValue
  }
}
