## Why

Logos Switch 需要可重複使用的 macOS 安裝程式，讓新使用者直接安裝，舊使用者在原位置更新並保留設定。未能確認簽署者、版本或啟動結果時，使用者仍要能使用原有的版本。

## What Changes

- 建置「安裝 Logos Switch.app」並內含獨立簽章的 Logos Switch。兩者使用同一 Developer ID 團隊和對應的應用程式識別碼。
- 支援個人與共用安裝位置、同版本重開、拒絕降版、更新失敗回復和可辨識的錯誤訊息。
- 產生可驗證的本機版本檔、安裝程式與直接下載的壓縮檔、SHA-256 校驗檔。CI 以模擬簽章檢查封裝。
- 保留舊版 Logos 和已提供的 Logos Switch 0.1.0 檔案。這次只建置與驗證，公開發布與更新使用者電腦均不在範圍內。

## Capabilities

### New Capabilities

- `switcher-installer`: 驗證內含程式、選擇安裝位置、交換版本、檢查啟動和回復舊版。

### Modified Capabilities

(none)

## Impact

- Affected specs: `switcher-installer`
- Affected code:
  - New: `Sources/LogosBarInstaller/`, `Tests/LogosBarInstallerTests/`, `Tools/build-switcher-installer.sh`
  - Modified: `Package.swift`, `LogosBar-Info.plist`, `Makefile`, `Sources/LogosBar/LogosBarApp.swift`, `Sources/LogosBar/MenuBarController.swift`, `.github/workflows/ci.yml`, `README.md`
