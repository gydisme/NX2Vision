# NX2Vision 使用與建置說明

由 [@gydisme](https://github.com/gydisme) 以興趣製作的非官方擴充。本次以 MIT 授權分享原始碼快照，沒有持續維護計畫，不保證更新、修錯或支援新版，也不提供個別安裝協助。

> 如果 NX2Vision 讓朋友拿出手機就能加入你那一局，歡迎小額贊助這個專案。
>
> **[☕ 用 PayPal 請 @gydisme 喝杯咖啡](https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ)**
>
> 單次自願贊助，建議 NT$100，也可自訂金額。NX2Vision 免費使用。

若尚未產生工程，請先看下方「本機重建」。介面主要使用繁體中文。

這是獨立的原生 visionOS 26+ 遊戲視窗。以共用 shell 的框架清單、對版的本機引擎與 build seed 重建 visionOS 遊戲框架。既有 iOS 工程、安裝包、遊戲和存檔不會被改寫。

## 開始使用

1. 在 Mac 開啟 `build-vision/project/NX2Vision.xcodeproj`，選 NX2Vision 及已配對的 Apple Vision Pro。確認 Xcode 的簽名與裝置，使用 Run。建置腳本預設只在本機產生未簽名版本。
2. 將實體遊戲手把連到 Vision Pro。遊戲庫會顯示連線狀態，P1 使用主機上的實體手把。訪客可選擇觸控或手機連接的手把。
3. 在遊戲庫點「選取 .img 遊玩」，選擇對應的 NX2Apple 遊戲映像。也可以將映像放在 App 的 `Documents/games/<Title ID>/romfs.img`，再開啟 App 點「開始遊戲」。使用已下載、可供本機讀取的完整映像，啟動時會比對標頭與索引。遊戲框架、映像及版本必須一致。額外資料放在同目錄的 `aoc/`，這份工程預設在原 Bundle ID 後加上 .vision，使用獨立資料區。此裝置上的存檔寫入 `save/`。
4. 進入遊戲後看電視上方的 P1 狀態，按鍵時會顯示主機讀到的按鍵名稱。若斷線請重新連接實體手把。主機沒有空手模式、畫面按鍵或手部追蹤要求。

## 電視與實體手把

遊戲在獨立的 16:9 視窗中。拖曳下方橫條調整遠近和位置，拖曳下角調整大小。電視上方可邀請朋友、分配 P1 到 P8 或離開遊戲。Vision Pro 版《節奏天國》啟動時使用主機模式，將外接手把對應到第 1 支，讓手機使用第 2 支。

### 聲音中斷

遊戲畫面正常但頭顯無聲時，先確認聲音輸出裝置，結束通話或語音助理後點電視上方的「恢復聲音」。此按鈕只重啟本機音訊輸出，保留當前遊戲及房間。若顯示暫不可用，請等其他 App 釋放音訊後再按。系統通知中斷結束或回到前景後，若音訊工作階段啟用失敗，會延遲重試至多兩次。Safari 上的朋友可用網頁的聲音按鈕及手機音量獨立控制收聽。

## 最多八人共玩

1. 遊戲中開啟「手把與畫面」（iOS 齒輪第一項 Controllers & Displays，Vision Pro 電視上方的齒輪）。按任一實體手把的遊戲鍵，對應列與座位短暫亮起。顯示的是遊戲映射後的按鍵。面板開啟時暫停傳入操作，遊戲時間可能繼續。
2. 拖曳來源到 P1–P8，或先點來源再點座位。拖曳兩個已入座的手把會互換，從待命區放到有人坐的座位會讓原手把回到待命。選中後點「待命」可清空座位。裝置的第一支實體手把預設接手觸控的位置，仍能手動讓觸控佔另一席。手動分配後，請自行替該裝置新增的手把選座。退出遊戲後不保留座位。
3. 透過 AirDrop 邀請同一 Wi-Fi 的朋友。每個連結限一台、一次、五分鐘。朋友用 Safari 開啟連結，點「加入遊戲」。再邀請下一台時重新分享，最多七台訪客裝置，所有裝置共用八席。每台手機可提供觸控及最多四支 Safari 提供的標準手把。配對後請逐支按鍵喚醒，瀏覽器未提供手把時只能使用觸控。
4. 例如手機主機觸控 P1、主機藍牙手把 P2、Safari A 連兩支手把 P3 和 P4。手機與平板可分配本機觸控，Vision Pro 本機只支援實體手把。選好後關閉管理面板，進入遊戲支援的本機多人模式。八席是管理介面的上限，實際能加入幾人由遊戲決定。
5. iPhone 或 iPad 從控制中心啟用螢幕鏡像輸出。Vision Pro 的系統鏡像會跟著視野轉動，固定遊戲畫面可透過 Safari 接收。iPhone 或 iPad 偵測到遊戲輸出至外接畫面時，新訪客預設使用純手把。已有三台訪客開啟串流時，新訪客也會使用純手把。可替每台訪客分別選低延遲、高畫質或純手把。

6. 請讓主機保持前景。手把分配涵蓋按鍵、搖桿及主機能取得的體感，震動沿用原生索引。不要開啟 DM_PAD_MERGE。網頁與協商使用區網 HTTP，只在可信任的網路分享連結。

### Vision Pro 與客廳電視

可以先試用 iPad 接收遊戲畫面，再由 iPad 投到電視。讓 iPad 用 Safari 開啟邀請，在 Vision Pro 將該台訪客設為「低延遲」。iPad 用控制中心的「螢幕鏡像輸出」投到電視，並讓 Safari 保持前景。一起看電視的其他訪客可設為「純手把」。如果 iPad 只負責顯示，可以把它的觸控來源移到待命。這條路徑尚待實機端到端驗證，兩段傳輸可能增加延遲。

### Joy-Con 操作

- 面板列出左右兩支時，把其中一支拖到另一支上，或選「配對 Joy-Con」，就能合用一席。
- 手動配對後選「拆分左右手把」。系統已合併時選「拆分按鍵與搖桿」。兩種操作都會讓左右兩支回到待命區，其他玩家留在原位。再各自拖到想要的座位，或點手把再點座位。只想用右手玩時，將右支拖到 P1，左支留在待命即可。這不會改變藍牙配對。
- 單支 Joy-Con 和設為 Joy-Con L 或 R 的觸控手把可選「橫握」或「直握」。一般實體手把使用 Pro 配置。
- 單支若只回報滑軌肩鍵，直握或手動合用時，面板會標示 SL 代替 L 或 R，SR 代替 ZL 或 ZR。系統合併的手把使用實體扳機。
- 綠色波形代表有收到體感。這次 iPhone 實測系統合併後可辨識 R 和 ZR，但系統沒有提供陀螺儀資料。系統合併後拆分只分配按鍵和搖桿。Safari 實體手把僅傳按鍵及搖桿。

### 手機手把

- 連線後自動跟隨 Vision Pro 上當前遊戲的觸控手把。沿用引擎的 2D／3D 排版、搖桿位置、大小和自訂按鍵，按手機的尺寸和安全區重新計算。3D 的右搖桿從右側空白處開始滑動。主機使用直接觸控模式時，手機仍用 2D 手把。
- 點上方「⋯」可選「跟隨主機」、2D 或 3D。點「調整按鍵」，拖動各鍵、方向鍵組和搖桿，調整整組按鍵大小和透明度。「↕」可移開工具列。「完成」儲存，「取消」放棄。操作面板期間該手機 輸入回正，遊戲繼續進行。
- 「還原主機設定」清除目前遊戲、目前橫直向的兩套手機排版和模式偏好。調整只存在該手機的 Safari，主機收到螢幕尺寸與安全邊界，不會收到自訂配置。房間使用區網 TCP 48627，主機 IP 改變、私密瀏覽或清除網站資料可能無法沿用上次的設定。
- 使用本機遊戲選單保存的模式。啟動參數取自 Documents/games/<Title ID>/env.txt、Vision Pro 本機觸控偏好、Documents/env.txt、內嵌框架 dm/env.txt 與遊戲 profile.tsv。支援 DM_TOUCH_SIZE、DM_TOUCH_STICK、兩者的 _PORTRAIT、DM_TOUCH_LAYOUT、DM_PROF_PAD_LAYOUT 和 DM_PAD_LAYOUT_PORTRAIT。修改檔案後重開遊戲。其他裝置的 iOS App 設定不會跨機自動匯入。

### 分享範圍與限制

- 房間只讀取遊戲 Metal 畫面及遊戲 PCM，沒有分享相機、麥克風、手部影像、其他視窗或系統選單。網頁及連線協商使用區網 HTTP，媒體與控制訊息經 WebRTC 傳輸。僅在可信任的網路使用，持有完整連結的人可先加入，請勿公開轉傳。
- 自動辨認 Wi-Fi 介面，優先使用 IPv4，沒有時會嘗試可用的 IPv6。若顯示已連線但沒有可分享位址，請等網路完成設定再試。AirDrop 只傳送邀請，遊戲仍需要各台裝置在同一個可互通的區網。無 STUN 或 TURN。訪客網路隔離、VPN、Safari 站點權限等可能阻擋連線。朋友點上方「⋯」切換低延遲（預設 960×540，最高 60 fps）或高畫質（1280×720，最高 30 fps），不影響主機解析度。全螢幕會保留觸控，瀏覽器不支援時以網頁可視範圍等比放大，可在 Safari 頁面選單隱藏工具列。傳輸使用H.264 加 24 kHz 單聲道。網路、Safari 與 M2 實機效能仍需量測。
- 七支手機同時連線及八人實機遊玩仍待驗證。

## 本機重建

在專案根目錄以 macOS zsh 使用已安裝 NX2Apple 隨附的 Python、XcodeGen 與 Xcode 的 visionOS SDK、Metal 工具鏈。完整流程需要所選遊戲對版的本機 FH、引擎和 shader seed，從已設定的 NX2Apple 資料夾讀取。

```sh
read -r "TITLE_ID?輸入已在本機建置的遊戲 Title ID: "
PY=/Applications/NX2Apple.app/Contents/Resources/python/bin/python3
"$PY" sources/VisionShell/build.py "$TITLE_ID"
"$PY" sources/VisionShell/verify.py
open build-vision/project/NX2Vision.xcodeproj
```

每次傳入要放進同一工程的所有 Title ID，以空格分開。只改 Swift 介面可用 `--stage-only` 沿用同一次本機編好的 visionOS 引擎與 shader。若更新 FH、引擎、shader 或輸入橋接程式，請重跑完整流程。換引擎前先將該遊戲的 `build-vision/<Title ID>` 移出建置目錄，保留可還原副本。

第一次建置由 rtc.py 下載並依上游 SwiftPM 的 SHA-256 核對 [LiveKitWebRTC 150.7871.10](https://github.com/livekit/webrtc-xcframework/releases/tag/150.7871.10)。使用本機 build-vision/deps/ 快取，只用其 WebRTC 用戶端，不需 LiveKit 帳號。手把和網頁的測試可額外執行下列指令。

```sh
sh sources/VisionShell/Tests/loopback.sh
sh sources/VisionShell/Tests/loopback.sh --portrait
```

此測試需要 Mac 的 WebKit、Metal 與 Wi-Fi 位址。預設只在 loopback 提供 HTTP 網頁，加上 --lan 可用本機 Wi-Fi IP 測試。以純色 Metal 測試畫面、靜音封包和模擬手把驗證傳輸，不會送出邀請。這無法替代頭戴裝置的熱插拔、遊戲或延遲測試。

此版本使用 SDR、60 fps 上限，遇到需要 temporal MetalFX 的路徑使用引擎的雙線性縮放。實機遊玩、按鍵延遲與八人操作仍須在 Vision Pro 驗證。詳細限制及來源見 [首頁](../../README.md)。
