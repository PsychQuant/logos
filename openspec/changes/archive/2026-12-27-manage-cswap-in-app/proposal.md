## Why

需重新登入的帳號缺少直接入口。使用者希望在 Logos Switch 內完成 cswap 的操作，不必切換到其他終端機。

## What Changes

- 需要重新登入的列提供具名登入操作。選單列增加「管理」視窗，可新增帳號並使用 cswap 1.7.0 所有公開子指令。
- 以原生表單和專用互動區處理選擇、授權、提示與長時間工作。沿用原本的清單、試算與指定切換。
- 舊版僅允許三種背景查詢或切換的限制仍適用於原面板。管理視窗新增受限的互動指令，只有使用者明確選擇後才執行。

## Capabilities

### New Capabilities

- `cswap-management`: 在 App 內完成登入、管理、工作階段與 cswap 互動。

### Modified Capabilities

(none)

## Impact

- Affected specs: `cswap-management`
- Affected code:
  - Modified: `Sources/LogosBar/`, `Tests/LogosBarTests/`, `Package.swift`, `LogosBar-Info.plist`, `Makefile`, `Tools/build-switcher-installer.sh`, `README.md`, `.github/workflows/ci.yml`
- 沿用專案已有的 SwiftTerm。原版 Logos、其他專案及既有版本不變。
