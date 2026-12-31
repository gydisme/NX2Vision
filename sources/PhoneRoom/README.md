# Host a local two-player game on iPhone

One iPhone runs the game. A second iPhone joins in Safari with video, audio and controls. The game must already support two players on the same system. This is an experimental source snapshot by [@gydisme](https://github.com/gydisme), shared under the [MIT license](../../LICENSE) with no commitment to future updates or support.

## Play

1. Connect both phones to the same trusted Wi-Fi network. Keep the host app in the foreground.
2. On the host, open a game and tap the gear. Choose **Invite via AirDrop** and allow local network access. Send the link to one friend.
3. On the other phone, open the link in Safari and tap **加入遊戲**. Each invitation works once and expires after five minutes. Enter the game's local two-player mode.
4. Player 1 uses the host's controls. Player 2 can use touch or a compatible controller if Safari exposes it.

The original gear can still be dragged. There is no extra button over the gamepad.

| Gear | First item | Available actions |
| --- | --- | --- |
| Default | Invite via AirDrop | Open the system share sheet |
| Blue | Waiting for P2 | Share again, copy the invitation link or close the room |
| Green | P2 connected | Check controller status and the guest's stream setting, or disconnect P2 |

Canceling the share sheet keeps the invitation available. Joining closes the sheet. Leaving the game or moving the host app to the background closes the room.

On the guest phone, tap **⋯** in the web page to adjust controls, mute, enter fullscreen or select a stream preset. Low latency targets 540p at up to 60 fps. High quality targets 720p at up to 30 fps. The gear shows the selected preset. Actual performance varies. Fullscreen may be limited to the browser viewport.

The gear follows the ten languages in the NX2Apple host catalog and falls back to English. The Safari controls remain in Traditional Chinese.

**Use a private network.** AirDrop shares a one-time URL. The page and initial signaling use local HTTP. Anyone with the link and network access could join first. The stream and controls use WebRTC. Only the game's picture and audio are shared.

## Build

Use an Apple silicon Mac, full Xcode with the iOS SDK and Metal toolchain, and NX2Apple installed at `/Applications/NX2Apple.app`. Prepare your own games through NX2Apple first. The builder expects its shared iOS project, a matching installed engine and build seed for each title, and compatible NVN framework hosts (FH). All entries in the shared project must be compatible. The local test environment used NX2Apple for Mac 1.5.5, Xcode 27.3 and an iOS 26 deployment target.

From the repository root, run the following commands with a normal Python configuration. The builder uses the Python installation and XcodeGen supplied by NX2Apple.

```sh
PY=/Applications/NX2Apple.app/Contents/Resources/python/bin/python3
"$PY" sources/PhoneRoom/build.py &&
open build-phone/project/DmShell.xcodeproj
```

The builder copies each engine to `build-phone/`, adds the host adapters and verifies the original game sections. It downloads the pinned [LiveKitWebRTC](../VisionShell/rtc.py) archive, checks its SHA-256 digest, generates an isolated project and checks the unsigned app. It leaves the original frameworks and project in place. Run the build again from a fresh output directory after changing your library or engines.

**Keep the entire build directory private.** It includes local paths, device configuration, executable game data and shaders. Never commit or distribute it.

To install, select the DmShell scheme, your signing team and a paired iPhone in Xcode. The project inherits the local shell's bundle identifier. Running it on a phone with the same app identity can replace the existing installation. Back up saves before deploying. Keep the same team and identifier to reuse the existing data container. An installation with a separate identifier has its own data.

## Developer checks

```sh
"$PY" sources/PhoneRoom/Tests/localizations.py
# With a booted iOS simulator, set SIM to its UDID.
SIM="$SIM" sh sources/PhoneRoom/Tests/gear.sh
# After building the iPhone host, with Wi-Fi and the macOS WebRTC slice available.
sh sources/PhoneRoom/Tests/loopback.sh
```

The gear test uses a simulated game button and room state with a real UIKit menu and share sheet. It runs in English and Japanese. The WebKit test uses generated video, silent audio and simulated controller input. It defaults to the macOS WebRTC slice cached by the visionOS build. Otherwise set `RTC_MAC` to the pinned XCFramework's `macos-arm64_x86_64` directory. The default test profile should use a 2D landscape layout. Override `DM_PROFILE` to select another local profile.
