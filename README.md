# Desktop Cat 🐱

一隻坐喺你 Mac 桌面、陪你打字嘅橙色短尾虎斑貓。佢會跟住你撳嘅掣做動作，對眼仲會一路望住你個 cursor。

A little orange tabby that sits on your Mac desktop behind a tiny keyboard. It types along with you and its eyes follow your cursor.

![poses](docs/poses.png)

## 佢識做咩

| 你做咩 | 貓貓做咩 |
| --- | --- |
| 打字 | 用手拍鍵盤。貓貓同鍵盤都係對住你，所以你撳左手邊嘅掣，佢用佢自己嘅左手（即係你睇落右邊嗰隻） |
| 打得好快（每秒 6 下以上） | 眼發光、周圍閃閃，條短尾擺得快啲 |
| Enter | 跳起，開心笑 |
| Delete / Backspace | 瞇埋眼，用手抓頭 |
| Space | 兩隻手一齊拍 |
| Esc | 嚇親，毛都企埋 |
| Tab | 郁吓隻耳 |
| ⌘ + 任何掣 | 眨一隻眼 |
| ← → ↑ ↓ | 望去嗰個方向，側吓個頭 |
| 撳一下隻貓 | 開心，飄心心 |
| 45 秒冇打字 | 眼瞓 |
| 2 分鐘冇打字 | 瞓著，Zzz。再打字就會嚇醒 |
| 郁 mouse | 對眼跟住 cursor |
| Claude / Muse / Grok 有通知 | 彈起身，耳仔企起，望去右上角睇通知，頭頂出個對話框話你知係邊個（例如「Claude!」） |

### 飲水提示 💧

- 夠鐘（預設每 1 個鐘）會「叮」一聲，貓貓雙手攞起杯水，頭頂出「飲水喇 💧」，旁邊彈個小視窗。
- 揀 **150 / 250 / 350 ml**，貓貓就會飲水，頭頂飄「+250ml」。唔得閒可以揀「遲 10 分鐘再提我」。彈窗閂咗嘅話，撳一下貓貓會再開返。
- Menu bar：
  - **💧 今日飲咗 X / 2000 ml**：睇今日總數，撳落去可以隨時自己記一杯
  - **今日紀錄**：逐次幾點飲咗幾多，記錯可以取消最後一次
  - **提示飲水**：開關成個提示功能
  - **隔幾耐提一次**：30 分鐘、45 分鐘、1 個鐘、1.5 個鐘、2 個鐘
- 紀錄只儲喺你部 Mac（UserDefaults），每日自動由 0 開始。

### 起身郁動提示 🌈

- 夠鐘（預設每 1 個鐘）會「叮」一聲，貓貓一掌撥走個鍵盤，然後向 mon 中間行（喺右邊就向左，喺左邊就向右），伸個懶腰打個喊露，再嘔彩虹。
- 佢會一直嘔彩虹同叫你「起身郁吓啦！」，**撳一下貓貓**先會行返原位，鍵盤跌返落嚟，返回平時模式。
- 如果你已經離開咗電腦（貓貓瞓緊覺），就唔會提。
- Menu bar：**提示起身郁動**（開關）、**隔幾耐提一次**（30 分鐘至 2 個鐘）、**試吓起身動畫**。

### 通知提醒

App 會用同一個「輔助使用」權限，睇住右上角彈出嚟嘅通知，同埋 Dock icon 上面嘅紅色數字。如果通知入面（app 名、標題或者寄件人名）有 Claude、Muse 或者 Grok，貓貓就會有反應。所以無論係 Claude app 本身彈通知，定係 Telegram / Discord 入面叫 Claude、Muse、Grok 嘅 bot send 嘢嚟，都會觸發。

- Menu bar → **改提醒名單…** 可以加減名（用逗號分隔）。
- Menu bar → **試吓通知反應** 即刻睇效果。
- Menu bar → **有通知時提我** 可以成個功能熄咗佢。

限制：macOS 冇正式 API 畀其他 app 讀通知，所以要靠通知真係喺畫面彈出（或者 Dock 有紅色數字）。如果嗰個 app 嘅通知喺「系統設定 → 通知」設咗做「無」或者只放入通知中心唔彈 banner，又或者開咗勿擾模式，貓貓就唔會知。通知內容只會喺記憶體入面比對一次名，唔會記錄或者儲存。

隻貓可以拖去任何位置（會記住位置），預設永遠喺最上層。Menu bar 有個貓仔 icon，可以收埋/叫出隻貓、改大小（細/中/大）、開關置頂、開機自動啟動、離開。喺隻貓上面撳右掣都有同一個 menu。

## 私隱

App 只係睇「撳咗邊一類掣」（例如 Enter、Delete、左手邊嘅掣），**唔會讀你打咗咩字，唔會記錄、儲存或者傳送任何嘢**，亦都冇任何上網功能。可以睇 [`InputMonitor.swift`](Sources/DesktopCat/InputMonitor.swift) 同 [`KeyCategory.swift`](Sources/DesktopCat/KeyCategory.swift)。

## 安裝（最簡單：下載）

1. 下載 **[DesktopCat.zip](https://github.com/rayson1728/desktop-pet/releases/latest/download/DesktopCat.zip)**（永遠係最新版）。
2. 解壓得到 `Desktop Cat.app`，拉入「應用程式」(Applications)。
3. 因為 app 冇 Apple 簽名，第一次開要喺 Terminal 行：
   ```bash
   xattr -cr "/Applications/Desktop Cat.app"
   ```
   然後雙擊開啟。（或者喺 Finder 撳右掣 → 打開 → 打開。）
4. 第一次開會問你攞「輔助使用」(Accessibility) 權限：去 **系統設定 → 私隱與安全性 → 輔助使用**，剔返 **Desktop Cat**。剔完幾秒內貓貓就會開始跟你打字，唔使重開。

> 每次更新新版本之後，macOS 可能會當佢係新 app。如果貓貓唔再跟你打字，去「輔助使用」入面揀 Desktop Cat 撳「−」刪咗佢，再重新開 app 批多次就得。

## 自己 build

要 macOS 13 或以上，同 Xcode 15+（或者 Command Line Tools，有 Swift 5.9+）。

```bash
git clone https://github.com/rayson1728/desktop-pet.git
cd desktop-pet
scripts/build-app.sh          # Apple Silicon（例如 M2 Pro）
open "build/Desktop Cat.app"
```

想要 Intel + Apple Silicon 通用版：`UNIVERSAL=1 scripts/build-app.sh`。

開發時可以直接 `swift run`，不過咁樣權限會算落 Terminal 度，所以平時用都係建議用 `.app`。

預覽所有動作（輸出 PNG）：

```bash
swift run DesktopCat --snapshot previews
```

## 程式結構

| 檔案 | 做咩 |
| --- | --- |
| `App.swift` | 入口、menu bar、設定 |
| `PetWindow.swift` | 透明、冇邊、置頂嘅視窗，拖動同撳貓 |
| `InputMonitor.swift` | 全局鍵盤監察（只睇 key code） |
| `KeyCategory.swift` | 將 key code 分類 |
| `CatModel.swift` | 記住幾時發生咩事（打字、Enter、瞓覺…） |
| `CatRenderer.swift` | 用 SwiftUI Canvas 畫隻貓同所有動畫 |
| `Snapshot.swift` | 輸出每個動作嘅預覽圖 |

隻貓全部用 code 畫，冇用圖片。想改毛色，改 `CatRenderer.swift` 頂部嘅 `Palette` 就得。
