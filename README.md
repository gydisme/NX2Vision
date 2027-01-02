# NX2Vision

**Put the game on the TV. AirDrop an invite. Drag everyone into their seats.**

Host on iPhone, iPad or Apple Vision Pro. Mix touch controls and physical controllers across up to eight seats in supported local multiplayer games. Friends only need Safari.

| Around the TV | On the host | On a friend's iPhone |
| --- | --- | --- |
| Start Screen Mirroring on an iPhone or iPad. A Vision Pro host sends the game picture to Safari. | Open the gear, press a button to identify each controller and drag it to P1–P8. | Open a one-use AirDrop link. Watch the game in Safari or use the phone as a controller while watching the TV. |

**A four-player setup** could use the host’s physical controller for P1, a friend's iPhone touchscreen for P2 and two gamepads paired to another guest phone for P3 and P4. The host assigns seats and chooses which phones receive video.

[See the controller and display panel for both Joy-Con layouts](CHANGELOG.md#nx2vision-020).

An independent NX2Apple extension by [@gydisme](https://github.com/gydisme) · [Releases](https://github.com/gydisme/NX2Vision/releases) · [繁體中文說明](sources/VisionShell/README.md)

## Why I built it

I had one Vision Pro and wanted to play with a friend sitting next to me. I could hand them a controller, but how would they see the game? I built a way to share the game window with their phone. Now we can also play around a TV, mix physical controllers with touch controls and switch seats between rounds.

> If NX2Vision helped a friend join your game with just their phone, you can leave a tip to support the project.
>
> **[☕ Buy @gydisme a coffee via PayPal](https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ)**
>
> One-time tip · Suggested NT$100 or any amount you choose. NX2Vision is free to use.

**Personal experiment · source preview.** I made this for fun. I have no plans to maintain it and can’t promise fixes, compatibility updates, installation help or replies. Please keep extension questions out of the upstream trackers.

## Play together

Only the host needs a local build. Pick a game that supports local multiplayer. Keep the host in the foreground and connect everyone to the same trusted Wi-Fi network.

| Host | Invite a friend |
| --- | --- |
| [Apple Vision Pro](#build-on-your-mac) | Connect a physical controller. Open the gear above the game window and use the AirDrop button at the bottom. |
| [iPhone or iPad](sources/PhoneRoom/README.md) | Open the in-game gear and choose **Invite via AirDrop**. Use **Controllers & Displays** to manage players. |

1. Share one invitation per device. Each link works once and expires after five minutes. Up to seven guest phones can join.
2. Have each friend open their link in Safari and tap the large mint-green button. The guest page and visionOS controls are in Traditional Chinese. The iOS host menu follows the app language.
3. Press a button to identify a controller. Drag it to P1 through P8, or tap the controller and then a seat. Drag between occupied seats to swap. Close the panel to resume input, then enter the game's local multiplayer mode.
4. For TV play with an iPhone or iPad host, start Screen Mirroring in Control Center. Choose **Controller only** for anyone watching the TV. On Vision Pro, Apple’s **Mirror My View** shares the wearer’s view. Use the NX2Vision Safari stream for a fixed game picture.

**Vision Pro to a shared TV.** Try opening the invitation on an iPad, selecting **Low latency** for that guest and mirroring its screen to the TV from Control Center. Keep Safari open. This two-step setup can add delay and still needs an end-to-end test.

iPhone and iPad hosts detect an external game display automatically. New guests start in **Controller only** mode when that display is active or three guests already have video. You can change each guest’s setting independently.

**Eight seats are shared across all devices.** The game determines the actual player limit. One guest phone can supply touch controls and up to four standard controllers if Safari exposes them. Each guest can use the page’s **⋯** menu to adjust the layout, audio or fullscreen view.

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

## Privacy and performance

AirDrop delivers the invitation. WebRTC carries the game picture, audio and inputs over the LAN. The host shares only the game surface and audio. No camera, microphone or hand tracking is required. The initial page and signaling use local HTTP. Keep links private because anyone on the network with a link could join first.

Video targets 540p at up to 60 fps or 720p at up to 30 fps. Fullscreen falls back to the available browser area. More video streams increase host and network load.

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
- Development builds were installed on an M2 Vision Pro, iPhone and iPad mini. Automated tests covered seven simulated guests, the guest limit, paired inputs on P8, controller reassignment, disconnects and WebKit video and audio transport.
- Eight people playing together and independent motion in a real Joy-Con game still need hardware testing. No frame rate or latency is guaranteed.

Run `sh sources/VisionShell/Tests/manager.sh` to test seat assignment. After building, run `sh sources/VisionShell/Tests/loopback.sh` on a Mac with Wi-Fi. It uses generated frames, silent audio packets and simulated input. The host test expects a default 2D landscape layout. See the [build and controls guide](sources/VisionShell/README.md) for more details.

## Credits and scope

The native visionOS window, iPhone and iPad hosting, controller assignment and motion routing, local build adapters, audio recovery, invitation flow, streaming and Safari controls in this fork are by [@gydisme](https://github.com/gydisme), with AI-assisted development. They build on [NX2Apple](https://github.com/LNPANDY/NX2Apple) and [nxnative](https://github.com/seedds/nxnative). Thanks to their authors and contributors. This is an independent project.

[MIT License](LICENSE) · [Upstream and dependency notices](NOTICE)

## 繁體中文

**一台主機投上電視，AirDrop 邀朋友加入，拖曳手把就能分配玩家。**

從控制中心啟用螢幕鏡像。主機在齒輪選單替每台訪客選擇看手機串流或只當手把，一起看電視的人可以省下影音傳輸。

我只有一台 Vision Pro，想和身旁的朋友一起玩。即使多給他一支手把，他還是看不到遊戲畫面。於是我做了這個擴充，讓朋友用 iPhone 的 Safari 看畫面、聽聲音、一起操作。

現在也可以[用 iPhone 或 iPad 開房](sources/PhoneRoom/README.md)。主機與最多七台訪客共用 P1 到 P8，可拖曳換位、拆分或配對 Joy-Con。看同一台電視時可選「純手把」。實際人數依遊戲而定。要一人雙持，左手拿 Joy-Con L、右手拿 Joy-Con R，兩支都直接連到主機，在面板配成同一席。左右獨立體感需要系統提供兩組感測器。八人同時遊玩與真機雙持體感還需要實測。

這是 [@gydisme](https://github.com/gydisme) 出於興趣製作的非官方作品。只分享這次的原始碼快照，沒有持續維護計畫，不保證未來更新、修錯、版本相容性或個別技術支援。[建置與操作說明](sources/VisionShell/README.md)
