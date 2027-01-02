import SwiftUI

struct RoomPanel: View {
  let resume: () -> Void
  let share: (URL) -> Void
  @Bindable var room: Room
  let openMembers: () -> Void
  @State private var selected: Int?
  @State private var target: Int?
  @State private var pairTarget: Int?
  private let colors: [Color] = [.blue, .orange, .teal, .purple, .pink, .indigo, .green, .brown]
  private var standby: String { roomText("Standby", vision: "待命") }
  private func device(_ id: Int) -> String {
    room.guests.first { $0.id == id }?.displayName ?? "Player \(id + 1)"
  }
  private func name(_ id: Int) -> String {
    if room.map.isVirtualHalf(id) { return room.map.style(id).label }
    if let physical = room.map.detected[id] { return "\(physical.label) · \(id)" }
    if let local = room.names[id] { return id == 0 ? local : "\(local) · \(id)" }
    return SeatMap.isTouch(id) ? roomText("Touch", vision: "觸控") :
      roomText("Gamepad", vision: "手把") + " \(id % 10)"
  }
  private func assign(_ id: Int, _ index: Int?) {
    withAnimation(.easeInOut(duration: 0.16)) {
      room.move(id, to: index)
      selected = nil
    }
  }
  private func drop(_ values: [String], at index: Int?) -> Bool {
    guard let id = draggedPad(values) else { return false }
    assign(id,index)
    return true
  }
  private func draggedPad(_ values: [String]) -> Int? {
    guard let value = values.first, value.hasPrefix("pad/"),
          let id = Int(value.dropFirst(4)), room.map.sources.contains(id) else { return nil }
    return id
  }
  @discardableResult private func pair(_ id: Int, with other: Int) -> Bool {
    withAnimation(.easeInOut(duration: 0.16)) {
      let paired = room.pair(id,with:other)
      if paired { selected = nil; pairTarget = nil }
      return paired
    }
  }
  private func seat(_ index: Int) -> some View {
    let id = room.map.seats[index]
    let color = colors[index]
    let partner = id.flatMap { room.map.partners[$0] }
    let key = id.flatMap { room.flashes[$0] } ?? partner.flatMap { room.flashes[$0] }
    let highlighted = target == index || (selected != nil && id == selected.map(room.map.primary))
    return Button {
      if let selected { assign(selected,index) } else { selected = id }
    } label: {
      VStack(spacing: 3) {
        Text("P\(index+1)").font(.headline.bold()).foregroundStyle(color)
        Text(id.map { device(SeatMap.device($0)) } ?? "＋").font(.caption.bold())
        Text(key ?? (partner == nil ? id.map(name) ?? "—" : "Joy-Con L + R")).font(.caption2)
      }.lineLimit(1).minimumScaleFactor(0.65).padding(.vertical,9)
        .frame(maxWidth: .infinity)
        .background(color.opacity(key != nil || highlighted ? 0.36 : 0.10), in: .rect(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius:15).stroke(color.opacity(highlighted ? 1 : 0.38),
          style: StrokeStyle(lineWidth: highlighted ? 2 : 1, dash: id == nil ? [4,3] : [])))
    }.buttonStyle(.plain)
      .draggable(id.map { "pad/\($0)" } ?? "")
      .dropDestination(for: String.self) { values, _ in drop(values, at:index) }
        isTargeted: { target = $0 ? index : nil }
  }

  private func row(_ id: Int) -> some View {
    let index = room.map.index(id)
    let key = room.flashes[id]
    let color: Color = index.map { colors[$0] } ?? .secondary
    let acceptsPair = room.map.sources.contains { room.map.canPair($0,with:id) }
    return Button {
      selected = selected == id ? nil : id
    } label: {
      HStack(spacing: 10) {
        Image(systemName: SeatMap.isTouch(id) ? "hand.tap" : "gamecontroller.fill").frame(width: 26)
        Text(name(id)).lineLimit(1).minimumScaleFactor(0.75)
        Spacer()
        if let key { Text(key).font(.headline.bold()).foregroundStyle(.green) }
        Text(index.map { "P\($0+1)" } ?? standby).font(.caption.bold()).foregroundStyle(color)
        Image(systemName:"line.3.horizontal").foregroundStyle(.secondary)
      }.padding(.horizontal,12).frame(minHeight:46).contentShape(Rectangle())
        .background((key != nil ? Color.green : color).opacity(key != nil || selected == id ? 0.22 : 0.06), in: .rect(cornerRadius:12))
        .overlay(RoundedRectangle(cornerRadius:12).stroke(selected == id || pairTarget == id ? Color.accentColor : .clear, lineWidth:2))
    }.buttonStyle(.plain).draggable("pad/\(id)")
      .dropDestination(for: String.self) { values, _ in
        guard let other = draggedPad(values) else { return false }
        return pair(other,with:id)
      } isTargeted: { over in
        if over && acceptsPair { pairTarget = id }
        else if pairTarget == id { pairTarget = nil }
      }
  }

  @ViewBuilder private func controls(_ id:Int) -> some View {
    let first = room.map.primary(id)
    let paired = room.map.partners[first] != nil
    let label = paired ? (first == id ? "Joy-Con L" : "Joy-Con R") : room.map.style(id).label
    let candidates = room.map.sources.filter { room.map.canPair($0,with:id) }.sorted()
    let system = room.map.isSystemPair(id)
    let touch = SeatMap.isTouch(id)
    let virtual = room.map.isVirtualHalf(id)
    let recenter = SeatMap.device(id) == 0 && room.map.index(id) != nil && !virtual && !room.missingGyro.contains(id)
    let single = room.map.canChangeGrip(id)
    let hasMenu = single || paired || system || touch || recenter || !candidates.isEmpty

    if hasMenu {
      Menu {
        if paired || system {
          let splitTitle = system ? roomText("Split buttons and sticks", vision:"拆分按鍵與搖桿") :
            roomText("Separate Joy-Con", vision:"拆分左右手把")
          Button(splitTitle) {
            withAnimation(.easeInOut(duration: 0.16)) {
              room.separate(id)
              selected = nil
            }
          }
        }
        if !candidates.isEmpty {
          Menu(roomText("Pair Joy-Con", vision:"配對 Joy-Con")) {
            ForEach(candidates,id:\.self) { other in
              Button(name(other)) { pair(other,with:id) }
            }
          }
        }
        if touch {
          Section {
            ForEach(PadStyle.allCases,id:\.rawValue) { style in
              Button { room.style(id,style) } label: {
                if room.map.style(id) == style { Label(style.label,systemImage:"checkmark") }
                else { Text(style.label) }
              }
            }
          }
        }
        if single {
          Picker(roomText("Grip", vision:"握法"), selection: Binding(
            get: { room.map.isUpright(id) },
            set: { room.setUpright($0, for:id) }
          )) {
            Text(roomText("Horizontal", vision:"橫握")).tag(false)
            Text(roomText("Vertical", vision:"直握")).tag(true)
          }.pickerStyle(.inline)
        }
        if recenter {
          Button { room.recenter(id) } label: {
            Label(roomText("Recenter motion",vision:"重新校正體感"),systemImage:"scope")
          }
        }
      } label: { styleLabel(label, id:id, menu:true) }
    } else {
      styleLabel(label,id:id,menu:false)
    }
  }

  private func styleLabel(_ label: String, id: Int, menu: Bool) -> some View {
    VStack(alignment: .trailing, spacing: 2) {
      HStack(spacing:4) {
        if room.motion.contains(id) && !room.map.isVirtualHalf(id) {
          Image(systemName:"waveform").foregroundStyle(.green)
            .accessibilityLabel(roomText("Motion detected", vision:"已偵測到體感"))
        }
        Text(label).lineLimit(1).minimumScaleFactor(0.7)
        if menu { Image(systemName:"chevron.down").imageScale(.small) }
      }.font(.caption.bold())
      if room.map.canChangeGrip(id) {
        Text(room.map.isUpright(id) ? roomText("Vertical", vision:"直握") : roomText("Horizontal", vision:"橫握"))
          .font(.caption2).foregroundStyle(.secondary)
      }
      if room.railSources.contains(id) && (room.map.isUpright(id) || room.map.style(id) == .dual) {
        Text(room.map.detected[id] == .right ? "SL → R · SR → ZR" : "SL → L · SR → ZL")
          .font(.caption2).foregroundStyle(.secondary)
      }
      if room.map.isSystemPair(id) {
        Text(roomText("System pair",vision:"系統已合併"))
          .font(.caption2).foregroundStyle(.secondary)
      }
      if room.map.isVirtualHalf(id) {
        Text(roomText("Buttons and sticks only",vision:"僅按鍵與搖桿"))
          .font(.caption2).foregroundStyle(.secondary)
      } else if room.missingGyro.contains(id) {
        Text(roomText("No gyroscope reported",vision:"系統未回報陀螺儀"))
          .font(.caption2).foregroundStyle(.secondary)
      }
    }.frame(minWidth:68,minHeight:44)
  }

  private func streamLabel(_ mode: StreamMode) -> Text {
    mode == .controller
      ? Text(roomText("Controller only", vision: "純手把"))
      : Text(verbatim: "\(mode.height)p")
  }

  private func group(_ guest: Guest?) -> some View {
    let number = guest?.id ?? 0
    return VStack(alignment: .leading, spacing: 6) {
      HStack {
        Label(device(number), systemImage: number == 0 ? "display" : "person.fill").font(.headline).lineLimit(1)
        Spacer()
        if let guest {
          Picker("", selection: Binding(get: { room.effectiveMode(guest) },
            set: { room.mode($0.rawValue, for:guest) })) {
            ForEach(StreamMode.allCases, id: \.self) { mode in
              streamLabel(mode).tag(mode)
            }
          }.labelsHidden().pickerStyle(.menu).disabled(room.globalMode != nil)
          Menu {
            Button(roomText("Disconnect", vision: "中斷連線"), role:.destructive) { room.disconnect(guest) }
          } label: { Image(systemName:"ellipsis.circle").frame(minWidth: 36,minHeight: 40) }
        }
      }
      if let guest, guest.pathReport > 0 {
        let path = guest.pathReport >= 65536 ? "LAN" : "P2P"
        let rtt = guest.pathReport & 65535
        Text(verbatim: rtt == 65535 ? path : "\(path) · \(rtt) ms")
          .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
      }
      ForEach(room.map.sources.filter { SeatMap.device($0) == number }.sorted(),id:\.self) { id in
        HStack(spacing:8) { row(id); controls(id) }
      }
    }
  }

  var body: some View {
    VStack(spacing:7) {
      HStack {
        Text(roomText("Controllers & Displays", vision: "手把與畫面")).font(.headline)
        Spacer()
        if room.connected || room.invite != nil {
          Button(action:openMembers) {
            Label(room.occupancy, systemImage:room.unread ? "message.badge.fill" : "person.2.fill")
          }
        }
        Button(roomText("Done", vision:"回到遊戲"),action:resume).fontWeight(.semibold)
      }
      HStack {
        Label(roomText("Global mode", vision: "全域模式"),
              systemImage: room.globalMode == nil ? "display.2" : "lock.fill")
        Spacer()
        Picker("", selection: Binding<StreamMode?>(get: { room.globalMode }, set: { room.globalMode = $0 })) {
          Text(roomText("Unrestricted", vision: "不限")).tag(nil as StreamMode?)
          ForEach(StreamMode.allCases, id: \.self) { mode in
            streamLabel(mode).tag(Optional(mode))
          }
        }.labelsHidden().pickerStyle(.menu)
        Divider().frame(height:18)
        Picker(selection:$room.streamRate) {
          ForEach(StreamRate.allCases,id:\.self) { rate in
            Text(verbatim:"\(rate.rawValue) fps").tag(rate)
          }
        } label: {
          Text(roomText("Stream frame rate",vision:"串流幀率"))
        }.labelsHidden().pickerStyle(.menu)
      }.font(.subheadline)
      LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:4),spacing:6) {
        ForEach(0..<SeatMap.capacity,id:\.self) { seat($0) }
      }
      HStack {
        Text(roomText("Press a button to identify. Drag or tap to assign.", vision:"按鍵辨識手把。拖曳或點選手把再選座位。"))
          .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        Spacer()
        Button(standby) { if let selected { assign(selected,nil) } }
          .buttonStyle(.bordered).controlSize(.small)
          .dropDestination(for:String.self) { values,_ in _ = drop(values,at:nil) }
      }
      ScrollView {
        VStack(alignment:.leading, spacing:14) {
          group(nil)
          if !room.map.detected.isEmpty {
            Text(roomText("Drag one Joy-Con onto the other to pair them.", vision:"把一支 Joy-Con 拖到另一支上即可配對。"))
              .font(.caption).foregroundStyle(.secondary)
          }
          ForEach(room.guests) { group($0) }
          if !room.status.isEmpty { Text(room.status).font(.callout) }
          if room.invite != nil {
            Text(room.guests.count >= SeatMap.maxGuests
              ? roomText("Room full", vision:"房間已滿")
              : roomText("Anyone with the link can join", vision:"持有連結的人都能加入"))
              .font(.caption).foregroundStyle(.secondary)
          }
          if !room.unsupported.isEmpty {
            Text(roomText("Waiting for multiplayer mode", vision:"等待遊戲啟用多人模式") + " · " + room.unsupported.sorted().map { "P\($0+1)" }.joined(separator:", ")).font(.caption)
          }
        }.padding(.bottom,8)
      }
      HStack {
        if let url = room.invite {
          if room.canRetryLAN {
            Button(roomText("Switch to Wi-Fi only", vision:"改用區網")) { room.retryLAN() }
          }
          Button(roomText("Share again", vision:"再次分享")) { share(url) }
          Button(roomText("Copy invitation link", vision:"複製連結")) {
            UIPasteboard.general.setItems([["public.utf8-plain-text":url.absoluteString]],
              options:[.localOnly:true])
          }
        } else if !room.open {
          Button { room.prepareInvite() } label: {
            Label(roomText("Invite a friend", vision:"AirDrop 邀請"),systemImage:"square.and.arrow.up")
          }.buttonStyle(.borderedProminent).disabled(room.guests.count >= SeatMap.maxGuests)
          Spacer()
        }
        if room.open {
          Button(room.invite == nil ? roomText("Cancel", vision:"取消") : roomText("Stop sharing", vision:"停止分享"),role:.destructive) { room.cancelInvite() }
        }
      }.font(.callout)
    }.padding(12)
      .onAppear { room.editing = true; room.start() }
      .onDisappear { room.editing = false }
      .onChange(of: room.map.sources) { if let selected, !room.map.sources.contains(selected) { self.selected = nil } }
      #if os(visionOS)
      .frame(maxWidth:690,maxHeight:680).glassBackgroundEffect()
      #endif
  }
}

struct RoomToasts: View {
  let room: Room
  var body: some View {
    VStack(alignment:.leading,spacing:4) {
      ForEach(room.chat.suffix(3)) { line in
        RoomToast(line:line)
      }
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}

private extension RoomLine {
  var authorColor: Color {
    guard let rgb = authorRGB else { return .secondary }
    return Color(red:Double(rgb >> 16) / 255, green:Double((rgb >> 8) & 255) / 255,
                 blue:Double(rgb & 255) / 255)
  }
}

private struct RoomToast: View {
  let line: RoomLine
  @State private var visible = false
  var body: some View {
    Text("\(Text(verbatim:line.author).foregroundColor(line.authorColor).bold())  \(line.text)")
      .font(.subheadline.weight(.medium)).foregroundStyle(.white)
      .lineLimit(2).padding(.vertical,4).padding(.horizontal,10)
      .background(.black.opacity(0.60), in:.rect(cornerRadius:12))
      .opacity(visible ? 1 : 0)
      .task {
        let remaining = line.time + 4 - ProcessInfo.processInfo.systemUptime
        guard remaining > 0 else { return }
        visible = true
        do { try await Task.sleep(for:.seconds(remaining)) } catch { return }
        withAnimation(.easeOut(duration:0.6)) { visible = false }
      }
  }
}

struct RoomChat: View {
  let room: Room
  @State var showMembers = false
  let close: () -> Void
  @State private var draft = ""
  @FocusState private var typing: Bool

  private func send() {
    guard room.connected, !draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
          draft.utf16.count <= 160 else { return }
    room.say(draft)
    draft = ""
    typing = true
  }

  var body: some View {
    ZStack {
      Color.black.opacity(0.25).ignoresSafeArea().onTapGesture(perform:close)
      content
        .frame(maxWidth:510,maxHeight:520)
        .background(.regularMaterial,in:.rect(cornerRadius:20))
        .environment(\.colorScheme,.dark)
    }
    .accessibilityAction(.escape,close)
    .onAppear { room.chatVisible = true; typing = !showMembers }
    .onDisappear { room.chatVisible = false }
  }

  private var content: some View {
    VStack(spacing:12) {
      HStack {
        Text(roomText("Chat",vision:"聊天室")).font(.headline)
        Spacer()
        Button {
          showMembers.toggle()
          typing = !showMembers
        } label: {
          Label(room.occupancy,systemImage:"person.2.fill").monospacedDigit()
        }.accessibilityLabel(roomText("Members",vision:"成員"))
        Button(roomText("Done",vision:"完成"),action:close)
      }
      if showMembers {
        ScrollView {
          ForEach(room.members) { member in
            HStack {
              Image(systemName:member.id == 0 ? "person.crop.circle.fill" : "person")
              Text(verbatim:member.name).lineLimit(1)
              Spacer()
              Text(member.seats.isEmpty ? roomText("Watching",vision:"旁觀") : member.position)
                .font(.caption.bold()).foregroundStyle(.secondary)
            }.padding(.vertical,6)
          }
        }
      } else {
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(alignment:.leading,spacing:9) {
              ForEach(room.chat) { line in
                HStack(alignment:.firstTextBaseline,spacing:8) {
                  Text(verbatim:line.author).font(.subheadline.bold()).foregroundStyle(line.authorColor).lineLimit(1)
                  Text(verbatim:line.text).fixedSize(horizontal:false,vertical:true)
                }.id(line.id)
              }
            }.frame(maxWidth:.infinity,alignment:.leading)
          }.onChange(of:room.chat.last?.id,initial:true) {
            if let id = room.chat.last?.id { proxy.scrollTo(id,anchor:.bottom) }
          }
        }
      }
      HStack {
        TextField(roomText("Message",vision:"輸入訊息"),text:$draft)
          .textFieldStyle(.roundedBorder).focused($typing).submitLabel(.send).onSubmit(send)
          .onChange(of:typing) { if typing { showMembers = false } }
        if draft.utf16.count > 140 { Text("\(draft.utf16.count)/160").font(.caption) }
        Button(action:send) { Image(systemName:"arrow.up.circle.fill").font(.title2) }
          .accessibilityLabel(roomText("Send",vision:"傳送"))
          .disabled(draft.utf16.count > 160 || draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
      }.disabled(!room.connected)
    }.padding()
  }
}
