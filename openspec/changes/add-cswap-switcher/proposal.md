## Why

使用 Orca 開發時，在 Logos 視窗裡選帳號只會改變該視窗的登入。需要從多個帳號的額度與重置時間挑選下一個帳號時，使用者希望在同一處完成比較與切換，讓採用 Claude Code 系統預設登入的工具共用結果。

## What Changes

- 新增可單獨啟動的 macOS 選單列工具「Logos Switch」。點選圖示或按快速鍵即可搜尋帳號、比較五小時與每週用量，依帳號順序或重置緊迫度排列。
- 以本機 cswap 的帳號清單為準，顯示它試算的下一個帳號。排序只說明哪個帳號的額度較吃緊，試算與切換各自獨立。
- 使用者按下指定帳號的「切換共用登入」後，才由 cswap 更新預設登入。切換後重新查核，區分已切換、原本就使用該帳號、失敗與尚未確認。
- **BREAKING** 僅限新工具的明確切換動作，允許委託外部 cswap 改變共用登入。套件內各模組仍禁止直接寫入鑰匙圈。保留舊版 Logos 的視窗切換、唯讀用量視窗、帳號目錄與啟動方式。

## Capabilities

### New Capabilities

- `cswap-switcher`: 從選單列比較帳號、試算建議，並由使用者指定共用登入的切換目標。

### Modified Capabilities

- `account-credential-isolation`: 區隔舊版的本機選取與新工具委託 cswap 的操作，維持各模組直接存取憑證的限制。

## Impact

- Affected specs: `cswap-switcher`, `account-credential-isolation`
- Affected code:
  - New: `Sources/LogosBar/`, `Tests/LogosBarTests/`, `LogosBar-Info.plist`
  - Modified: `Package.swift`, `Makefile`, `Tests/LogoSwitchTests/RedLineScopeTests.swift`, `README.md`
- 沿用 `Sources/LogosUsage/UsageModels.swift`、`Sources/LogosUsage/UsageSorting.swift` 與 `Sources/LogosUsage/UsageLevel.swift` 的用量計算。外部相依為支援 JSON 格式第 1 版的 claude-swap，驗證基準為 1.7.0。
- 只有共用預設登入的工作階段會受影響。Orca 自行管理的帳號、獨立設定目錄和另行指定驗證方式的工具不在此範圍。既有程序可能稍後才讀到變更。
