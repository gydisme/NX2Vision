import AVFAudio
import Combine
import GameController
import SwiftUI
import UniformTypeIdentifiers

@main
struct VisionShell: App {
  var body: some Scene {
    WindowGroup { Player() }
      .windowStyle(.plain)
      .defaultSize(width: 1440, height: 810)
      .windowResizability(.contentMinSize)
      .defaultLaunchBehavior(.presented)
  }
}

struct Player: View {
  @State private var controller = GameHasController(nil)
  @State private var primary: Int32 = -1
  private var p1Label: String {
    if let source = room.map.seats[0], source >= 10 { return "P1 · Safari" }
    if !room.map.sources.isEmpty && room.map.seats[0] == nil { return "P1 · 空位" }
    guard primary >= 0 else { return "P1 請連接實體手把" }
    let pressed = Key.allCases.filter { UInt64(primary) & $0.mask != 0 }.map(\.label)
    return pressed.isEmpty ? "P1 已連線" : "P1 · " + pressed.joined(separator: " ")
  }
  @Environment(\.scenePhase) private var phase
  @State private var games = Game.catalogue()
  @State private var picker = false
  @State private var chosen: Game?
  @State private var selectedURL: URL?
  @State private var screen: UIViewController?
  @State private var confirmExit = false
  @State private var busy = false
  @State private var soundMessage: String?
  @State private var soundRetry: Task<Void, Never>?
  @State private var room = Room()
  private func recoverAudio(manual: Bool) {
    soundRetry?.cancel()
    soundMessage = nil
    guard screen != nil && phase == .active else { return }
    soundRetry = Task { @MainActor in
      if manual {
        let result = GameSound(1)
        soundMessage = result > 0 ? "已重啟輸出" : "音訊暫不可用"
      }
      for delay in [1, 2] {
        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        guard screen != nil && phase == .active else { break }
        let result = GameSound(0)
        if result > 0 { soundMessage = nil }
        if result >= 0 { break }
      }
      soundMessage = nil
    }
  }
  @State private var roomPanel = false
  @State private var showChat = false
  @State private var showMembers = false
  private func openChat(members: Bool = false) {
    resumeGame()
    showMembers = members
    showChat = true
  }
  @State private var sharing: SharedInvite?
  private func resumeGame() {
    sharing = nil
    roomPanel = false
  }
  private func showRoom() {
    roomPanel = true
    room.start()
  }
  @State private var focusLevel = 0
  @State private var error: String?

  private func play(_ game: Game, at url: URL) {
    busy = true
    let scoped = url.startAccessingSecurityScopedResource()
    Task {
      let valid = await Task.detached { game.matches(url) }.value
      busy = false
      guard valid else {
        if scoped { url.stopAccessingSecurityScopedResource() }
        error = "映像與 \(game.name) \(game.version) 不符，請選擇配對的 .img 檔。"
        return
      }
      do {
        screen = try game.load(url) {
          room.enterLibrary()
          showChat = false
          roomPanel = false
          sharing = nil
          soundRetry?.cancel()
          soundMessage = nil
          primary = -1
          screen = nil
          controller = GameHasController(nil)
          focusLevel = 0
          if let scopedURL = selectedURL { scopedURL.stopAccessingSecurityScopedResource() }
          selectedURL = nil
        }
        room.resumeGame()
        selectedURL = scoped ? url : nil
        updateFocus()
      } catch let failure {
        if scoped { url.stopAccessingSecurityScopedResource() }
        error = failure.localizedDescription
      }
    }
  }
  private func updateFocus() {
    let level =
      phase == .background
      ? 2 : (phase != .active || confirmExit || error != nil ? 1 : 0)
    room.active = level == 0 && !roomPanel && !picker
    guard screen != nil else { return }
    pollPhysical()
    while focusLevel < level {
      GameFocus(Int32(focusLevel))
      focusLevel += 1
    }
    while focusLevel > level {
      GameFocus(Int32(4 - focusLevel))
      focusLevel -= 1
    }
  }
  private func pollPhysical() {
    let active = phase == .active && !picker && !roomPanel && !confirmExit && error == nil
    let current = GamePhysical(active ? 1 : 0)
    if primary != current { primary = current }
  }

  private var library: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack {
        Text("NX2Apple").font(.largeTitle.bold())
        if room.waiting {
          Spacer()
          Button("聊天室 · " + room.occupancy) { openChat() }
          Button("結束房間",role:.destructive) { room.close() }
        }
      }
      Label(
        controller ? "P1 實體手把已連線" : "請將實體手把連接到 Vision Pro 以操作 P1",
        systemImage: "gamecontroller.fill"
      )
      .foregroundStyle(controller ? Color.mint : Color.primary)
      ScrollView {
        ForEach(games) { game in
          HStack(spacing: 18) {
            if let icon = UIImage(contentsOfFile: game.framework.appending(path: "icon.png").path) {
              Image(uiImage: icon).resizable().scaledToFit().frame(width: 94, height: 94)
                .clipShape(RoundedRectangle(cornerRadius: 20))
            }
            VStack(alignment: .leading, spacing: 5) {
              Text(game.name).font(.title2.bold())
              Text(game.version).foregroundStyle(.secondary)
            }
            Spacer()
            if FileManager.default.fileExists(atPath: game.image.path) {
              Button("開始遊戲") { play(game, at: game.image) }.tint(.mint)
            }
            Button("選取 .img 遊玩") {
              chosen = game
              picker = true
            }
          }.padding(18).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 30))
        }
        if games.isEmpty { Text("未內嵌遊戲框架。") }
      }
      if busy { ProgressView("核對遊戲映像…") }
      Text("拖曳視窗下方橫條調整距離，拖曳下角調整大小。遊戲中可從電視上方管理八個座位與邀請朋友。")
        .foregroundStyle(.secondary)
    }.padding(40).disabled(busy)
  }

  private var televisionTools: some View {
    HStack(spacing: 16) {
      Label(p1Label, systemImage: "gamecontroller.fill")
        .foregroundStyle(primary < 0 ? Color.orange : Color.mint)
        .lineLimit(1).padding(.leading, 14)
      Button {
        showChat = false
        if roomPanel { resumeGame() } else { showRoom() }
      } label: {
        Label(room.badge, systemImage: "gearshape.fill")
      }.tint(room.connected ? .mint : nil)
      if room.connected {
        Button { openChat() } label: {
          Label("聊天室",systemImage:room.unread ? "message.badge.fill" : "message.fill")
        }
      }
      Button {
        recoverAudio(manual: true)
      } label: {
        Label(soundMessage ?? "恢復聲音", systemImage: "speaker.wave.2.fill")
      }.disabled(roomPanel || soundMessage != nil)
      Button("離開遊戲", role: .destructive) { confirmExit = true }
        .disabled(roomPanel)
    }.padding(8).glassBackgroundEffect(in: Capsule()).padding(.bottom, 12)
  }

  private var surface: some View {
    Group {
      if let screen {
        GameScreen(game: screen)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(.black)
          .overlay(alignment: .top) { RoomToasts(room:room).padding(.top,18).allowsHitTesting(false) }
          .clipShape(RoundedRectangle(cornerRadius: 18))
          .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.16)))
          .ornament(attachmentAnchor: .scene(.top), contentAlignment: .bottom) { televisionTools }
          .handlesGameControllerEvents(matching: .gamepad)
          .onReceive(Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()) { _ in
            if phase == .active { pollPhysical() }
          }
      } else {
        library.glassBackgroundEffect()
      }
    }.frame(minWidth: 960, minHeight: screen == nil ? 560 : 540)
      .background(WindowSizing(playing: screen != nil))
      .overlay {
        if showChat && (screen != nil || room.waiting) {
          RoomChat(room:room,showMembers:showMembers) { showChat = false }
        } else if roomPanel && screen != nil {
          RoomPanel(resume: resumeGame, share: { sharing = SharedInvite(url: $0) }, room: room,
                    openMembers: { openChat(members:true) })
        }
      }
      .onChange(of: room.invite) {
        if let url = room.invite, roomPanel {
          sharing = SharedInvite(url: url)
        } else if room.invite == nil {
          sharing = nil
        }
      }
      .onChange(of: room.guests.count) { previous, current in
        if current > previous { sharing = nil }
      }
      .sheet(item: $sharing) { item in
        RoomShare(url: item.url) {
          if sharing?.id == item.id { sharing = nil }
        }
      }
      .fileImporter(isPresented: $picker, allowedContentTypes: [.data]) { result in
        do { if let game = chosen { play(game, at: try result.get()) } } catch let failure {
          error = failure.localizedDescription
        }
      }
      .confirmationDialog("離開遊戲？未儲存的進度將會遺失。", isPresented: $confirmExit, titleVisibility: .visible)
    {
      Button("回到遊戲庫", role: .destructive) {
        GameFocus(4)
      }
    }
      .alert(
        "NX2Apple", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })
      ) {
        Button("好") { error = nil }
      } message: {
        Text(error ?? "")
      }
  }
  var body: some View {
    surface.onAppear {
      controller = GameHasController(nil)
      updateFocus()
    }
    .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in
      controller = GameHasController(nil)
    }
    .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { note in
      controller = GameHasController(note.object as? GCController)
    }
    .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) {
      note in
      if let kind = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
        kind == AVAudioSession.InterruptionType.ended.rawValue
      {
        recoverAudio(manual: false)
      }
    }
    .onChange(of: phase) {
      if phase == .active {
        controller = GameHasController(nil)
        recoverAudio(manual: false)
      }
      updateFocus()
    }
    .onChange(of: confirmExit) { updateFocus() }
    .onChange(of: picker) { updateFocus() }
    .onChange(of: roomPanel) { updateFocus() }
    .onChange(of: error) { updateFocus() }
    .onDisappear { room.close() }
  }
}

// Let the system handle distance, repositioning and corner drags, so moving
// the TV never requires a new Metal surface or a second copy of the game.
struct WindowSizing: UIViewRepresentable {
  let playing: Bool
  final class SizingView: UIView {
    var playing = false
    override func didMoveToWindow() {
      super.didMoveToWindow()
      apply()
    }
    func apply() {
      guard let scene = window?.windowScene else { return }
      let width = max(960, scene.effectiveGeometry.coordinateSpace.bounds.width)
      let size = playing ? CGSize(width: width, height: width * 9 / 16) : nil
      scene.requestGeometryUpdate(
        UIWindowScene.GeometryPreferences.Vision(
          size: size, resizingRestrictions: playing ? .uniform : .freeform))
    }
  }
  func makeUIView(context: Context) -> SizingView {
    let view = SizingView()
    view.isUserInteractionEnabled = false
    view.playing = playing
    return view
  }
  func updateUIView(_ view: SizingView, context: Context) {
    if view.playing != playing {
      view.playing = playing
      view.apply()
    }
  }
}
