# Host on iPhone or iPad

One host runs a local multiplayer game. Up to seven guest phones can join in Safari. All devices share eight player seats, subject to the game’s own limit. This is an experimental source snapshot by [@gydisme](https://github.com/gydisme), shared under the [MIT license](../../LICENSE) with no commitment to future updates or support.

## Play

1. Connect everyone to the same private Wi-Fi. Keep the host app in the foreground. Open the game’s gear and choose **Invite via AirDrop**. Allow local network access.
2. Send a separate invitation to each phone. Each link works once within five minutes. The guest opens it in Safari and taps the large mint-green button. The web page is in Traditional Chinese.
3. Open **Controllers & Displays** on the host. Press a button to identify a device. Drag it to a seat, or tap a controller and then a seat. You can swap players or put a device on standby. While editing, input is suspended but the game clock may keep running.
4. The first physical controller on a device normally takes over its touch seat. You can give touch its own seat manually. After a manual assignment, place new controllers on that device yourself. Close the panel before entering the game’s multiplayer menu.

## Controllers and displays

- Each guest phone can supply touch input and up to four standard gamepads exposed by Safari. Press a button on each to wake it. The web page’s **⋯** menu provides layout, audio and fullscreen controls.
- In a controller’s mode menu, select Pro or a single Joy-Con side. For two independent controllers, open the left one’s menu and select **Pair with right Joy-Con**. Select **Separate Joy-Con** to split them. Use L + R for a combined device. See [motion limitations](../../README.md#joy-con-and-motion).
- For a shared TV, enable Screen Mirroring in Control Center. The host’s TV setting defaults new guests to **Controller only**, which stops video and audio for that phone. Once three guests are watching, additional guests also start in this mode. Choose a different mode for each guest as needed. Every controller on a phone shares its display mode.
- Low latency targets 540p at up to 60 fps. High quality targets 720p at up to 30 fps. Actual performance varies. Fullscreen may be limited to the browser viewport.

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

To install, select the DmShell scheme, your signing team and a paired iPhone or iPad in Xcode. The project inherits the local shell's bundle identifier. Running it on a phone with the same app identity can replace the existing installation. Back up saves before deploying. Keep the same team and identifier to reuse the existing data container. An installation with a separate identifier has its own data.

## Developer checks

```sh
"$PY" sources/PhoneRoom/Tests/localizations.py
# With a booted iOS simulator, set SIM to its UDID.
SIM="$SIM" sh sources/PhoneRoom/Tests/gear.sh
# After building the iOS host, with Wi-Fi and the macOS WebRTC slice available.
sh sources/PhoneRoom/Tests/loopback.sh
```

The gear test uses a simulated game button and room state with a real UIKit menu and share sheet. It runs in English and Japanese. The WebKit test uses generated video, silent audio and simulated controller input. It defaults to the macOS WebRTC slice cached by the visionOS build. Otherwise set `RTC_MAC` to the pinned XCFramework's `macos-arm64_x86_64` directory. The default test profile should use a 2D landscape layout. Override `DM_PROFILE` to select another local profile.
