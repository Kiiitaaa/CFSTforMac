<div align="center">
  <img src="docs/assets/app-icon.png" width="128" alt="CFSTforMac Icon" />
  <h1>CFSTforMac</h1>
  <p>原生 macOS CloudflareST 圖形介面工具 — Menu Bar 快捷測速與節點優選</p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+" />
    <img src="https://img.shields.io/badge/Arch-Universal%20(arm64%20%2B%20x86__64)-34C759?style=flat-square" alt="Universal arm64 + x86_64" />
    <img src="https://img.shields.io/badge/Swift-6%20%2F%20SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6 / SwiftUI" />
    <img src="https://img.shields.io/badge/CloudflareST-v2.3.5-F38020?style=flat-square&logo=cloudflare&logoColor=white" alt="CloudflareST v2.3.5" />
    <img src="https://img.shields.io/badge/License-GPL--3.0-blue?style=flat-square" alt="GPL-3.0" />
  </p>
</div>

---

## 核心功能

- **Menu Bar 常駐快捷面板**：常駐於 macOS 選單列（`LSUIElement`），採用雙欄即時進度顯示（延遲測速 / 下載測速），測完即時呈現 Top 3 優選節點卡片與地區碼標籤，支援一鍵複製最優 IP。
- **主視窗四頁籤控制台**：使用原生 `NavigationSplitView` 打造「測速與結果」、「預設管理」、「歷史紀錄」與「核心與設定」四大模組，支援可展開的歷史測速明細紀錄。
- **完整 CLI 參數對接與預設引擎**：完整對應 `cfst` 核心參數，內建「快速優選」、「串流影音」、「高速下載」三組情境預設，並提供空白自訂模式（`PresetDraft`）、即時 CLI 指令預覽與常用參數速查表。
- **雙層核心與線上更新**：內建 Universal（`arm64 + x86_64`）`cfst v2.3.5` 封包保底核心，同時支援於應用內一鍵檢查 GitHub Release 核心更新（自動匹配 `darwin_arm64` / `darwin_amd64` 並回退保底）與官方 IPv4 / IPv6 CIDR 清單線上更新、自訂清單管理。
- **原生體驗整合**：支援繁體中文 / 簡體中文 / English 三語切換、跟隨系統 / 淺色 / 深色外觀模式、登入時啟動（`SMAppService`）以及測速完成系統通知。

---

## 介面預覽

### Menu Bar 彈出面板

<p align="center">
  <img src="docs/assets/screenshot-menubar.png" width="340" alt="Menu Bar 彈出面板" />
</p>

### 主視窗 — 測速與結果

<p align="center">
  <img src="docs/assets/screenshot-dashboard.png" alt="主視窗測速與結果" />
</p>

### 預設管理與參數速查

<p align="center">
  <img src="docs/assets/screenshot-presets.png" alt="預設管理與參數速查" />
</p>

### 核心與設定

<p align="center">
  <img src="docs/assets/screenshot-settings.png" alt="核心與設定" />
</p>

---

## 下載與安裝

1. 前往 [Releases 頁面](https://github.com/Kiiitaaa/CFSTforMac/releases) 下載最新版本的 `CFSTforMac-v0.1.0-Universal.dmg`（支援 **Apple Silicon** 與 **Intel Mac**，需求系統為 **macOS 14.0 Sonoma 或更新版本**）。
2. 開啟 `.dmg` 映像檔，將 `CFSTforMac.app` 拖入 `Applications` 資料夾。
3. **首次開啟提醒（Gatekeeper）**：由於本專案為獨立開源發佈、未使用付費 Apple Developer ID 公證，若首次開啟時遇到系統提示「無法驗證開發者」或「已損毀」，請於終端機執行以下指令移除隔離屬性後再開啟：

```bash
xattr -cr /Applications/CFSTforMac.app
```

---

## 從原始碼編譯

### 環境需求
- macOS 14.0+（建議使用 Xcode 16+ / Swift 6）

### 編譯方式
- **Xcode 圖形介面**：雙擊打開 `CFSTforMac/CFSTforMac.xcodeproj`，按下 `Cmd + R` 即可建置並執行。
- **終端機建置 Universal Release 版本**：

```bash
xcodebuild -project CFSTforMac/CFSTforMac.xcodeproj \
  -scheme CFSTforMac \
  -configuration Release \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  build
```

---

## 致謝與授權

- 本專案測速核心基於 [XIU2/CloudflareSpeedTest](https://github.com/XIU2/CloudflareSpeedTest) 建置，並遵循其 **GNU General Public License v3.0** 開源條款。
- Developed with Google Gemini / Powered by Gemini 4 Neon.
- 授權條款詳見 [LICENSE](LICENSE)（GPL-3.0）。
