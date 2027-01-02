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
  var gotAudio = false
  var gotTouch = false
  var gotVideo = false
  var gotFast = false
  var gotReturn = false
  var gotReplay = false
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
      function log(t){webkit.messageHandlers.test.postMessage(t)}
      window.onerror=m=>log('error '+m);
      log('gamepads '+typeof navigator.getGamepads+' rtc '+typeof RTCPeerConnection);
      document.getElementById('join').click();
      let testStarted=false;
      setInterval(()=>{
        if(!testStarted && typeof channel!=='undefined' && channel?.readyState==='open'){
          testStarted=true;
          channel.addEventListener('message',function check(e){
            if(e.data.byteLength===960){log('PCM 960');channel.removeEventListener('message',check)}
          });
          const g={index:0, mapping:'standard', connected:true, buttons:[{pressed:true}], axes:[.5,-.75,0,0]};
          const side={...g,index:2,id:'Joy-Con (L) Gamepad',mapping:'',axes:[0,0,0,0],buttons:Array.from({length:16},()=>({pressed:false}))};
          const unknown={...side,index:1,id:'Unmapped controller'};
          Object.defineProperty(navigator,'getGamepads',{configurable:true,value:()=>[g,unknown,side]});
          if(pads().length!==1||pads()[0]!==g||!webkitGamepad(side))throw Error('idle controller claimed a slot');
          side.buttons[1].pressed=true;
          send(touch,true);
          if(pads().length!==2)throw Error('second gamepad did not activate');
          const tap=()=>{
            if(hideTouch||!host){setTimeout(tap,200);return}
            log('touch test');
            const a=document.querySelector('[data-index="0"]');
            const check=(ok,tag)=>{if(!ok)throw Error(tag)};
            check(pads().length===0&&$('gamepadStatus').textContent.includes('未提供可辨識'),'ignore unknown mapping after disconnect');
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
          };setTimeout(()=>{try{tap()}catch(e){log("error "+e.message)}},2200);
          setTimeout(()=>{
            log('before disconnect '+document.getElementById('status').textContent+' sent='+seq);
            g.connected=false;
            side.connected=false;
            send(touch,true);
          },1700);
          fetch('/join',{method:'POST',headers:{'Content-Type':'application/json'},
            body:JSON.stringify({key,sdp:pc.localDescription.sdp})}).then(r=>log('replay '+r.status));
        }
        const v=document.querySelector('video');
        const m=document.getElementById('message');
        if(v.videoWidth && v.currentTime>0){
          log('video '+v.videoWidth+'x'+v.videoHeight);
          if(\(measure)){
            pc.getStats().then(stats=>stats.forEach(r=>{
              if(r.type==='inbound-rtp'&&r.kind==='video')log('decoded '+r.framesDecoded+' fps '+r.framesPerSecond);
            }));
          }
          if(v.videoWidth===960&&!window.testQuality&&performance.now()>\(measure ? 6200 : 0)){
            window.testQuality=true;
            $('stream').value='1';$('stream').dispatchEvent(new Event('change'));
          }else if(v.videoWidth===1280&&window.testQuality&&!fast()){
            $('stream').value='0';$('stream').dispatchEvent(new Event('change'));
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
    server = try! RoomServer(
      page: URL(fileURLWithPath: "App/Controller.html"),
      address: CommandLine.arguments.contains("--lan") ? ip : "127.0.0.1", iceAddress: ip)
    server.onFailure = {
      print($0)
      exit(3)
    }
    server.onURL = { url in
      print("listener ready")
      Self.instance.browser.load(URLRequest(url: url))
    }
    server.onOffer = { sdp, reply in
      print("offer received")
      let p = RoomPeer()
      Self.instance.peer = p
      p.onInput = { data in
        DispatchQueue.main.async {
          var pad = DeviceInput()
          if pad.receive(data, now: 0) {
            if pad.pads[1].has(.b), pad.pads[1].left.y > 0.7, pad.pads[2].has(.a) { Self.instance.gotInput = true }
            if pad.pads[0].has(.a) { Self.instance.gotTouch = true }
          }
        }
      }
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
          if i % 10 == 0 {
            let control = #"{"room":1,"device":1,"slots":[2,3,4,0,0],"stream":0,"tv":false,"paused":false}"#
            peer.sendControl(Data(control.utf8))
          }
          self.picture()
          if !measure || i%4 != 0 { peer.sendAudio(Data(count: 960)) }
        }
        if gotAudio && gotVideo && gotReturn && gotInput && gotReplay && gotTouch {
          let status = try! await browser.evaluateJavaScript(
            "document.getElementById('status').textContent")
          if (status as? String)?.contains("觸控 P2") == true {
            print(
              "PASS: WebKit, H.264 960x540 -> 1280x720 -> 960x540, PCM packet, one-use link, two simulated gamepads, disconnect and touch")
            if let dest = ProcessInfo.processInfo.environment["NX_TEST_SNAPSHOT"] {
              let image = try! await browser.takeSnapshot(configuration:nil)
              let data = NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
              try! data.write(to:URL(fileURLWithPath:dest))
            }
            finish(0)
          }
        }
      }
      print("TIMEOUT", gotInput, gotVideo, gotReplay, gotTouch)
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
    if str == "video 960x540" { gotFast = true; gotReturn = gotVideo }
    if gotFast && str == "video 1280x720" { gotVideo = true }
    if str == "PCM 960" { gotAudio=true }
    if str == "replay 403" { gotReplay = true }
  }
}
