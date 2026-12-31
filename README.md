# NX2Vision

**One Vision Pro. An iPhone for Player 2.**
An unofficial visionOS and iPhone extension for NX2Apple by [@gydisme](https://github.com/gydisme) · [繁體中文說明](sources/VisionShell/README.md)

I wanted to play with someone sitting next to me. With a headset on, even handing them a second controller left one question. How would they see the game?

NX2Vision gives the second player a view of the game in Safari, with audio and touch controls. The host runs a native visionOS window and uses a physical controller. The guest needs an iPhone on the same Wi-Fi and an invitation. Only the host needs a local build.

**Personal experiment · source snapshot · no ongoing support.** I made this for fun. I have no plans to maintain it, and I can’t promise fixes, compatibility updates, installation help, or replies to issues and pull requests. Please keep extension-specific questions out of the upstream trackers.

## Choose a host

| Host | How to invite Player 2 |
| --- | --- |
| Apple Vision Pro | Use **AirDrop 邀請** in the game window. See the [visionOS build](#build-on-your-mac). |
| iPhone | Open the game’s gear menu and choose **Invite via AirDrop**. See the [iPhone build and controls](sources/PhoneRoom/README.md). |

The guest only needs Safari on an iPhone. Both options support one guest.

## Play on Vision Pro

1. Pair a physical controller with Apple Vision Pro. Open a locally built title that supports two players on the same system. Position and resize the game window.
2. Choose **AirDrop 邀請**. Send the invitation to one friend. The link expires in five minutes and works once.
3. On the iPhone, open the link in Safari and tap **加入遊戲**. Enter the game's local two-player mode. The guest can use touch controls or a standard controller if Safari exposes one.
4. In **⋯**, the guest can adjust the layout, mute audio, or switch between 540p at up to 60 fps and 720p at up to 30 fps. Fullscreen falls back to the available browser area when necessary.

AirDrop delivers the invitation. WebRTC carries the stream and controls over the LAN. The host shares the game surface and game audio. No camera, microphone, hand tracking or separate pairing service is required. Keep the host active.

**Use a trusted private Wi-Fi network.** The initial page and signaling use local HTTP. Someone who gets the link could join before your friend. Keep it private and close the room when finished. Local network access and direct device-to-device communication must be allowed.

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

In Xcode, select your own signing team and paired headset. The generated bundle identifier adds `.vision` to your local iOS identifier, so it uses a separate data container. Choose a unique identifier if necessary. Run the app, then select your matching local image with **選取 .img 遊玩**. The build accepts multiple space-separated IDs if their host layouts agree. If you change engine versions, move the previous build directory aside and rebuild.

## What has been tested

- Based on [NX2Apple 1.5.9](https://github.com/LNPANDY/NX2Apple/commit/8d13f1071af87a2a6fd60fc5b91427953b451b43). The local test setup used NX2Apple for Mac 1.5.5, Xcode 27.3 and a matching installed engine. The deployment target is visionOS 26. Other combinations may need changes.
- Earlier development builds ran on an M2 Vision Pro. A guest connected and sent controls from a phone. The final source snapshot has been checked with an unsigned visionOS build and synthetic WebKit tests on Mac.
- Two-player input across a full game, audio recovery, latency on a real network and other headsets still need testing. Frame rates are targets. A single-player game stays single-player.

After building, run `sh sources/VisionShell/Tests/loopback.sh` on a Mac with Wi-Fi. It uses generated frames, silent audio packets and simulated input. The host test expects a default 2D landscape layout. See the [build and controls guide](sources/VisionShell/README.md) for more details.

## Credits and scope

The native visionOS window, iPhone hosting, local build adapters, audio recovery, invitation flow, streaming and Safari controls in this fork are by [@gydisme](https://github.com/gydisme), with AI-assisted development. They build on [NX2Apple](https://github.com/LNPANDY/NX2Apple) and [nxnative](https://github.com/seedds/nxnative). Thanks to their authors and contributors. This is an independent project.

[MIT License](LICENSE) · [Upstream and dependency notices](NOTICE)

## 繁體中文

我只有一台 Vision Pro，但想和坐在旁邊的朋友一起玩。所以我做了這個擴充，讓朋友用 iPhone 的 Safari 看到同一局畫面、聽到聲音，還能當第二位玩家。主機使用實體手把，雙方須連上同一個可信任的 Wi-Fi，遊戲本身也要支援本機雙人。

也可以[用 iPhone 開房](sources/PhoneRoom/README.md)，從遊戲齒輪第一項送出 AirDrop 邀請，朋友用另一支 iPhone 的 Safari 加入。主機齒輪跟隨 App 語言，朋友端網頁維持繁體中文。

這是 [@gydisme](https://github.com/gydisme) 出於興趣製作的非官方作品。只分享這次的原始碼快照，沒有持續維護計畫，不保證未來更新、修錯、版本相容性或個別技術支援。[建置與操作說明](sources/VisionShell/README.md)
