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

1. [RoomServer.swift](App/RoomServer.swift) opens a room with PeerServer Cloud. The host shares a URL with the room ID and secret in its fragment. Keep it private. The [launcher](https://github.com/gydisme/NX2Vision-remote-play/blob/main/join.js) reads the fragment and removes it from the visible address.
2. The host and guest exchange authenticated connection descriptions. STUN helps discover possible paths. WebRTC can select a local path when available. If no direct path works, the room has no media relay to fall back on. **Switch to Wi-Fi only** creates a new local invitation served over HTTP by the host. Use a trusted network.
3. For remote invitations the host sends [Controller.html](App/Controller.html) over a reliable data channel. The launcher checks its SHA-256 digest before running it. iPhone and iPad use a [variant of the same page](../PhoneRoom/project.py). Changes to either page must also update the launcher allowlist and its script policy before shipping a new host.
4. [Room.swift](App/Room.swift) keeps guest identity separate from [seat assignments](App/RoomProtocol.swift). Closing admission leaves established connections in the room. While the host adjusts seats, guests see a notice and controller input pauses. Opening chat alone leaves input active.

## What crosses the network

| Data | Path |
| --- | --- |
| Game video | [RoomPeer.m](App/RoomPeer.m) takes Metal frames and publishes a separate H.264 WebRTC track to each viewer. |
| Game audio | Mono 24 kHz, 16-bit PCM in numbered 20 ms blocks. The browser schedules playback through Web Audio. |
| Controls | An unordered data channel carries input snapshots without retransmissions. New state supersedes stale input. |
| Chat | A dedicated ordered channel delivers messages via the host to current members. New guests receive no history. The host keeps the last 40 entries in memory. |

## Which part slows down?

The v5 launcher files total about 14.5 kB before compression. GitHub Pages handles those files at join time. A Pages or signaling outage can prevent new connections. Other people's rooms do not share your phone's video upload.

Each additional viewer in **your** room requires a separate stream. Controller-only guests are excluded from the media list. With no viewers, the host passes an empty list to the streaming bridge. Muting a guest's browser silences playback and does not turn off transmission.

For two or more remote viewers, the host splits a target video budget of 1.80 Mbps at 15 fps, 2.88 Mbps at 24 fps or 3.60 Mbps at 30 or 60 fps. Confirmed LAN viewers are excluded from this budget. A single remote viewer uses normal WebRTC rate control. These targets exclude audio, transport overhead and retransmissions.

**Example.** Three remote viewers at 30 fps each get about 1.20 Mbps of video budget. Uncompressed audio adds roughly 0.384 Mbps per viewer, for about 4.75 Mbps total before overhead. More viewers can lower detail and increase encoding work. For a shared TV, switch nearby guests to **Controller only**. For a busy uplink try **480p / 24 fps**.

A Mac loopback test with generated motion and three simulated remote 480p viewers measured 6.02 Mbps of combined video before budgeting and 3.61 Mbps after, close to 30 fps. This measures payload under test conditions. Actual carrier performance and a full room of physical devices remain unverified.

## 中文摘要

[共用入口](https://github.com/gydisme/NX2Vision-remote-play)只負責載入網頁。PeerServer 協助交換連線資訊，STUN 協助找到路徑。連上後，每台訪客都直接和自己房間的主機通訊。遊戲畫面、聲音、手把與聊天都不經 GitHub Pages 轉送。

同一房間內，多一台看畫面的裝置就多一路串流。三台外網訪客在 30 fps 時，影像合計目標約 3.60 Mbps，另加三路原始音訊約 1.15 Mbps，尚未計入網路傳輸開銷。看同一台電視時可改「純手把」。多人走行動網路，可先試 480p、24 fps。
