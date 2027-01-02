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
  private let room = Room()
  private weak var gear: UIButton?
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
                         share: { [weak self] url in self?.share(url) }, room:room)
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
    manage.subtitle = room.connected ? "Safari · \(room.guests.count) / \(SeatMap.maxGuests)" : "P1 – P8"
    var items: [UIMenuElement] = [manage]
    if !room.open && room.guests.count < SeatMap.maxGuests {
      let invite = UIAction(title:menuText("Invite via AirDrop"),image:UIImage(systemName:"square.and.arrow.up")) { [weak self] _ in
        self?.room.prepareInvite()
      }
      invite.subtitle = room.status.isEmpty ? menuText("Play together on the same Wi-Fi") : room.status
      items.append(invite)
    } else if room.open {
      var actions = [UIAction]()
      if let url = room.invite {
        actions.append(UIAction(title: menuText("Share again")) { [weak self] _ in self?.share(url) })
        actions.append(UIAction(title: menuText("Copy invitation link")) { [weak self] _ in
          guard self?.room.invite == url else { return }
          UIPasteboard.general.setItems([["public.utf8-plain-text":url.absoluteString]],
            options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(300)])
        })
      }
      actions.append(UIAction(title:menuText("Cancel"),attributes:.destructive) { [weak self] _ in self?.room.cancelInvite() })
      items.append(UIMenu(title:room.status,subtitle:menuText("One use within 5 minutes"),
                          image:UIImage(systemName:"person.badge.clock"),children:actions))
    }
    return UIMenu(title:"",identifier:Self.sectionID,options:.displayInline,children:items)
  }

  private func observe() {
    // Avoid rebuilding UIKit menus on gamepad packets.
    withObservationTracking {
      _ = (room.open, room.invite, room.connected, room.status, room.guests.count)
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
  @objc static func background() { current?.room.cancelInvite() }
  @objc static func stop() {
    guard let host = current else { return }
    current = nil
    host.search?.cancel()
    for observer in host.gearObservers { NotificationCenter.default.removeObserver(observer) }
    host.room.close()
    host.dismissShare()
    host.gear?.menu = host.original
    host.gear?.tintColor = host.originalTint
    host.gear?.accessibilityValue = host.originalValue
  }
}
