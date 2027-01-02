# Host on iPhone or iPad

One host runs a local multiplayer game. Up to 11 guests can join the host from a browser, including spectators. All devices share eight player seats, subject to the game’s own limit. This is an experimental source snapshot by [@gydisme](https://github.com/gydisme), shared under the [MIT license](../../LICENSE) with no commitment to future updates or support.

## Play

1. Keep the game in the foreground. Open the gear and choose **Invite a friend**. Send the same private link by AirDrop or Messages. Anyone with the link can enter until the room fills or you choose **Stop sharing**. Existing connections stay active.
2. Friends open the invitation in Safari, choose a nickname or keep the default and tap **Join game**. The counter includes the host. A guest can reconnect or a new friend can join when someone leaves.
3. Open **Controllers & Displays** on the host. Press a button to identify a device. Drag it to a seat, or tap a controller and then a seat. You can swap players or put a device on standby. While editing, input is suspended but the game clock may keep running.
4. The first physical controller on a device normally takes over its touch seat. You can give touch its own seat manually. After a manual assignment, place new controllers on that device yourself. Close the panel before entering the game’s multiplayer menu.

## Between rounds

Choose **Quit** to go back to the library. The room keeps current connections, seats and the pinned announcement. Guests see a waiting message. **Starting the next game automatically shares it with this group.** Open the people menu in the library and choose **End room** to disconnect everyone. Switching apps can still interrupt direct connections.

Hold and drag the floating chat button. Use the member list or chat settings to rename yourself. Send an announcement with the pin next to the text field. See the [0.5.0 controls](../../README.md#new-in-050).

## Controllers and displays

- Each guest phone can supply touch input and up to four standard gamepads exposed by Safari. Press a button on each to wake it. The web page’s **⋯** menu provides layout, audio and fullscreen controls.
- Drag one Joy-Con onto the other to pair them. Choose **Separate Joy-Con** for an app pair or **Split buttons and sticks** for a system pair. Both halves return to **Standby**. Drag each to any seat when ready. A single Joy-Con can switch between **Horizontal** and **Vertical**. See [buttons and motion](../../README.md#joy-con-and-motion).
- Enable **Screen Mirroring** in Control Center for a shared TV. The host chooses 480p, 540p (default), 720p or **Controller only**, and sets 15, 24, 30 (default) or 60 fps separately. Guests watching the same TV can choose **Controller only** to skip game audio and video.
- A guest without an assigned controller can watch. The host can move their own controllers to Standby. The chat button opens the conversation and member list without blocking other players. On desktop browsers use WASD for direction and right, down, up and left arrows for A, B, X and Y.
- **Remote play** uses an [HTTPS launcher](https://github.com/gydisme/NX2Vision-remote-play), PeerServer Cloud and STUN for direct WebRTC setup. Some networks block direct connections. There is no TURN relay. Choose **Switch to Wi-Fi only** and share the new link on the same trusted network for local HTTP setup. See [privacy and network details](../../README.md#how-connections-work).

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
