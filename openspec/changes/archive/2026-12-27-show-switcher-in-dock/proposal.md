## Why

Logos Switch 只有選單列圖示，當選單列被隱藏、收合或已有太多項目時，使用者很難找回帳號面板和正在進行的登入。

## What Changes

- 執行期間在 Dock 顯示 Logos Switch 的既有圖示。保留選單列與全域快速鍵，安裝程式繼續隱藏自己的 Dock 圖示。
- 點選 Dock 圖示時找回已開啟或縮到最小的管理視窗。若沒有管理視窗就顯示帳號面板。再次點選保留表單與正在進行的登入。
- 補上前景應用程式的選單與操作說明。

## Capabilities

### New Capabilities

- `switcher-dock-access`: 讓使用者能從 Dock 找回 Logos Switch 的面板和視窗。

### Modified Capabilities

(none)

## Impact

- Affected specs: switcher-dock-access
- Affected code:
  - Modified: `LogosBar-Info.plist`, `Sources/LogosBar/`, `Sources/LogosBarInstaller/Installer.swift`, `Tests/LogosBarTests/`, `Tools/build-switcher-installer.sh`, `README.md`, `.github/workflows/ci.yml`
