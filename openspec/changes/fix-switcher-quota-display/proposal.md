## Problem

Logos Switch 0.1.1 在沒有五小時限制的帳號上仍保留空白計量條，登入失效時也只顯示未知。

## Root Cause

解碼時將 cswap 明確省略的區間、區間內沒有有效數值和整份用量失效都轉成空值。畫面無條件建立五小時欄位。

## Proposed Solution

保留欄位是否存在的資訊。確認週用量有效且沒有五小時區間時，省略整欄及替代文案。需要重新登入時顯示簡短狀態。其他不完整資料維持未知。

## Non-Goals

不修改帳號憑證、不改變排序公式或切換指令，不修改原版 Logos 或先前發布檔案。

## Success Criteria

驗證每週及各模型額度會填滿空間，實際回報 0% 的五小時用量仍可見。發布並安裝通過公證的 0.1.2（3）。

## Impact

- Affected specs: `cswap-switcher`
- Affected code:
  - Modified: `Sources/LogosBar/CswapList.swift`, `Sources/LogosBar/UsageComparison.swift`, `Sources/LogosBar/AccountList.swift`, `Tests/LogosBarTests/UsageComparisonTests.swift`, `Tests/LogosBarTests/PanelSmokeTests.swift`, `LogosBar-Info.plist`, `README.md`
