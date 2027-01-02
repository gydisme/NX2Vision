[English](README.md) · **繁體中文**

# NX2Vision

**客廳只有一台電視，手把卻可以人手一支。**

最早我只有一台 Vision Pro。朋友就坐在旁邊，就算把手把遞給他，他也看不到我眼前的遊戲。現在我把連結傳給他，他用 Safari 就能看到同一個遊戲視窗，聽到聲音，還能直接加入。

**iPhone、iPad、Apple Vision Pro 都能開房。** 主機需要自行建置，朋友只要開瀏覽器。

[取得 0.5.0 原始碼](https://github.com/gydisme/NX2Vision/releases/tag/visionos-0.5.0) · [查看新版介面](#新版介面) · [開始共玩](#開始共玩) · [用 PayPal 請我喝杯咖啡](https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ)

| 朋友都在客廳 | 朋友在外地 | 有人想接手 |
| --- | --- | --- |
| iPhone 或 iPad 鏡像到電視，用 AirDrop 把連結傳給朋友。大家看同一台電視，手機當手把。 | 把同一條連結傳到群組。只要網路允許直連，朋友就能透過 Wi-Fi 或行動網路一起玩。 | 讓朋友先旁觀，下一局再把他的手把拖進空位。主機可以讓出 P1，專心安排座位。 |

**一間房最多 12 人，最多 8 席可操作。** 人數包含主機和最多 11 個訪客連線。一支手機可以接多支手把，實際能玩幾人仍取決於遊戲。

## 新版介面

### 下一局換誰上場？

Mika 正在玩 P2，Alex 想接手。主機把「下一局換 Alex 上場」釘在聊天室，晚點進來的人也看得到。點開成員頁就能確認座位，Leo 的兩支手把分別操作 P3、P4，Alex 還在旁觀。

| 釘選公告與對話時間 | 成員、暱稱與座位 |
| :---: | :---: |
| <img src="media/room-preview/zh-chat.png" width="364" alt="上方釘選下一局換 Alex 上場，下方顯示時間與串流設定變更"> | <img src="media/room-preview/zh-members.png" width="364" alt="Mika 可以改名，Leo 操作兩席，Alex 旁觀"> |

- **主機發公告**　輸入文字後，按傳送鍵旁的圖釘。點公告旁的取消釘選鍵即可移除。新訪客看得到目前的公告，收不到先前的聊天紀錄。
- **主機與訪客改名**　按聊天鈕，切到「成員」或聊天齒輪，輸入名字後按「儲存暱稱」。改名不會換座位。
- **查看設定變更**　聊天室會顯示訊息時間、座位調整和畫質變更。主機打字時，其他人可以繼續操作。

> **0.5.0 已提供原始碼。** 主機請用[新版原始碼](https://github.com/gydisme/NX2Vision/releases/tag/visionos-0.5.0)重新建置，搭配 [Remote Play v6.0.1 入口](https://github.com/gydisme/NX2Vision-remote-play/releases/tag/v6.0.1)。朋友仍然只要開啟你傳的完整連結。本頁截圖使用 iPad 模擬器和 WebKit，成員為示例資料，深色背景為測試畫面。

### 聊天鈕擋到畫面，就把它移開

| 拖曳前 | 拖曳後 |
| :---: | :---: |
| <img src="media/room-preview/zh-controls.png" width="430" alt="聊天鈕在選單下方"> | <img src="media/room-preview/zh-moved.png" width="430" alt="聊天鈕和人數移到右下方，避開 ABXY"> |

長按聊天鈕再拖曳，人數會一起移動。放手時按鈕會避開手把按鍵，閒置時自動淡化。Vision Pro 的聊天鈕位於視窗工具列。

| 每個人自己調整浮動訊息 | 主機切換遊戲時的等待提示 |
| :---: | :---: |
| <img src="media/room-preview/zh-settings.png" width="364" alt="修改暱稱、開關浮動訊息、調整字級及顯示角落"> | <img src="media/room-preview/zh-waiting.png" width="364" alt="主機正在換遊戲，訪客留在原房間"> |

- **想少一點干擾**　聊天齒輪可以關閉浮動訊息、調整字級或選擇顯示角落。每個人只改自己的畫面。
- **想換一款遊戲**　主機按「退出遊戲」回到遊戲庫，訪客會看見等待提示。影音與操作暫停，房間、座位及公告保留。**下一款遊戲會自動分享給原班人馬。** 要散團，請在遊戲庫按「結束房間」，iPhone 和 iPad 可從人像選單找到。
- **想減少卡頓**　由主機設定解析度和幀率。主機允許影像時，訪客可選擇接收影音或只當手把。播放反覆停頓時，接收端會嘗試調整緩衝，可能增加少許延遲。

## 手把與畫面

| 兩支合用 · 四席 | 左右分開 · 五席 |
| :---: | :---: |
| <img src="media/room-preview/host-paired.png" width="364" alt="Rin 用左右 Joy-Con 共用 P2，Mika 用觸控，Leo 的手機接兩支手把"> | <img src="media/room-preview/host-split.png" width="364" alt="Rin 把左右 Joy-Con 分給 P1 和 P2，Mika 和 Leo 的手把排到後面"> |

這兩張是新版主機的英文介面。左圖的 Rin 用一對 Joy-Con 操作 P2。右圖把**同一台 iPad** 的兩支 Joy-Con 分給兩個人，Mika 和 Leo 的座位跟著調整。兩張都是 4/12，因為計數器看的是連進房間的裝置，座位可以比裝置多。

## 開始共玩

從 0.4.0 升級時請重新建置主機。舊連結仍能使用原入口，只有新版主機能在換遊戲時保留房間。

1. **開房**　在 iPhone 或 iPad 的遊戲齒輪選「邀請朋友」。Vision Pro 從視窗上方齒輪選「AirDrop 邀請」，本機遊玩需實體手把。
2. **傳送同一條私人連結**　訪客用 Safari 開啟，輸入暱稱或保留預設值，按「加入遊戲」。房間有空位就可再加入。「停止分享」會阻止新訪客，已連線的人可以留下。
3. **排座位**　進入「手把與畫面」，按一下實體按鍵辨識來源。拖到 P1～P8，或點選手把再點座位。拖到已有人使用的座位可交換，移回待命即可換人。主機調整時訪客會看到提示，關閉面板後恢復操作。
4. **看電視或自己的螢幕**　iPhone、iPad 可從控制中心選「螢幕鏡像輸出」。Vision Pro 的系統鏡像會跟著視線移動，朋友想看固定遊戲視窗時，請從 Safari 開共玩連結。

手機訪客可用觸控，瀏覽器若有辨識到實體手把，最多可接四支。各按一次按鍵啟用。電腦可用 **W A S D** 控制方向，**→ ↓ ↑ ←** 依序對應 **A B X Y**。全螢幕依瀏覽器支援而定。

### Joy-Con 與體感

- 系統列出左右兩支時，把一支拖到另一支即可合用。分開後兩支都會先待命，再自行拖到座位。
- 系統只列出一組時，可以拆分按鍵和搖桿。這只改變 App 裡的操作分配，不影響藍牙配對。拆出的兩半沒有獨立體感。
- 單支可切換橫握、直握。當系統只提供 SL、SR 時，面板會標示肩鍵替代方式。一般手把採用 Pro 配置。
- 綠色波形表示收到體感資料。系統沒提供陀螺儀時，切換握法也無法啟用。Safari 接的實體手把只能傳按鍵與搖桿。

### 0.5.0 串流設定

| 項目 | 選項 |
| --- | --- |
| 主機解析度上限 | 480p、540p（預設）、720p 或全房純手把 |
| 訪客偏好 | 主機允許時可選有畫面或純手把，純手把不接收影音 |
| 全房幀率 | 15、24、30、60 fps，預設 30 fps |

相同設定的串流可以共用 H.264 編碼結果。音訊優先採用 Opus，不相容時退回 PCM。每位觀看者各用一路上傳。多人走行動網路時，先試 **480p、24 fps**。看同一台電視的人選純手把，可以減少主機上傳量。能容納 11 位訪客，不代表能同時流暢傳送 11 路畫面。

## 連線與隱私

[串流架構與頻寬試算](sources/VisionShell/STREAMING.md) · [遠端入口與訪客操作指南](https://github.com/gydisme/NX2Vision-remote-play/blob/main/README.zh-TW.md)

GitHub Pages 提供邀請入口，PeerServer Cloud 協助交換連線資訊，Google 和 Cloudflare 的 STUN 協助尋找直連路徑。訪客頁由主機傳送，入口會驗證頁面摘要。遊戲影音、操作與聊天透過 WebRTC 直連，每位觀看者各用一路傳輸，沒有 TURN 中繼。

請私下傳送完整連結。持有連結的人在有空位時就能加入，對方與連線服務可能得知網路位址。主機只分享遊戲畫面與聲音，不擷取其他視窗、相機或麥克風。若網路阻擋直連，雙方在同一個可信任的 Wi-Fi 時可改傳區網邀請。區網頁面與配對使用 HTTP，主機請保持在前景。

## 在 Mac 上建置

[iPhone 與 iPad 建置指南](sources/PhoneRoom/README.md) · [Vision Pro 建置與操作指南](sources/VisionShell/README.md)

這是原始碼預覽，沒有現成安裝包、遊戲、金鑰或韌體。Vision Pro 需要 Apple 晶片 Mac、完整 Xcode、visionOS SDK、Metal 工具鏈，以及安裝在 `/Applications/NX2Apple.app` 的 NX2Apple。先在本機成功建置相容的 iOS 遊戲，保留共用工程、原生 NVN 框架、相符引擎和建置種子。Mac 啟動器沒有新增 Vision Pro 目的地。

從原始碼根目錄執行以下指令，選擇本機遊戲庫裡的一個 ID。

```sh
PY=/Applications/NX2Apple.app/Contents/Resources/python/bin/python3
cut -f1 "$HOME/Library/Application Support/NX2Apple/shell/project/frameworks.txt"
printf '本機遊戲 ID：'
read -r TITLE_ID
"$PY" sources/VisionShell/build.py "$TITLE_ID" &&
"$PY" sources/VisionShell/verify.py &&
open build-vision/project/NX2Vision.xcodeproj
```

建置工具會將相符引擎複製到 `build-vision/`，套用 visionOS 調整、編譯著色器，並下載及驗證 [LiveKitWebRTC 150.7871.10](https://github.com/livekit/webrtc-xcframework/releases/tag/150.7871.10)。請勿公開建置產物。

在 Xcode 選自己的簽名團隊與已配對的頭顯。預設識別碼會在 iOS 識別碼後加上 `.vision`，使用獨立資料容器。執行後，從遊戲庫選擇對應的本機映像檔。若多款遊戲的主機配置相符，可一次指定多個 ID。更換引擎時請先移走舊建置目錄。

### 測試範圍

原始碼基於 [NX2Apple 1.5.9](https://github.com/LNPANDY/NX2Apple/commit/8d13f1071af87a2a6fd60fc5b91427953b451b43)。本機測試使用 Mac 版 1.5.5、Xcode 27.3 與相符引擎，目標為 visionOS 26。早期版本曾在 M2 Vision Pro、iPhone 和 iPad mini 執行。0.5.0 測試涵蓋 11 位模擬訪客、50 次換遊戲，以及三路 WebKit 串流。舊版 iOS 框架換遊戲崩潰已在 Mac 重現，採用[上游修正](https://github.com/LNPANDY/NX2Apple/pull/2022)後通過回歸測試，仍待實機遊玩確認。滿房實機、八人同玩及雙 Joy-Con 獨立體感仍待實測。

## 支持這個興趣作品

如果你們今晚少找了一支手把，多了一個朋友上場，歡迎 **[用 PayPal 請 @gydisme 喝杯咖啡](https://www.paypal.com/ncp/payment/TY3G9Z2WJR2JJ)**。單次 NT$100，也可以自訂金額。

[@gydisme](https://github.com/gydisme) 在 [NX2Apple](https://github.com/LNPANDY/NX2Apple) 和 [nxnative](https://github.com/seedds/nxnative) 上加入 visionOS 視窗、iPhone 與 iPad 開房、手把分配、體感路由、音訊恢復、建置工具、串流及瀏覽器操作，開發過程使用 AI 協助。感謝上游作者與貢獻者。

這是獨立的 MIT 興趣作品，未來可能修正錯誤，不保證長期更新或個別支援。歡迎上游團隊依授權整合。

[MIT 授權](LICENSE) · [上游與相依套件聲明](NOTICE)
