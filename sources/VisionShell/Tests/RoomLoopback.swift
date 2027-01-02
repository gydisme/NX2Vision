import AppKit
import WebKit

// Only the test page runs in this web view. HTTP is bound to loopback;
// ICE uses the machine's LAN candidate, as it does on the headset.
@main @MainActor final class RoomLoopback: NSObject, WKScriptMessageHandler {
  static var instance: RoomLoopback!
  var browser: WKWebView!
  var window: NSWindow!
  var server: RoomServer!
  var peer: RoomPeer!
  var gotInput = false
  let measure = CommandLine.arguments.contains("--fps")
  let pcm = CommandLine.arguments.contains("--pcm")
  var gotAudio = false
  var gotTouch = false
  var gotChat = false
  var gotPanel = false
  var nickname = GuestName()
  var gotVideo = false
  var gotFast = false
  var gotReturn = false
  var gotReplay = false
  var got480 = false
  var restarted = false
  let cloud = CommandLine.arguments.contains("--cloud")
  var offers = 0
  var previous = ""
  let device = MTLCreateSystemDefaultDevice()!
  lazy var queue = device.makeCommandQueue()!
  static func main() {
    setbuf(stdout, nil)
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    instance = RoomLoopback()
    instance.run()
    NSApp.run()
  }
  func run() {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.mediaTypesRequiringUserActionForPlayback = []
    config.userContentController.add(self, name: "test")
    let script = """
      // The headless window is occluded. Model foreground polling without
      // bringing the test window in front of other applications.
      Object.defineProperty(document, 'hidden', {get:()=>false});
      window.requestAnimationFrame=fn=>setTimeout(fn,20);
      window.cancelAnimationFrame=id=>clearTimeout(id);
      if(\(pcm))Object.defineProperty(window,'AudioDecoder',{value:undefined});
      function log(t){webkit.messageHandlers.test.postMessage(t)}
      window.onerror=m=>log('error '+m);
      log('AudioDecoder '+typeof AudioDecoder+' gamepads '+typeof navigator.getGamepads+' rtc '+typeof RTCPeerConnection);
      const cloudTest=\(cloud);
      setTimeout(()=>{
        const field=document.getElementById('startName');
        if(field.hidden)log('error nickname field hidden');
        field.value='小貓🐱';
        document.getElementById('join').click();
      },200);
      let testStarted=false;
      setInterval(()=>{
        if(!testStarted && typeof channel!=='undefined' && channel?.readyState==='open'){
          testStarted=true;
          const playOriginal=playBlock;
          const decodedRates=new Set();
          playBlock=(n,b)=>{
            playOriginal(n,b);
            if(!decodedRates.has(b.sampleRate)&&b.getChannelData(0).some(x=>Math.abs(x)>0.01)){
              decodedRates.add(b.sampleRate);log(b.sampleRate===48000?'Opus decoded':'PCM decoded');
            }
          };
          const g={index:0, mapping:'standard', connected:true, buttons:[{pressed:true}], axes:[.5,-.75,0,0]};
          const side={...g,index:2,id:'Joy-Con (L) Gamepad',mapping:'',axes:[0,0,0,0],buttons:Array.from({length:16},()=>({pressed:false}))};
          const unknown={...side,index:1,id:'Unmapped controller'};
          Object.defineProperty(navigator,'getGamepads',{configurable:true,value:()=>[g,unknown,side]});
          if(pads().length!==1||pads()[0]!==g||!webkitGamepad(side))throw Error('idle controller claimed a slot');
          side.buttons[1].pressed=true;
          send(touch,true);
          if(pads().length!==2)throw Error('second gamepad did not activate');
          const testName=setInterval(()=>{
            if(!room||pendingName)return;
            if(room.nameSeq===1&&room.name==='小貓🐱'){
              $('menu').click();
              $('nickname').value='Alex';
              $('rename').click();
              $('resume').click();
            }else if(room.nameSeq===2&&room.name==='Alex'){
              $('menu').click();
              $('nickname').value='';
              $('rename').click();
              $('resume').click();
            }else if(room.nameSeq===3&&room.name==='Player 2'&&$('count').textContent==='2/12'&&$('panelCount').textContent==='2/12'){
              clearInterval(testName);window.nameReady=true;
              log('PASS: join nickname, rename, clear, occupancy inside and outside menu');
            }
          },140);
          const tap=()=>{
            if(hideTouch||!host||!window.nameReady){setTimeout(tap,200);return}
            log('touch test');
            const a=document.querySelector('[data-index="0"]');
            const check=(ok,tag)=>{if(!ok)throw Error(tag)};
            check(pads().length===0&&$('gamepadStatus').textContent.includes('未提供可辨識'),'ignore unknown mapping after disconnect');
            const keyEvent=(type,code,extra={})=>{
              const event=new KeyboardEvent(type,{code,bubbles:true,cancelable:true,...extra});
              window.dispatchEvent(event);return event.defaultPrevented;
            };
            for(const [code,bit] of Object.entries({KeyW:13,KeyA:12,KeyS:15,KeyD:14,ArrowRight:0,ArrowDown:1,ArrowUp:2,ArrowLeft:3})){
              check(keyEvent('keydown',code)&&touch[0]===(1<<bit),'keyboard '+code);
              keyEvent('keyup',code);check(!touch[0],'key release');
            }
            keyEvent('keydown','KeyW');
            keyEvent('keydown','ArrowRight');
            check(touch[0]===8193,'keyboard chord');
            window.dispatchEvent(new Event('blur'));
            check(!touch[0]&&!keyboardMask,'keyboard focus release');
            check(!keyEvent('keydown','KeyA',{ctrlKey:true})&&!touch[0],'keyboard shortcut');
            $('menu').click();
            check(!keyEvent('keydown','ArrowDown')&&!touch[0],'settings keyboard isolation');
            $('resume').click();
            log('PASS: WASD and arrows, chord, focus release, shortcuts and menu');
            // Preserve a quality change already requested by the parallel video test.
            const snapshot={...room,stream:Number($('stream').value)};
            keyEvent('keydown','KeyW');
            receiveRoom({...snapshot,room:revision+1,device:11,name:'Player 12',occupancy:'12/12',slots:[0,0,0,0,0]});
            check(hideTouch&&pad.hidden&&!keyboardMask&&!touch[0]&&!keyEvent('keydown','ArrowLeft')&&
              !$('screen').hidden&&$('mode').disabled&&$('status').textContent.includes('Player 12')&&$('count').textContent==='12/12','spectator release');
            check([...$('stream').options].map(o=>o.value).join(',')==='0,2','only video or controls');
            const indicator=$('hostEditing');
            const bounds=id=>$(id).getBoundingClientRect();
            // WebKit can suspend transitions in the offscreen test window.
            // Check the resting position after the spectator layout has settled.
            talk.getAnimations().forEach(animation=>animation.finish());
            const plus=document.querySelector('[data-index="10"]').getBoundingClientRect();
            check(bounds('talk').top>=bounds('menu').bottom&&bounds('count').top>=plus.bottom,'menu and count spacing');
            receiveRoom({...room,room:revision+1,paused:true,editingControls:false});
            check(indicator.hidden,'background pause is not panel editing');
            lastSignal=performance.now()-5000;measurePlayback();
            check(!indicator.hidden&&paused(),'missed host pause');
            receiveRoom(room);
            check(indicator.hidden&&!missingHost,'same revision heartbeat resumes');
            receiveRoom({...room,room:revision+1,away:true});
            check(!indicator.hidden&&paused()&&!videoWanted(),'background notice');
            receiveRoom({...room,room:revision+1,away:false,waiting:true,pin:'Meet at six',preset:0,fps:30});
            check(!indicator.hidden&&paused()&&!videoWanted()&&$('pin').textContent.includes('Meet at six'),'library');
            receiveRoom({...room,room:revision+1,waiting:false,preset:1,fps:24});
            check(feed.textContent.includes('720p · 24 fps')&&feed.querySelector('time'),'host events');
            log('PASS: host away, library, pin, timestamps and settings');
            receiveRoom({...room,room:revision+1,stream:2,editingControls:true});
            check(!indicator.hidden&&!$('badge').hidden&&indicator.offsetHeight>0&&
              getComputedStyle(indicator).pointerEvents==='none','spectator and controller only');
            check(indicator.textContent===nameText('主機調整控制中','Host is adjusting controls'),'panel text');
            receiveRoom({...room,room:revision-1,editingControls:false});
            check(!indicator.hidden,'ignore old state');
            receiveRoom({...room,room:revision+1,stream:snapshot.stream,paused:false,editingControls:false});
            check(indicator.hidden,'panel closed');
            placeTalk([bounds('menu').left+16,bounds('menu').top+16]);
            const overlaps=(a,b)=>a.left<b.right&&a.right>b.left&&a.top<b.bottom&&a.bottom>b.top;
            talk.getAnimations().forEach(a=>a.finish());
            check(!overlaps(bounds('talk'),bounds('menu')),'snap off gear');
            localStorage.removeItem('nx.talk.'+(viewport[0]>viewport[1]?'wide':'tall'));placeTalk();
            $('talk').click();
            check(!$('social').hidden&&document.activeElement===composer&&!keyEvent('keydown','KeyW')&&!touch[0],'chat focus and keyboard isolation');
            check(!$('pin').hidden,'pin visible in chat');
            $('chatGear').click();
            check(!$('identity').hidden,'rename from chat');
            const saved=[showOverlay.checked,overlaySize.selectedIndex,corner.selectedIndex];
            showOverlay.checked=false;applyOverlay(true);
            check(!options.hidden&&toasts.hidden&&corner.disabled,'chat display off');
            showOverlay.checked=true;corner.selectedIndex=3;overlaySize.selectedIndex=2;applyOverlay(true);
            check(toasts.matches('.bottom.right')&&JSON.parse(localStorage.getItem(overlayKey)).size===2,'overlay saved');
            [showOverlay.checked,overlaySize.selectedIndex,corner.selectedIndex]=saved;applyOverlay(true);
            $('chatGear').click();
            $('switchSocial').click();
            check(!$('roster').hidden&&$('roster').textContent.includes('Player 1')&&$('roster').textContent.includes('P2'),'member list');
            $('chatTab').click();
            g.connected=true;send(touch,true);
            check(previous[7]!==0&&!previous[2],'physical pad remains live in chat');
            g.connected=false;send(touch,true);
            composer.value='draft';
            composer.onkeydown({key:'Enter',keyCode:229});
            check(composer.value==='draft','IME selection does not submit');
            log('PASS: chat preserves controller and IME composition');
            $('closeChat').click();$('talk').click();
            check(composer.value==='draft'&&document.activeElement===composer,'draft restored');
            $('chatGear').click();
            preview.lastChild.click();
            check(corner.selectedIndex===3&&preview.lastChild.getAttribute('aria-pressed')==='true','corner choice');
            corner.selectedIndex=saved[2];applyOverlay(true);$('chatTab').click();
            composer.value='<b>test</b> 👋';
            composer.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true,cancelable:true}));
            check(!composer.value,'send text from spectator');
            $('closeChat').click();
            chatChannel.addEventListener('message',()=>{
              if(!feed.textContent.includes('<b>test</b> 👋')||!toasts.lastChild||toasts.lastChild.querySelectorAll('b').length!==1)return;
              const line=toasts.lastChild;
              if(getComputedStyle(line).pointerEvents!=='none')return;
              if(getComputedStyle(line.firstChild).color!=='rgb(255, 188, 115)'||getComputedStyle(line).color==='rgb(255, 188, 115)')return;
              log('PASS: color confined to sender');
              log('PASS: one tap chat, roster, spectator sends, text only, nonblocking overlay');
              setTimeout(()=>{if(!line.isConnected||Number(getComputedStyle(line).opacity)===0)log('PASS: chat faded')},5300);
            },{once:true});
            receiveRoom({...snapshot,room:revision+1});
            check(!hideTouch&&!pad.hidden&&!touch[0],'regained seat');
            log('PASS: spectator keeps video, loses overlay and keyboard, regains seat');
            const tapEnd=new Event('touchend',{bubbles:true,cancelable:true});
            a.dispatchEvent(tapEnd);
            check(tapEnd.defaultPrevented,'prevent Safari zoom on repeated taps');
            const menuTap=new Event('touchend',{bubbles:true,cancelable:true});
            $('menu').dispatchEvent(menuTap);
            check(!menuTap.defaultPrevented,'keep settings taps working');
            const upright=innerHeight>innerWidth;
            check(!pad.hidden&&$('dpad').hidden!==upright&&host.game.length===16,'host layout');
            check(storageKey.endsWith(upright?'.portrait':'.landscape'),'orientation');
            if(upright)check($('screen').getBoundingClientRect().bottom<innerHeight/2,'split');
            play.requestFullscreen=undefined; play.webkitRequestFullscreen=undefined;
            $('menu').click();$('full').click();
            check(play.classList.contains('expanded')&&!pad.hidden&&!paused()&&$('screen').clientWidth===play.clientWidth,'fit');
            $('menu').click();$('full').click();
            check(!play.classList.contains('expanded')&&!paused(),'exit fit');
            log('PASS: fullscreen fallback, touch retained, exit');
            const start=a.getBoundingClientRect();
            $('menu').click();$('edit').click();
            pad.setPointerCapture=()=>{};
            const ptr=(name,x)=>a.dispatchEvent(new PointerEvent(name,{bubbles:true,pointerId:8,clientX:x,clientY:300}));
            ptr('pointerdown',810);ptr('pointermove',590);ptr('pointerup',590);
            check(!touch[0]&&a.getBoundingClientRect().left<start.left-200,'drag');
            for(const [k,v] of [['size',85],['fade',35]]){$(k).value=v;$(k).dispatchEvent(new Event('input'))}
            $('save').click();memory.clear();prefs=readPrefs();drawLayout();
            check(prefs[layoutMode()].size===85&&pad.style.opacity==='0.65'&&a.getBoundingClientRect().left<start.left-200,'storage');
            $('menu').click();$('edit').click();$('cancel').click();
            $('menu').click();$('scheme').value=upright?'0':'1';$('scheme').dispatchEvent(new Event('change'));
            check($('dpad').hidden===upright,'switch');
            $('restore').click();$('resume').click();
            check($('dpad').hidden!==upright&&!localStorage.getItem(storageKey)&&a.getBoundingClientRect().left===start.left,'restore');
            log('PASS: '+(upright?'portrait 3D':'landscape 2D')+', drag without input, size, opacity, localStorage, cancel, switch, restore');
            a.setPointerCapture=()=>{};
            a.dispatchEvent(new PointerEvent('pointerdown',{pointerId:9}));
            log('touch sent '+touch[0]);
            setTimeout(()=>a.dispatchEvent(new PointerEvent('pointerup',{pointerId:9})),140);
            const edit=editingControls=>receiveRoom({...room,room:revision+1,stream:Number($('stream').value),paused:editingControls,editingControls});
            edit(true);
            check(indicator.getBoundingClientRect().top>bounds('talk').bottom,'panel spacing');
            setTimeout(()=>{
              if(indicator.hidden||indicator.offsetHeight===0)return;
              edit(false);
              if(indicator.hidden)log('PASS: persistent panel indicator');
            },4300);
          };setTimeout(()=>{try{tap()}catch(e){log("error "+e.message)}},2200);
          setTimeout(()=>{
            log('before disconnect '+document.getElementById('status').textContent+' sent='+seq);
            g.connected=false;
            side.connected=false;
            send(touch,true);
          },1700);
          if(cloudTest){
            setTimeout(()=>window.dispatchEvent(new Event('online')),700);
          }else fetch('join',{method:'POST',headers:{'Content-Type':'application/json'},
            body:JSON.stringify({key,sdp:pc.localDescription.sdp})}).then(r=>log('replay '+r.status));
        }
        const v=document.querySelector('video');
        const m=document.getElementById('message');
        if(!v){log('pairing '+document.getElementById('join').disabled+' '+m?.textContent);return}
        if(v.videoWidth && v.currentTime>0 && window.nameReady){
          log('video '+v.videoWidth+'x'+v.videoHeight);
          if(\(measure)){
            pc.getStats().then(stats=>stats.forEach(r=>{
              if(r.type==='inbound-rtp'&&r.kind==='video')log('decoded '+r.framesDecoded+' fps '+r.framesPerSecond);
            }));
          }
          if(v.videoWidth===960&&!window.testQuality&&performance.now()>\(measure ? 6200 : 0)){
            window.testQuality=true;
            log('host height 480');
          }else if(v.videoHeight===480&&!window.test480){
            window.test480=true;
            log('host height 720');
          }else if(v.videoWidth===1280&&window.testQuality&&!window.returnRequested){
            window.returnRequested=true;
            log('host height 540');
          }
        }
        else if(typeof pc!=='undefined')log('status '+pc?.connectionState+' '+pc?.iceConnectionState+' '+channel?.readyState+' '+m.textContent);
      },300);
      """
    config.userContentController.addUserScript(
      WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    let upright = CommandLine.arguments.contains("--portrait")
    let frame = NSRect(x: 0, y: 0, width: upright ? 390 : 844, height: upright ? 844 : 390)
    browser = WKWebView(frame: frame, configuration: config)
    window = NSWindow(
      contentRect: browser.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = browser
    window.setFrameOrigin(NSPoint(x: -4000, y: 0))
    window.orderBack(nil)
    Task { await startRoom() }
  }
  func startRoom() async {
    typealias Candidate = RoomServer.LANAddress
    let entries: [Candidate] = [
      .init(name: "en0", type: IFRTYPE_FUNCTIONAL_WIFI_AWDL, ip: "192.168.1.1"),
      .init(name: "en2", type: -1, ip: "169.254.55.1"),
      .init(name: "en2", type: -1, ip: "fe80::43"),
      .init(name: "en2", type: -1, ip: "fd12::43"),
      .init(name: "en2", type: -1, ip: "192.168.1.2")
    ]
    precondition(Candidate.select(entries, interfaces: ["en2"]) == "192.168.1.2")
    precondition(Candidate.select(entries, interfaces: ["en0"]) == nil)
    precondition(Candidate.select(Array(entries.dropLast()), interfaces: ["en2"]) == "fd12::43")
    precondition(RoomServer.authority("fd12::43", port: 48627) == "[fd12::43]:48627")
    precondition(Candidate.select([.init(name:"en7", type: IFRTYPE_FUNCTIONAL_WIFI_INFRA, ip:"10.1.1.3")], interfaces:[]) == "10.1.1.3")
    print("PASS: dynamic Wi-Fi name, AWDL and link-local excluded, IPv4 preference and IPv6 URL")
    guard let ip = try? await RoomServer.wifi() else {
      print("No Wi-Fi")
      exit(2)
    }
    let loopback = CommandLine.arguments.contains("--ipv6") ? "::1" : "127.0.0.1"
    let route = cloud ? try! await RoomServer.inviteRoute(localOnly: false)
                      : RoomServer.Route(ip: CommandLine.arguments.contains("--lan") ? ip : loopback)
    precondition(route.direct == cloud)
    server = try! RoomServer(page: URL(fileURLWithPath: "App/Controller.html"), route: route,
                             iceAddress: cloud ? nil : ip)
    server.onFailure = {
      print($0)
      exit(3)
    }
    server.onURL = { url in
      print("listener ready")
      Task { @MainActor in
        if Self.instance.cloud && CommandLine.arguments.contains("--preview") {
          let dir = URL(fileURLWithPath: "../NX2Vision-remote-play/v6")
          let js = try! String(contentsOf:dir.appendingPathComponent("join.js"), encoding:.utf8)
          let html = try! String(contentsOf:dir.appendingPathComponent("index.html"), encoding:.utf8)
          let source = js.replacingOccurrences(of:"location.hash.slice(1)",with:"'" + url.fragment! + "'")
            .replacingOccurrences(of:"if (invite) history.replaceState",with:"if (false) history.replaceState")
          Self.instance.browser.configuration.userContentController.addUserScript(
            WKUserScript(source:source,injectionTime:.atDocumentEnd,forMainFrameOnly:true))
          let preview = html.replacingOccurrences(of:"<script defer src=\"join.js\"></script>",with:"")
          Self.instance.browser.loadHTMLString(preview,baseURL:url)
          return
        }
        Self.instance.browser.load(URLRequest(url: url))
      }
    }
    server.onOffer = { _, sdp, reply in
      print("offer received")
      let test = Self.instance!
      test.offers += 1
      precondition(test.offers <= 2)
      if let existing = test.peer {
        existing.answer(sdp) { response in
          reply(response)
          DispatchQueue.main.async {
            Self.instance.restarted = response != nil
            print("ICE restart answered on same peer")
          }
        }
        return
      }
      let p = RoomPeer(controllerPage: test.server.controllerPage)
      Self.instance.peer = p
      p.onChat = { data in
        guard String(data:data,encoding:.utf8) == "<b>test</b> 👋" else { return }
        DispatchQueue.main.async {
          let packet = try! JSONSerialization.data(withJSONObject:["Player 2","<b>test</b> 👋",0xFFBC73] as [Any])
          Self.instance.peer.sendChat(packet)
        }
      }
      p.onInput = { data in
        DispatchQueue.main.async {
          if Self.instance.cloud && Self.instance.restarted { Self.instance.gotReplay = true }
          if data.count == 68 {
            if Self.instance.nickname.receive(data) { print("name revision",Self.instance.nickname.sequence) }
            return
          }
          var pad = DeviceInput()
          if pad.receive(data, now: 0) {
            precondition([0,2,255].contains(pad.requested))
            if pad.pads[1].has(.b), pad.pads[1].left.y > 0.7, pad.pads[2].has(.a) { Self.instance.gotInput = true }
            if pad.pads[0].has(.a) { Self.instance.gotTouch = true }
          }
        }
      }
      print("WebKit H265 offer",sdp.contains("H265/90000"))
      p.answer(sdp) { response in
        print(
          "answer", response != nil, "ICE candidates",
          response?.components(separatedBy: "a=candidate:").count ?? 0)
        reply(response)
      }
      RoomUsePeer(p)
    }
    server.start()
    Task {
      for i in 0..<(measure ? 1000 : 1500) {
        try! await Task.sleep(for: .milliseconds(measure ? 15 : 40))
        if let peer, peer.connected {
          if i % 25 == 0 { RoomUsePeer(peer); peer.sampleStream(); print(peer.streamMetrics) }
          if i % 10 == 0 {
            let control: [String:Any] = ["room": nickname.sequence+1, "device":1,
              "slots":[2,3,4,0,0], "stream":0, "fps":30, "tv":false, "paused":false,
              "name":nickname.display(for:1), "nameSeq":nickname.sequence, "occupancy":"2/12",
              "members":[[0,"Player 1",[1]],[1,nickname.display(for:1),[2]]]]
            peer.sendControl(try! JSONSerialization.data(withJSONObject:control))
          }
          self.picture()
          if !measure || i%4 != 0 { peer.sendAudio((0..<480).map { Int16(3000 * sin(Double($0) * .pi / 24)) }.withUnsafeBytes { Data($0) }) }
        }
        if gotPanel && gotChat && got480 && gotAudio && gotVideo && gotReturn && gotInput && gotReplay && gotTouch {
          let status = try! await browser.evaluateJavaScript(
            "document.getElementById('status').textContent")
          if cloud && peer.pathReport == 0 { continue }
          if (status as? String)?.contains("觸控 P2") == true {
            if cloud { print("PASS: PeerServer, authenticated restart, guest route report", peer.pathReport) }
            print(
              "PASS: WebKit, H.264 960x540 -> 480p -> 1280x720 -> 960x540, audio packet, two simulated gamepads, disconnect and touch")
            if let dest = ProcessInfo.processInfo.environment["NX_TEST_SNAPSHOT"] {
              if let tab = ProcessInfo.processInfo.environment["NX_TEST_CHAT"] {
                let script = """
                  feed.replaceChildren();
                  addLine('Mika','Ready for the next round?',false,0xffbc73);
                  addLine('Player 1','Sure, give me a second!',false,0x71f0cf);
                  addLine('Alex','I’ll watch this round.',false,0xff91bc);
                  showSocial(\(tab == "members"),\(tab == "settings"));
                  """
                _ = try! await browser.evaluateJavaScript(script)
                try? await Task.sleep(for:.milliseconds(300))
              }
              let image = try! await browser.takeSnapshot(configuration:nil)
              let data = NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
              try! data.write(to:URL(fileURLWithPath:dest))
            }
            finish(0)
          }
        }
      }
      print("TIMEOUT input/video/replay/touch/chat/audio/return", gotInput, gotVideo, gotReplay, gotTouch, gotChat, gotAudio, gotReturn)
      finish(1)
    }
  }
  func finish(_ code: Int32) -> Never {
    server.stop()
    RoomUsePeer(nil)
    peer?.close()
    exit(code)
  }
  func picture() {
    var done: (@convention(block) (ObjCBool) -> Void)?
    guard let texture = RoomNextFrame(device, &done), let done, let cmd = queue.makeCommandBuffer()
    else { return }
    let pass = MTLRenderPassDescriptor()
    let color = pass.colorAttachments[0]!
    color.texture = texture
    color.loadAction = .clear
    color.storeAction = .store
    color.clearColor = MTLClearColorMake(0.08, 0.5, 0.3, 1)
    cmd.makeRenderCommandEncoder(descriptor: pass)!.endEncoding()
    cmd.addCompletedHandler { done(ObjCBool($0.status == .completed)) }
    cmd.commit()
  }
  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage
  ) {
    guard let str = message.body as? String, str != previous else { return }
    print(str.prefix(125))
    previous = str
    if str.hasPrefix("host height "), let h = Int32(str.dropFirst(12)), [480,540,720].contains(h) {
      peer.configureHeight(h, fps:30)
    }
    if str.hasPrefix("video ") && str.hasSuffix("x480") { got480 = true }
    if str == "video 960x540" { gotFast = true; gotReturn = gotVideo }
    if gotFast && str == "video 1280x720" { gotVideo = true }
    if str == "PASS: persistent panel indicator" { gotPanel = true }
    if str == "PASS: chat faded" { gotChat = true }
    if str == (pcm ? "PCM decoded" : "Opus decoded") { gotAudio=true }
    if str.hasPrefix("replay ") { precondition(str == "replay 403"); gotReplay = true }
  }
}
