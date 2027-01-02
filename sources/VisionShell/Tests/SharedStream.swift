import AppKit
import WebKit

@main @MainActor final class Multi: NSObject, WKScriptMessageHandler {
  static var test: Multi!
  var server: RoomServer!
  var url: URL!
  var peers = [String:RoomPeer]()
  var windows = [NSWindow]()
  var ready = Set<Int>()
  var running = false
  let device = MTLCreateSystemDefaultDevice()!
  lazy var queue = device.makeCommandQueue()!
  var renders = 0
  let independent = ProcessInfo.processInfo.environment["NX2_INDEPENDENT_VIDEO"] != nil
  static func main() {
    setbuf(stdout,nil)
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    test = Multi()
    Task { do { try await test.run() } catch { print("setup error");exit(5) } }
    DispatchQueue.main.asyncAfter(deadline:.now()+60) { print("timeout",test.ready);exit(1) }
    NSApp.run()
  }
  func run() async throws {
    let route = try await RoomServer.inviteRoute(localOnly:true)
    precondition(!route.direct)
    server = try RoomServer(page: URL(fileURLWithPath:"App/Controller.html"),route:route)
    server.onFailure = { _ in print("host offline");exit(2) }
    server.onURL = { [self] link in url = link; open(0);open(1);open(2) }
    server.onOffer = { [self] key, sdp, reply in
      let id = key ?? UUID().uuidString
      let p = peers[id] ?? RoomPeer(controllerPage: Data()) // Simulate a shared uplink budget.
      p.configureHeight(480,fps:30)
      peers[id] = p
      print("accepted",peers.count)
      p.answer(sdp,reply:reply)
    }
    server.start()
  }
  func open(_ i:Int) {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.userContentController.add(self,name:"result")
    let script = """
      window.onerror = ()=>webkit.messageHandlers.result.postMessage([\(i),"error"]);
      const sendResult=t=>webkit.messageHandlers.result.postMessage([\(i),t]);
      Object.defineProperty(document,'hidden',{get:()=>false});
      window.requestAnimationFrame=f=>setTimeout(f,20);
      window.readVideo=async()=>{
        for(const s of (await pc.getStats()).values())if(s.type==='inbound-rtp'&&s.kind==='video')
          return [s.timestamp,s.bytesReceived,s.framesDecoded,s.framesDropped||0,s.frameHeight||0,s.packetsLost||0];
        return [];
      };
      setTimeout(()=>document.getElementById('join').click(),200);
      const pollTimer=setInterval(()=>{
        const text=document.getElementById('message')?.textContent||'';
        if(typeof channel!=='undefined'&&channel?.readyState==='open'){
          clearInterval(pollTimer);sendResult('ready');
        }else if(/房間已滿|Room full/.test(text)){
          clearInterval(pollTimer);sendResult('full');
        }else if(/主機未回應|無法直連|No response|Direct connection failed/.test(text)){
          clearInterval(pollTimer);sendResult('failed');
        }
      },250);
      """
    config.userContentController.addUserScript(WKUserScript(source:script,injectionTime:.atDocumentEnd,forMainFrameOnly:true))
    let view=WKWebView(frame:.init(x:0,y:0,width:844,height:390),configuration:config)
    let window=NSWindow(contentRect:view.frame,styleMask:[.borderless],backing:.buffered,defer:false)
    window.contentView=view
    window.setFrameOrigin(NSPoint(x:-4000,y:0))
    windows.append(window)
    window.orderBack(nil)
    view.load(URLRequest(url:url))
  }
  func userContentController(_ c:WKUserContentController,didReceive m:WKScriptMessage) {
    let pair=m.body as! [Any],i=pair[0] as! Int, result=pair[1] as! String
    print("browser",i,result)
    if result != "ready" { print("unexpected state",result);exit(4) }
    ready.insert(i)
    if ready.count==3 && !running { running=true;Task { try! await runVideo() } }
  }
  func stats() async throws -> [[Double]] {
    var rows = [[Double]]()
    for window in windows {
      let view=window.contentView as! WKWebView
      let x:Any = try await withCheckedThrowingContinuation { c in
        view.callAsyncJavaScript("return await window.readVideo()",arguments:[:],in:nil,in:.page) { result in
          c.resume(with:result)
        }
      }
      rows.append(x as! [Double])
    }
    return rows
  }
  func runVideo() async throws {
    let list=Array(peers.values)
    precondition(list.count==3)
    RoomUsePeers(list)
    let shader="""
    #include <metal_stdlib>
    using namespace metal;
    vertex float4 mesh(uint vid [[vertex_id]]) {
      return float4(vid==2?3.0:-1.0,vid==1?3.0:-1.0,0.,1.);
    }
    fragment float4 pattern(float4 pos [[position]], constant float &frame [[buffer(0)]]) {
      float2 p=pos.xy+float2(3.7*frame,1.3*frame);
      float3 c=0.5+0.42*sin(float3(p.x,p.y,p.x+p.y)*0.053+sin(p.y*0.11)+frame*0.03);
      c+=0.18*fract(sin(dot(floor(p/10.),float2(1.2,2.7)))*832.91);
      return float4(c,1.);
    }
    """
    let library=try await device.makeLibrary(source:shader,options:nil)
    let desc=MTLRenderPipelineDescriptor()
    desc.vertexFunction=library.makeFunction(name:"mesh")
    desc.fragmentFunction=library.makeFunction(name:"pattern")
    desc.colorAttachments[0].pixelFormat = .bgra8Unorm
    let pipeline=try await device.makeRenderPipelineState(descriptor:desc)
    let job=Task {
      var next=ProcessInfo.processInfo.systemUptime
      var audioAt=next
      while !Task.isCancelled {
        var finish: (@convention(block) (ObjCBool) -> Void)?
        if let texture=RoomNextFrame(device,&finish), let finish, let cmd=queue.makeCommandBuffer() {
          var frame=Float(renders)
          let pass=MTLRenderPassDescriptor()
          pass.colorAttachments[0].texture=texture
          pass.colorAttachments[0].storeAction = .store
          let e=cmd.makeRenderCommandEncoder(descriptor:pass)!
          e.setRenderPipelineState(pipeline);e.setFragmentBytes(&frame,length:4,index:0)
          e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
          e.endEncoding()
          cmd.addCompletedHandler{finish(ObjCBool($0.status == .completed))};cmd.commit()
          renders+=1
        }
        if next >= audioAt {
          RoomSendAudio(list, Data(count:960))
          audioAt+=0.020
        }
        next+=1/120.0
        try? await Task.sleep(for:.seconds(max(0.001,next-ProcessInfo.processInfo.systemUptime)))
      }
    }
    for fps:Int32 in [30,24] {
      for p in list {p.configureHeight(480,fps:fps)}
      RoomUsePeers(list)
      print("requested fps",fps)
      try await Task.sleep(for:.seconds(3))
      let baseline=RoomReuseCount()
      let a=try await stats()
      for _ in 0..<5 { for p in list {p.sampleStream();print("metrics",p.streamMetrics)};try await Task.sleep(for:.seconds(1)) }
      let b=try await stats()
      var kbps=0.0
      for (before,after) in zip(a,b) {
        print("stats",before,after)
        guard before.count==6,after.count==6 else {exit(7)}
        let dt=(after[0]-before[0])/1000
        let rate=(after[1]-before[1])*8/dt/1000
        guard (after[2]-before[2])/dt > Double(fps)*0.7, after[4]==480 else {exit(8)}
        kbps+=rate
        print("kbps",Int(rate),"fps",(after[2]-before[2])/dt,"height",after[4])
      }
      let reused=RoomReuseCount()-baseline
      guard independent ? reused==0 : reused>UInt(fps)*3 else {print("Unexpected reuse",reused);exit(9)}
      print("reused frames",reused)
      print("video total kbit/s",Int(kbps),"frames captured",renders)
    }
    // One receiver has a short loss burst. Only its stream should adapt.
    func heights() async throws -> [Int] {
      try await Task.sleep(for:.seconds(2))
      return try await stats().map { Int($0[4]) }.sorted()
    }
    RoomSimulatePath(list[1],true,1)
    guard try await heights()==[480,480,480] else {exit(10)}
    RoomSimulatePath(list[1],true,1)
    guard try await heights()==[360,480,480] else {exit(11)}
    RoomSimulatePath(list[1],false,12)
    guard try await heights()==[480,480,480] else {exit(12)}
    RoomUsePeers(Array(list.dropFirst()))
    list[0].close()
    let before=try await stats()
    try await Task.sleep(for:.seconds(2))
    let after=try await stats()
    let live=zip(before,after).filter { $0.count==6 && $1.count==6 && $1[2]-$0[2]>20 }
    guard live.count==2 else {exit(13)}
    print("PASS: three receivers, 30/24 fps, independent adaptation, recovery and departure")
    job.cancel()
    RoomUsePeers(nil)
    for p in list.dropFirst() {p.close()}
    server.stop()
    exit(0)
  }
}
