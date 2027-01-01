import SwiftUI

struct RoomPanel: View {
  let resume: () -> Void
  let share: (URL) -> Void
  @Bindable var room: Room
  @State private var selected: Int?
  @State private var target: Int?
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
    if let local = room.names[id] { return id == 0 ? local : "\(local) · \(id)" }
    return id % 10 == 0 ? roomText("Touch", vision: "觸控") :
      roomText("Gamepad", vision: "手把") + " \(id % 10)"
  }
  private func assign(_ id: Int, _ index: Int?) {
    withAnimation(.easeInOut(duration: 0.16)) {
      room.move(id, to: index)
      selected = nil
    }
  }
  private func drop(_ values: [String], at index: Int?) -> Bool {
    guard let value = values.first, value.hasPrefix("pad/"),
          let id = Int(value.dropFirst(4)), room.map.sources.contains(id) else { return false }
    assign(id,index)
    return true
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
        Text(id.map { device($0/10) } ?? "＋").font(.caption.bold())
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
    return Button {
      selected = selected == id ? nil : id
    } label: {
      HStack(spacing: 10) {
        Image(systemName: id % 10 == 0 ? "hand.tap" : "gamecontroller.fill").frame(width: 26)
        Text(name(id)).lineLimit(1).minimumScaleFactor(0.75)
        Spacer()
        if let key { Text(key).font(.headline.bold()).foregroundStyle(.green) }
        Text(index.map { "P\($0+1)" } ?? standby).font(.caption.bold()).foregroundStyle(color)
        Image(systemName:"line.3.horizontal").foregroundStyle(.secondary)
      }.padding(.horizontal,12).frame(minHeight:46).contentShape(Rectangle())
        .background((key != nil ? Color.green : color).opacity(key != nil || selected == id ? 0.22 : 0.06), in: .rect(cornerRadius:12))
        .overlay(RoundedRectangle(cornerRadius:12).stroke(selected == id ? Color.accentColor : .clear, lineWidth:2))
    }.buttonStyle(.plain).draggable("pad/\(id)")
  }

  private func controls(_ id:Int) -> some View {
    let first = room.map.primary(id)
    let paired = room.map.partners[first] != nil
    let label = paired ? (first == id ? "Joy-Con L" : "Joy-Con R") : room.map.style(id).label
    let candidates = room.map.sources.filter {
      $0 != id && $0 % 10 != 0 && room.map.primary($0) == $0 && room.map.partners[$0] == nil
    }.sorted()
    return Menu {
      if paired {
        Button(roomText("Separate Joy-Con", vision:"拆分左右手把")) {
          room.style(first,.left)
          selected = nil
        }
      } else {
        Section {
          ForEach(PadStyle.allCases,id:\.rawValue) { style in
            Button { room.style(id,style) } label: {
              if room.map.style(id) == style { Label(style.label,systemImage:"checkmark") }
              else { Text(style.label) }
            }
          }
        }
        if id % 10 != 0 && !candidates.isEmpty {
          Menu(roomText("Pair with right Joy-Con", vision:"搭配右手把")) {
            ForEach(candidates,id:\.self) { right in
              Button(device(right/10)+" · "+name(right)) {
                room.pair(id,right)
                selected = nil
              }
            }
          }
        }
      }
      if (1...8).contains(id), room.map.index(id) != nil {
        Button { room.recenter(id) } label: {
          Label(roomText("Recenter motion",vision:"重新校正體感"),systemImage:"scope")
        }
      }
    } label: {
      HStack(spacing:4) {
        if room.motion.contains(id) {
          Image(systemName:"waveform").foregroundStyle(.green)
            .accessibilityLabel(roomText("Motion detected", vision:"已偵測到體感"))
        }
        Text(label).lineLimit(1).minimumScaleFactor(0.7)
        Image(systemName:"chevron.down").imageScale(.small)
      }.font(.caption.bold()).frame(minWidth:68,minHeight:44)
    }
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
        } else {
          Picker("",selection:$room.mirror) {
            Text(roomText("This device", vision: "空間螢幕")).tag(false)
            Text(roomText("Mirror to TV", vision: "鏡像 · 電視")).tag(true)
          }.labelsHidden().pickerStyle(.menu)
        }
      }
      if guest == nil && room.mirror {
        Text(roomText("Start mirroring in Control Center. New guests join with controls only.", vision: "請從控制中心啟用鏡像輸出。新加入的朋友預設使用純手把。"))
          .font(.caption).foregroundStyle(.secondary)
      }
      ForEach(room.map.sources.filter { $0/10 == number }.sorted(),id:\.self) { id in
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
          Text(roomText("For two controllers, open the left controller’s menu and choose its right partner.", vision:"雙持時，從左手把的模式選單挑選右手把。"))
            .font(.caption).foregroundStyle(.secondary)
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
