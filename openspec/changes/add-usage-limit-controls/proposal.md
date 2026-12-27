## Why

使用者想從 Logos Switch 直接設定 cswap 的用量上限，並在帳號旁找到常用操作。目前「切換門檻」與「cswap 設定」分散在不同表單，快速面板看不到各帳號套用的門檻。

## What Changes

- 提供「用量上限」入口，整合共用、每週和個別帳號的自動切換門檻，顯示設定來源與實際套用值。
- 在帳號列加入常用操作，選定時預先帶入目前的帳號與組織。保留現有的登入、切換、管理表單與終端機功能。
- 只在使用者確認後以 cswap 儲存或還原單一設定。設定門檻不會啟用自動輪替或變更共用登入。

## Capabilities

### New Capabilities

- `switcher-usage-limits`: 顯示與調整用量切換門檻，從快速面板找到帳號操作。

### Modified Capabilities

(none)

## Impact

- Affected specs: switcher-usage-limits
- Affected code:
  - Modified: `Sources/LogosBar/`, `Tests/LogosBarTests/`, `README.md`, `LogosBar-Info.plist`, `.github/workflows/ci.yml`
