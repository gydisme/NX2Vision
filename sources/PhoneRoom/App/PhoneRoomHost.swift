import Observation
import UIKit

private func menuText(_ english: String) -> String {
  NSLocalizedString(english, tableName: "RoomMenu", comment: "")
}

// Keep the game framework's own gear, hit testing, drag behavior and uncached
// settings menu. The shell owns just the first section and the share sheet.
@MainActor @objc(PhoneRoomHost) final class PhoneRoomHost: NSObject {
  private static var current: PhoneRoomHost?
  private static let sectionID = UIMenu.Identifier("NX2Apple.PhoneRoom")
  private let room = Room()
  private weak var gear: UIButton?
  private var original: UIMenu?
  private var originalTint: UIColor?
  private var originalValue: String?
  private weak var sheet: UIActivityViewController?
  private var pendingShare: Task<Void, Never>?
  private var lastURL: URL?
  private var joined = false
  private var search: Task<Void, Never>?

  @objc(installIn:) static func install(in window: UIWindow) {
    stop()
    guard let root = window.rootViewController, PhoneRoomReady(),
          let game = dm_shell_active_game_id() else { return }
    let host = PhoneRoomHost()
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
    original = menu
    originalTint = button.tintColor
    originalValue = button.accessibilityValue
    let first = UIDeferredMenuElement.uncached { [weak self] done in
      guard let self else { done([]); return }
      done([self.section()])
    }
    button.menu = menu.replacingChildren([first] + menu.children)
    observe()
  }

  private func section() -> UIMenu {
    let item: UIMenuElement
    if !room.open {
      let invite = UIAction(title: menuText("Invite via AirDrop"), image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
        self?.room.prepareInvite()
      }
      invite.subtitle = room.status.isEmpty ? menuText("Play together on the same Wi-Fi") : room.status
      item = invite
    } else if room.connected {
      item = connectedMenu()
    } else if let url = room.invite {
      item = waitingMenu(url)
    } else {
      item = UIMenu(title: room.status.isEmpty ? menuText("Preparing invitation…") : room.status,
                    subtitle: menuText("Local multiplayer"), image: UIImage(systemName: "hourglass"),
                    children: [closeAction()])
    }
    return UIMenu(title: "", identifier: Self.sectionID, options: .displayInline, children: [item])
  }

  private func closeAction() -> UIAction {
    let title = room.connected ? menuText("Disconnect P2") : menuText("Close room")
    return UIAction(title: title, image: UIImage(systemName: "xmark.circle"),
                    attributes: .destructive) { [weak self] _ in
      self?.room.close()
    }
  }

  private func waitingMenu(_ url: URL) -> UIMenu {
    let share = UIAction(title: menuText("Share again"), image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
      self?.share(url)
    }
    let copy = UIAction(title: menuText("Copy invitation link"), image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
      guard self?.room.invite == url else { return }
      UIPasteboard.general.setItems([["public.utf8-plain-text": url.absoluteString]],
        options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
    }
    return UIMenu(title: menuText("Waiting for P2"), subtitle: menuText("One use within 5 minutes"),
                  image: UIImage(systemName: "person.badge.clock"), children: [share, copy, closeAction()])
  }

  private func connectedMenu() -> UIMenu {
    let mode = room.quality ? menuText("High quality · 720p30") : menuText("Low latency · 540p60")
    let stream = UIAction(title: mode, image: UIImage(systemName: "rectangle.on.rectangle"),
                          attributes: .disabled) { _ in }
    stream.subtitle = menuText("Adjust in Safari on the guest’s phone (⋯)")
    let subtitle = room.route == 1 ? mode : room.status
    return UIMenu(title: menuText("P2 connected"), subtitle: subtitle,
                  image: UIImage(systemName: "person.2.fill"), children: [stream, closeAction()])
  }

  private func observe() {
    // Avoid rebuilding UIKit menus on gamepad packets.
    withObservationTracking {
      _ = (room.open, room.invite, room.connected, room.status, room.route, room.quality)
    } onChange: { [weak self] in
      Task { @MainActor in
        guard let self, Self.current === self else { return }
        self.observe()
        self.refresh()
      }
    }
  }

  private func refresh() {
    guard let gear else { return }
    gear.tintColor = room.connected ? .systemGreen : room.open ? .systemBlue : originalTint
    gear.accessibilityValue = room.status.isEmpty ? originalValue : room.status
    gear.contextMenuInteraction?.updateVisibleMenu { [weak self] visible in
      guard let self, let first = visible.children.first as? UIMenu,
            first.identifier == Self.sectionID else { return visible }
      return visible.replacingChildren([self.section()] + visible.children.dropFirst())
    }
    if joined != room.connected {
      joined = room.connected
      if joined { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
    if lastURL != room.invite {
      lastURL = room.invite
      if let url = lastURL { share(url) } else { dismissShare() }
    }
    if !room.open && !room.status.isEmpty && room.active {
      UIAccessibility.post(notification: .announcement, argument: room.status)
      if let root = gear.window?.rootViewController, root.presentedViewController == nil {
        let notice = UIAlertController(title: menuText("Local multiplayer"), message: room.status, preferredStyle: .alert)
        notice.addAction(UIAlertAction(title: menuText("OK"), style: .default))
        root.present(notice, animated: true)
      }
    }
  }

  private func share(_ url: URL) {
    guard room.invite == url else { return }
    pendingShare?.cancel()
    // UIKit may still be dismissing the gear menu when the LAN URL arrives.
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
          let root = gear.window?.rootViewController, root.presentedViewController == nil else { return false }
    let panel = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    panel.popoverPresentationController?.sourceView = gear
    panel.popoverPresentationController?.sourceRect = gear.bounds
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

  @objc static func active(_ enabled: Bool) { current?.room.active = enabled }
  @objc static func background() { current?.room.close() }
  @objc static func stop() {
    guard let host = current else { return }
    current = nil
    host.search?.cancel()
    host.room.close()
    host.dismissShare()
    host.gear?.menu = host.original
    host.gear?.tintColor = host.originalTint
    host.gear?.accessibilityValue = host.originalValue
  }
}
