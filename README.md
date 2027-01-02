**English** · [繁體中文](README.zh-TW.md)

<p align="center">
  <img src="media/nx2vision-0.5.0/room.svg" width="100%" alt="NX2Vision 0.5.0 · New game. Same room. Host on iPhone, iPad or Apple Vision Pro.">
</p>

<p align="center">
  <a href="https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ"><img src="media/nx2vision-0.4.0/support.svg" width="304" alt="Support @gydisme with a one-time PayPal tip"></a><br>
  <strong><a href="https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ">Buy me a coffee</a></strong> · One-time tip · NT$100 or any amount
</p>

<p align="center">
  <a href="https://github.com/gydisme/NX2Vision/releases/tag/visionos-0.5.0"><b>Get the 0.5.0 source kit</b></a> &nbsp; · &nbsp;
  <a href="#play-together">Quick start</a> &nbsp; · &nbsp;
  <a href="#controllers--displays">See the controls</a> &nbsp; · &nbsp;
  <a href="#new-in-050">New in 0.5.0</a>
</p>

# NX2Vision

**Put the game on the TV. Send one link to the group. Drag a friend into the next round.**

I had one Vision Pro and a friend sitting next to me. I could hand them a controller, but they still couldn't see the game. Now they can open Safari, see the same game window, hear the audio and join in. An **iPhone or iPad can host the whole room** too.

| Around one TV | In different places | Between rounds |
| --- | --- | --- |
| Mirror an iPhone or iPad to the TV. AirDrop the link and turn each phone into a controller. | Send the same link in Messages. Friends can join from Wi-Fi or mobile data when a direct connection works. | Keep watching, chat or take a seat. The host can give up P1 and run the room without playing. |

**12 people in the room** means one host and up to 11 guest connections. **Eight player seats** are shared by all controllers. Each game sets its own player limit. One phone can supply more than one controller.

[What's new in 0.5.0](CHANGELOG.md#nx2vision-050) · [Build for iPhone or iPad](sources/PhoneRoom/README.md) · [Build for Vision Pro](#build-on-your-mac)

> **Free MIT source preview by [@gydisme](https://github.com/gydisme).** Only the host needs a local build. Guests join in a browser. This hobby project includes no games or ready-to-install app. I may fix bugs, but I can't promise updates or individual support. The NX2Apple team is welcome to integrate the changes under the MIT license.

## New in 0.5.0

**Quit a game without closing the room.** The [0.5.0 host](https://github.com/gydisme/NX2Vision/releases/tag/visionos-0.5.0) works with the [v6.0.1 invitation page](https://github.com/gydisme/NX2Vision-remote-play/releases/tag/v6.0.1). Install a new host build to get these controls. Guests use the full link from the host. The screenshots show simulated players in the iPad simulator and WebKit on a plain test background.

**Who plays next?** Rin pins “Alex plays next round.” Mika finishes the round on P2, Leo keeps both controllers, and Alex can watch until Rin moves a controller into P2.

| Pin the next turn | Check who’s watching |
| :---: | :---: |
| <img src="media/room-preview/host-chat.png" width="364" alt="Host chat with a pinned announcement, timestamps and a change to 540p at 24 fps"> | <img src="media/room-preview/host-members.png" width="364" alt="Rin can edit the host name. Leo holds P3 and P4 while Alex watches."> |

Type an announcement and tap the **pin** next to Send. Late arrivals see the current pin. New guests never receive the earlier chat. A timestamp appears beside each name, and the room reports changes to seats, resolution and frame rate.

### Make room for your thumbs

| Under the menu | Beside the face buttons |
| :---: | :---: |
| <img src="media/room-preview/en-controls.png" width="430" alt="Chat and room count below the menu"> | <img src="media/room-preview/en-moved.png" width="430" alt="Chat moved beside ABXY with the room counter"> |

**Hold the speech bubble, drag and release.** The button and count move together, settle clear of controls and fade when idle. On Vision Pro the chat button stays in the window toolbar.

| Members and seats | Name and floating messages |
| :---: | :---: |
| <img src="media/room-preview/en-members.png" width="364" alt="Mika is P2 and Alex is watching"> | <img src="media/room-preview/en-settings.png" width="364" alt="Name field, overlay switch, text size and four position choices"> |

**Change your name** in Chat → Members or Chat → Settings. Choose **Save name**. The host and guests can each hide floating messages, adjust their size and choose a corner without affecting anyone else.

### Same room, next game

<img src="media/room-preview/en-waiting.png" width="710" alt="The guest sees Host is switching games while the host picks another title">

**Quit** returns to the library and keeps the group, seats and announcement together. Game video, sound and controls pause while the host browses. **The next game is shared automatically.** To finish instead, choose **End room** in the library, under the people button on iPhone and iPad. Switching away from the app can interrupt the connection. Keep the host in the foreground.

The host sets resolution and frame rate. Guests choose **With video** or **Controller only** when video is available. If a connection repeatedly stalls, the browser can adjust its playback buffer. This can add a little delay.

## Controllers & Displays

Press a button to light up its row. Drag the controller to P1–P8 or tap the row and then a seat. Drop one seated controller onto another seat to swap players. Move a controller to **Standby** to let someone else take over.

| Four seats · two Joy-Con together | Five seats · one Joy-Con each |
| :---: | :---: |
| <img src="media/room-preview/host-paired.png" width="360" alt="Mika plays on touch, the host pairs two Joy-Con, Leo supplies two gamepads and Alex watches."> | <img src="media/room-preview/host-split.png" width="360" alt="The same iPad supplies separate left and right Joy-Con for P1 and P2. Mika moves to P3 and Leo's gamepads occupy P4 and P5."> |
| Mika watches the TV and uses touch for P1. The host plays P2 with both Joy-Con. Leo's phone supplies two gamepads for P3 and P4. | The same iPad now supplies two separate Joy-Con for P1 and P2. Mika and Leo's controllers move over. Alex watches without a seat. The host has lowered the frame rate to 24 fps. |

*The 0.5.0 iPad panel with simulated connections. The counter reads 4/12 in both examples because it counts the host and three guest devices.*

## Play together

**Upgrading from 0.4.0?** Rebuild the host with the [new source kit](https://github.com/gydisme/NX2Vision/releases/tag/visionos-0.5.0). Existing invitations still use their original launcher. Only a room on the new host stays open between games.

1. **Start a local multiplayer game.** Keep the host in the foreground. On iPhone or iPad, open the in-game gear and choose **Invite a friend**. On Vision Pro, use the gear above the window and choose the **AirDrop** invitation. Connect a physical controller to play locally on Vision Pro.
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
| Host resolution | 480p · **540p** · 720p · Controller only | The host sets the ceiling for all video. Controller only turns off game video and audio for the room. |
| Guest preference | With video · Controller only | Each guest can skip game video and audio when watching a shared TV. Guests cannot override the host’s ceiling. |
| Stream frame rate | 15 · 24 · **30** · 60 fps | One target for the whole room, controlled by the host. The default is 30 fps. |

For several remote viewers on a mobile uplink, try **480p at 24 fps**. Matching streams can reuse H.264 frames. Each viewer still uses upload bandwidth. Opus reduces audio traffic on compatible devices, with PCM as a fallback. Guests watching the same TV can choose **Controller only** to save bandwidth. Hosting 11 guests does not guarantee 11 smooth video feeds.

## How connections work

**[Streaming diagram and bandwidth example](sources/VisionShell/STREAMING.md)** · [NX2Vision-remote-play launcher](https://github.com/gydisme/NX2Vision-remote-play)

The shared website loads the invitation. Each viewer then receives a separate stream from their own room’s host.

- **Remote play.** [GitHub Pages](https://github.com/gydisme/NX2Vision-remote-play) serves a small launcher. PeerServer Cloud exchanges connection details. Google and Cloudflare STUN help discover direct paths, including local paths when available. The host supplies the controller page, which the launcher checks against approved hashes. Game video, audio, input and chat travel over direct WebRTC connections. There is no TURN relay.
- **Wi-Fi only.** Some carriers, NATs and firewalls block direct play. On the same trusted network, choose **Switch to Wi-Fi only** and share the new link. Local invitations use HTTP for the page and setup. The host can also fall back to local setup if the signaling service is unavailable.
- **Privacy.** Anyone with the link can join while the room has space. Keep the entire link private. Peers and connection services can learn network addresses. Everyone in the room sees nicknames and chat. The host shares game video and sound without capturing the camera, microphone or other windows.

## Build on your Mac

This is a developer preview. There is no ready-to-install app or game download. The visionOS interface is mainly in Traditional Chinese. The visionOS host and shared transport live in [sources/VisionShell](sources/VisionShell/). This branch keeps the upstream launcher sources for build inputs. Its Mac GUI does not add a Vision Pro destination.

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
- Earlier builds ran on an M2 Vision Pro, iPhone and iPad mini. Tests of 0.5.0 covered 50 game changes with 11 simulated guests, WebKit input, chat and three simultaneous video receivers. A Mac regression test reproduced a crash when restoring an older iOS shell and passed with the [upstream fix](https://github.com/LNPANDY/NX2Apple/pull/2022). Switching real games still needs on-device confirmation.
- Full rooms on physical devices, eight people playing together and independent motion in a real Joy-Con game still need hardware testing. No frame rate or latency is guaranteed.

Run `sh sources/VisionShell/Tests/manager.sh` to test seat assignment. After building, run `sh sources/VisionShell/Tests/loopback.sh` on a Mac with Wi-Fi. It uses generated frames, silent audio packets and simulated input. For the three-viewer test, add `--shared`. The host test expects a default 2D landscape layout. See the [build and controls guide](sources/VisionShell/README.md) for more details.

## Credits and scope

The native visionOS window, iPhone and iPad hosting, controller assignment and motion routing, local build adapters, audio recovery, invitation flow, streaming and Safari controls in this fork are by [@gydisme](https://github.com/gydisme), with AI-assisted development. They build on [NX2Apple](https://github.com/LNPANDY/NX2Apple) and [nxnative](https://github.com/seedds/nxnative). Thanks to their authors and contributors. This is an independent project.

[MIT License](LICENSE) · [Upstream and dependency notices](NOTICE)
