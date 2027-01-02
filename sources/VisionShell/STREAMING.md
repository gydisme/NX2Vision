# How NX2Vision streams a room

The [NX2Vision app](../../README.md) runs on the host. [NX2Vision-remote-play](https://github.com/gydisme/NX2Vision-remote-play) is the small invitation launcher on GitHub Pages. Everyone can use the same website. Each room has its own invitation and its own host.

```mermaid
flowchart LR
    H["Host · iPhone / iPad / Vision Pro"]
    P["GitHub Pages · invitation page"]
    S["PeerServer Cloud · signaling"]
    B["Guest browser"]
    C["Another guest"]
    P -. "HTML and JS on join" .-> B
    H <-. "connection details" .-> S
    S <-. "connection details" .-> B
    H == "direct WebRTC" ==> B
    H == "separate WebRTC" ==> C
```

## From a link to a controller

1. [RoomServer.swift](App/RoomServer.swift) opens a room with PeerServer Cloud. The host shares a URL with the room ID and secret in its fragment. Keep it private. The [launcher](https://github.com/gydisme/NX2Vision-remote-play/blob/main/v6/join.js) reads the fragment and removes it from the visible address.
2. The host and guest exchange authenticated connection descriptions. STUN helps discover possible paths. WebRTC can select a local path when available. If no direct path works, the room has no media relay to fall back on. **Switch to Wi-Fi only** creates a new local invitation served over HTTP by the host. Use a trusted network.
3. For remote invitations the host sends [Controller.html](App/Controller.html) over a reliable data channel. The launcher checks its SHA-256 digest before running it. iPhone and iPad use a [variant of the same page](../PhoneRoom/project.py). Changes to either page must also update the launcher allowlist and its script policy before shipping a new host.
4. [Room.swift](App/Room.swift) keeps guest identity separate from [seat assignments](App/RoomProtocol.swift). Closing admission leaves established connections in the room. While the host adjusts seats, guests see a notice and controller input pauses. Opening chat alone leaves input active.

## What crosses the network

| Data | Path |
| --- | --- |
| Game video | [RoomPeer.m](App/RoomPeer.m) publishes a separate H.264 track per viewer. [RoomEncoder.h](App/RoomEncoder.h) can reuse a matching frame across compatible encoders. Each sender keeps separate timestamps, pacing and loss feedback. |
| Game audio | [RoomMedia.h](App/RoomMedia.h) encodes 20 ms mono blocks with Opus at a target of 48 kbps. Guests without a compatible decoder can use 24 kHz, 16-bit PCM. The browser plays the audio through Web Audio. |
| Controls | An unordered data channel carries input snapshots without retransmissions. New state supersedes stale input. |
| Chat | A dedicated ordered channel delivers messages via the host to current members. New guests receive no history. The host keeps the last 40 entries in memory. |

## Which part slows down?

GitHub Pages serves the [v6 launcher](https://github.com/gydisme/NX2Vision-remote-play/tree/main/v6) at join time. Older invitations still use their original entry point. A Pages or signaling outage can prevent new connections. Other people's rooms do not share your phone's video upload.

Each additional viewer in **your** room requires a separate stream. Controller-only guests are excluded from the media list. With no viewers, the host passes an empty list to the streaming bridge. Closing the game and returning to the library pauses media and game input. The room can carry chat and the current pin while waiting for the next game.

For two or more remote viewers, the host splits a target video budget of 1.80 Mbps at 15 fps, 2.88 Mbps at 24 fps or 3.60 Mbps at 30 or 60 fps. Confirmed LAN viewers are excluded from this budget. A single remote viewer uses normal WebRTC rate control. These targets exclude audio, transport overhead and retransmissions.

**Three remote viewers at 30 fps** share 3.60 Mbps of target video bandwidth. At the Opus target, audio adds 0.144 Mbps across three guests for about 3.74 Mbps combined. PCM adds 1.152 Mbps instead, for about 4.75 Mbps combined. These are estimates before transport overhead. Reusing encoded frames reduces encoding work but each viewer still needs a separate upload.

### Checking playback

The host sets a resolution ceiling and frame rate. If one viewer falls behind, its stream can adapt independently. The browser can request a small additional playback buffer during repeated stalls, then reduce it again after recovery. This can add delay. For a group on a shared TV, select **Controller only** on nearby phones.

Run `sh sources/VisionShell/Tests/loopback.sh --shared` after building. In a local test with generated video, three WebKit receivers at 480p and 24 fps received about 2.82 Mbps of combined video. The test also exercised 30 fps, a simulated drop to 360p for one viewer, recovery and departure. These numbers describe the test machine. Physical full rooms and mobile network performance still need validation.

## 中文摘要

[配對入口](https://github.com/gydisme/NX2Vision-remote-play/blob/main/README.zh-TW.md)由 GitHub Pages 提供，PeerServer 協助交換連線資訊，STUN 協助找出路徑。連線後，遊戲影音、按鍵與訊息由主機和每位訪客直接傳送。

多位訪客可重用相同的 H.264 編碼結果，但仍各用一路上傳。三台外網訪客在 30 fps 時，影像合計目標約 3.60 Mbps，加上三路 Opus 音訊約 3.74 Mbps。若三路皆用 PCM，則合計約 4.75 Mbps，均未計入傳輸開銷。多人走行動網路時可先試 480p、24 fps。一起看電視的人可改用純手把。
