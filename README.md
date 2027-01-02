<p align="center">
  <img src="media/nx2vision-0.4.0/room.svg" width="100%" alt="NX2Vision 0.4.0 · One link. One room. Host on iPhone, iPad or Apple Vision Pro.">
</p>

<p align="center">
  <a href="https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ"><img src="media/nx2vision-0.4.0/support.svg" width="304" alt="Support @gydisme with a one-time PayPal tip"></a><br>
  <strong><a href="https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ">Buy me a coffee · 請我喝杯咖啡</a></strong> · NT$100 or any amount · 單次自由贊助
</p>

<p align="center">
  <a href="https://github.com/gydisme/NX2Vision/releases/tag/visionos-0.4.0"><b>Get the 0.4.0 source kit</b></a> &nbsp; · &nbsp;
  <a href="#play-together">Quick start</a> &nbsp; · &nbsp;
  <a href="#controllers--displays">See the controls</a> &nbsp; · &nbsp;
  <a href="#繁體中文">繁體中文</a>
</p>

# NX2Vision

**Put the game on the TV. Send one link to the group. Drag a friend into the next round.**

I had one Vision Pro and a friend sitting next to me. I could hand them a controller, but they still couldn't see the game. Now they can open Safari, see the same game window, hear the audio and join in. An **iPhone or iPad can host the whole room** too.

| Around one TV | In different places | Between rounds |
| --- | --- | --- |
| Mirror an iPhone or iPad to the TV. AirDrop the link and turn each phone into a controller. | Send the same link in Messages. Friends can join from Wi-Fi or mobile data when a direct connection works. | Keep watching, chat or take a seat. The host can give up P1 and run the room without playing. |

**12 people in the room** means one host and up to 11 guest connections. **Eight player seats** are shared by all controllers. Each game sets its own player limit. One phone can supply more than one controller.

[What's new in 0.4.0](CHANGELOG.md#nx2vision-040) · [Build for iPhone or iPad](sources/PhoneRoom/README.md) · [Build for Vision Pro](#build-on-your-mac)

> **Free MIT source preview by [@gydisme](https://github.com/gydisme).** Only the host needs a local build. Guests join in a browser. This hobby project includes no games or ready-to-install app. I may fix bugs, but I can't promise updates or individual support. The NX2Apple team is welcome to integrate the changes under the MIT license.

## Controllers & Displays

Press a button to light up its row. Drag the controller to P1–P8 or tap the row and then a seat. Drop one seated controller onto another seat to swap players. Move a controller to **Standby** to let someone else take over.

| Four seats · two Joy-Con together | Five seats · one Joy-Con each |
| :---: | :---: |
| <img src="media/nx2vision-0.4.0/paired.png" width="360" alt="Mika plays on touch, the host pairs two Joy-Con, Leo supplies two gamepads and Alex watches."> | <img src="media/nx2vision-0.4.0/split.png" width="360" alt="The same iPad supplies separate left and right Joy-Con for P1 and P2. Mika moves to P3 and Leo's gamepads occupy P4 and P5."> |
| Mika watches the TV and uses touch for P1. The host plays P2 with both Joy-Con. Leo's phone supplies two gamepads for P3 and P4. | The same iPad now supplies two separate Joy-Con for P1 and P2. Mika and Leo's controllers move over. Alex stays on Standby and watches at 480p. |

*The 0.4.0 iPad panel with simulated connections. The counter reads 4/12 in both examples because it counts the host and three guest devices.*

## Play together

1. **Start a local multiplayer game.** Keep the host in the foreground. On iPhone or iPad, open the in-game gear and choose **Invite a friend**. On Vision Pro, use the gear above the window and choose **AirDrop 邀請**. Connect a physical controller to play locally on Vision Pro.
2. **Share one private link.** Send it by AirDrop or Messages. Guests open it in Safari, pick a name or keep the default and tap **Join game**. The link works again when a space opens. **Stop sharing** closes admission while connected guests stay. Ending the game closes the room.
3. **Pick the players.** Use **Controllers & Displays** to assign seats. Guests see a notice while the host adjusts controls. Close the panel to resume input. A spectator can watch without a touch overlay and take a seat later.
4. **Chat without pausing the others.** Tap the speech bubble to type or check the member list. Names have distinct colors. Messages briefly appear over the picture and fade. A short chat history stays in memory for the session. New arrivals don't receive old messages.

**Guest controls.** A phone can supply touch and up to four standard gamepads if the browser exposes them. Press a button on each gamepad to activate it. On a PC, use **W A S D** for the directional pad and **→ A · ↓ B · ↑ X · ← Y** for the face buttons. Use the guest menu for layout, audio, name and fullscreen options. Fullscreen depends on the browser.

**TV or headset.** Use **Screen Mirroring** in Control Center on iPhone or iPad. For a Vision Pro host, open the room link in Safari for a fixed game picture. Apple's **Mirror My View** follows the wearer's view. Mirroring a receiving iPad to a TV adds another hop and still needs an end-to-end test.

## Joy-Con and motion

Connect Joy-Con to the host and open **Controllers & Displays**. Press a button to identify each one.

| What the host sees | To share one seat | To play separately |
| --- | --- | --- |
| Two rows, Joy-Con L and R | Drag one onto the other or choose **Pair Joy-Con**. | Choose **Separate Joy-Con** if paired. |
| One row, Joy-Con L/R | The system already paired them. | Choose **Split buttons and sticks**. Motion stays unavailable on split halves. |

**Both halves go to Standby when you split.** Drag each half to any seat, or tap the half and then a seat. To play with just the right half, move it to P1 and leave the left on Standby. Other players keep their seats. Splitting changes input routing inside the app and leaves Bluetooth pairing intact.

- **Grip.** Choose **Horizontal** or **Vertical** for a single Joy-Con. Touch controls can also act as a single Joy-Con. Standard gamepads use the Pro layout.
- **Shoulder buttons.** A single sideways controller may expose only SL and SR. In vertical grip or an app-paired set, the panel shows when SL substitutes for L or R and SR for ZL or ZR. A system pair uses its own triggers.
- **Motion.** A green waveform indicates motion input. If the host reports no gyroscope, changing grip cannot enable it. In our iPhone tests, the system pair exposed R and ZR but no motion data. Safari gamepads send buttons and sticks only.

## Stream settings

| Host setting | Choices | When to use it |
| --- | --- | --- |
| Global mode | **Unrestricted** by default | Each guest chooses independently. New video guests start at **540p**. |
| Global override | Controller only · 480p · 540p · 720p | Lock all guests to one setting. Controller only skips both video and audio. Returning to Unrestricted restores individual choices. |
| Stream frame rate | 15 · 24 · **30** · 60 fps | One target for the whole room, controlled by the host. The default is 30 fps. |

For several remote viewers on a mobile uplink, try **480p at 24 fps**. Multiple remote video streams share a bitrate budget. Compression can soften detail. Guests watching the same TV can choose **Controller only** to save bandwidth. Hosting 11 guests does not guarantee 11 smooth video feeds.

## How connections work

**[Streaming diagram and bandwidth example](sources/VisionShell/STREAMING.md)** · [NX2Vision-remote-play launcher](https://github.com/gydisme/NX2Vision-remote-play)

The shared website loads the invitation. Each viewer then receives a separate stream from their own room’s host.

- **Remote play.** [GitHub Pages](https://github.com/gydisme/NX2Vision-remote-play) serves a small launcher. PeerServer Cloud exchanges connection details. Google and Cloudflare STUN help discover direct paths, including local paths when available. The host supplies the controller page, which the launcher checks against approved hashes. Game video, audio, input and chat travel over direct WebRTC connections. There is no TURN relay.
- **Wi-Fi only.** Some carriers, NATs and firewalls block direct play. On the same trusted network, choose **Switch to Wi-Fi only** and share the new link. Local invitations use HTTP for the page and setup. The host can also fall back to local setup if the signaling service is unavailable.
- **Privacy.** Anyone with the link can join while the room has space. Keep the entire link private. Peers and connection services can learn network addresses. Everyone in the room sees nicknames and chat. The host shares game video and sound without capturing the camera, microphone or other windows.

## Build on your Mac

This is a developer preview. There is no ready-to-install app or game download. The interface is mainly in Traditional Chinese. The visionOS host and shared transport live in [sources/VisionShell](sources/VisionShell/). This branch keeps the upstream launcher sources for build inputs. Its Mac GUI does not add a Vision Pro destination.

You need an Apple silicon Mac, full Xcode with the visionOS SDK and Metal toolchain, and a working NX2Apple installation at `/Applications/NX2Apple.app`. First build a compatible iOS title locally using NX2Apple. Its shared shell project, native NVN framework (FH), matching installed engine and build seed must be present on this Mac. The build does not fetch games, keys or firmware.

From the root of this source tree in macOS Terminal, choose **one** Title ID already in your local library. Keep private input files and generated output out of Git.

```sh
PY=/Applications/NX2Apple.app/Contents/Resources/python/bin/python3
cut -f1 "$HOME/Library/Application Support/NX2Apple/shell/project/frameworks.txt"
printf 'Local Title ID: '
read -r TITLE_ID
"$PY" sources/VisionShell/build.py "$TITLE_ID" &&
"$PY" sources/VisionShell/verify.py &&
open build-vision/project/NX2Vision.xcodeproj
```

The builder copies the matching local engine into `build-vision/`, applies visionOS adapters there, compiles shaders and builds an unsigned app. It also downloads [LiveKitWebRTC 150.7871.10](https://github.com/livekit/webrtc-xcframework/releases/tag/150.7871.10) and checks the archive digest. Keep generated builds private. They can contain game-specific executable code, shaders and other local data.

In Xcode, select your own signing team and paired headset. The generated bundle identifier adds `.vision` to your local iOS identifier, so it uses a separate data container. Choose a unique identifier if necessary. Run the app, then use the .img picker in the library to select your matching local image. The build accepts multiple space-separated IDs if their host layouts agree. If you change engine versions, move the previous build directory aside and rebuild.

## What has been tested

- Based on [NX2Apple 1.5.9](https://github.com/LNPANDY/NX2Apple/commit/8d13f1071af87a2a6fd60fc5b91427953b451b43). The local test setup used NX2Apple for Mac 1.5.5, Xcode 27.3 and a matching installed engine. The deployment target is visionOS 26. Other combinations may need changes.
- Earlier builds ran on an M2 Vision Pro, iPhone and iPad mini. The latest iPhone build was installed and launched. Tests simulated 11 guest connections and covered standby swaps, stream settings, chat, and WebKit video, audio and controller input.
- Full rooms on physical devices, eight people playing together and independent motion in a real Joy-Con game still need hardware testing. No frame rate or latency is guaranteed.

Run `sh sources/VisionShell/Tests/manager.sh` to test seat assignment. After building, run `sh sources/VisionShell/Tests/loopback.sh` on a Mac with Wi-Fi. It uses generated frames, silent audio packets and simulated input. The host test expects a default 2D landscape layout. See the [build and controls guide](sources/VisionShell/README.md) for more details.

## Credits and scope

The native visionOS window, iPhone and iPad hosting, controller assignment and motion routing, local build adapters, audio recovery, invitation flow, streaming and Safari controls in this fork are by [@gydisme](https://github.com/gydisme), with AI-assisted development. They build on [NX2Apple](https://github.com/LNPANDY/NX2Apple) and [nxnative](https://github.com/seedds/nxnative). Thanks to their authors and contributors. This is an independent project.

[MIT License](LICENSE) · [Upstream and dependency notices](NOTICE)

## 繁體中文

**一台 iPhone、iPad 或 Apple Vision Pro 開房，一條連結邀整群朋友。** 同一個客廳裡，iPhone 或 iPad 可以鏡像到電視，朋友收到 AirDrop 後用手機當手把。人在外面，也能透過訊息開連結，用瀏覽器看畫面、聽聲音、一起玩。外網需要雙方網路允許直連。

我當初只有一台 Vision Pro，朋友坐在旁邊，即使給他手把也看不到畫面。現在他用 Safari 就能看到同一個遊戲視窗，還能隨時從旁觀換成上場。

- **房間含主機最多 12 人，操作最多 8 席。** 遊戲本身仍有人數限制。主機可以只管房間，把 P1 讓給朋友。
- **齒輪 → 手把與畫面。** 按鍵辨識來源，拖曳入座、換位或移回待命。[上圖](#controllers--displays)示範同一台 iPad 接兩支 Joy-Con，另一支訪客手機接兩支實體手把。
- **主機調整手把時，訪客會看到提示。** 關閉面板後恢復操作。點對話鈕可看成員、傳送文字。主機打字時其他人可以繼續玩。
- **預設每人自選，540p、30 fps。** 主機可以鎖定純手把、480p、540p 或 720p，另選全房 15、24、30 或 60 fps。多人走行動網路時可先試 480p、24 fps。
- **請私下分享連結。** 停止分享可阻止新訪客，已加入的朋友會留在房間。外網無中繼，同一個可信任的 Wi-Fi 下可以改用區網連結。

[下載 0.4.0 原始碼](https://github.com/gydisme/NX2Vision/releases/tag/visionos-0.4.0) · [iPhone 和 iPad 建置指南](sources/PhoneRoom/README.md) · [Vision Pro 操作與建置指南](sources/VisionShell/README.md)

[串流架構圖與頻寬試算](sources/VisionShell/STREAMING.md) · [網頁入口原始碼 NX2Vision-remote-play](https://github.com/gydisme/NX2Vision-remote-play)

### 贊助 NX2Vision

如果朋友拿出手機就能加入你那一局，歡迎[用 PayPal 請 @gydisme 喝杯咖啡](https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ)。建議 NT$100，也可自訂金額，單次贊助即可。

這是免費的 MIT 興趣作品，只提供原始碼，不含遊戲或安裝包。未來可能修正錯誤，沒有長期維護或個別支援承諾。歡迎 NX2Apple 團隊依授權整合。
