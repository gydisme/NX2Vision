import SwiftUI

struct RoomPanel: View {
  let resume: () -> Void
  let share: (URL) -> Void
  @Bindable var room: Room
  @State private var selected: Int?
  @State private var target: Int?
  @State private var pairTarget: Int?
  private let colors: [Color] = [.blue, .orange, .teal, .purple, .pink, .indigo, .green, .brown]
  private var standby: String { roomText("Standby", vision: "待命") }
  private func device(_ id: Int) -> String {
    if id == 0 {
      #if os(visionOS)
      return "Vision Pro"
      #else
      return UIDevice.current.model
      #endif
    }
    return "Safari " + ["","A","B","C","D","E","F","G"][id]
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

  private func group(_ guest: Guest?) -> some View {
    let number = guest?.id ?? 0
    return VStack(alignment: .leading, spacing: 6) {
      HStack {
        Label(device(number), systemImage: number == 0 ? "display" : "iphone").font(.headline)
        Spacer()
        if let guest {
          Picker("",selection: Binding(get: { guest.mode },set: { room.mode($0, for:guest) })) {
            Text(roomText("Low latency · 540p60", vision: "低延遲 · 540p60")).tag(0)
            Text(roomText("High quality · 720p30", vision: "高畫質 · 720p30")).tag(1)
            Text(roomText("Controller only", vision: room.mirror ? "看電視 · 純手把" : "看主機 · 純手把")).tag(2)
          }.labelsHidden().pickerStyle(.menu)
          Menu {
            Button(roomText("Disconnect", vision: "中斷連線"), role:.destructive) { room.disconnect(guest) }
          } label: { Image(systemName:"ellipsis.circle").frame(minWidth: 36,minHeight: 40) }
        }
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
        Button(roomText("Done", vision:"回到遊戲"),action:resume).fontWeight(.semibold)
      }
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
          if !room.unsupported.isEmpty {
            Text(roomText("Waiting for multiplayer mode", vision:"等待遊戲啟用多人模式") + " · " + room.unsupported.sorted().map { "P\($0+1)" }.joined(separator:", ")).font(.caption)
          }
        }.padding(.bottom,8)
      }
      HStack {
        if let url = room.invite {
          Button(roomText("Share again", vision:"再次分享")) { share(url) }
          Button(roomText("Copy invitation link", vision:"複製連結")) {
            UIPasteboard.general.setItems([["public.utf8-plain-text":url.absoluteString]],
              options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(300)])
          }
        } else if !room.open {
          Button { room.prepareInvite() } label: {
            Label(roomText("Invite via AirDrop", vision:"AirDrop 邀請"),systemImage:"airdrop")
          }.buttonStyle(.borderedProminent).disabled(room.guests.count >= SeatMap.maxGuests)
          Spacer()
          Text("\(room.guests.count) / \(SeatMap.maxGuests)").font(.subheadline.monospacedDigit())
        }
        if room.open {
          Button(roomText("Cancel", vision:"取消"),role:.destructive) { room.cancelInvite() }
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
