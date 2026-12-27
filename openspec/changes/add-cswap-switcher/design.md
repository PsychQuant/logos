## Context

Logos 的 AccountManager.setActive 只寫入本機選取狀態。Orca 在使用系統預設時會跟著 Claude Code 的登入，另存的 Orca 帳號有獨立設定目錄。使用者要從多個帳號中選出下一個共用登入，保留其他視窗的獨立設定。cswap 已提供切換與試算，Logos 的既有價值是多帳號比較、每週重置緊迫度和鍵盤操作。

## Goals / Non-Goals

**Goals**

- 在同一面板搜尋、比較、試算與明確切換共用登入。即使 Orca 未啟動也能使用。
- 清楚標示影響範圍，區分 cswap 回報的目前帳號、額度讀值與切換結果。
- 使用獨立的測試替身驗證整個流程。舊版應用程式與帳號資料維持原狀。

**Non-Goals**

- 不操作 Orca 的帳號、分頁或程序，不注入按鍵，不替使用者重新啟動工作階段。
- 不移轉帳號、不登入登出、不背景輪替、不讀寫憑證，不開發第二套終端機、閘道或 PDF 預覽。
- 不安裝常駐服務，也不要求修改其他專案或預先啟用 cswap 選單列。

## Decisions

### LogosBar 獨立啟動

新增 SwiftPM 執行目標 LogosBar、測試目標 LogosBarTests 及獨立封裝指令 make switcher-bundle。產物為 .build/Logos Switch.app，識別碼 app.getlogos.logos.switch，LSUIElement 與 LSMultipleInstancesProhibited 設為真。原本的 Logos 仍可單獨建置。直接在舊用量視窗加按鈕會混淆兩種帳號來源，還會啟動主程式與帳號清理流程。

用 NSStatusItem 和同一個可取得焦點的 NSPanel 呈現 SwiftUI 內容。快速鍵預設為 ⌃⌥⌘L，以系統註冊方式處理，不監看所有按鍵。衝突時仍可用選單列。搜尋支援別名、信箱、組織與編號，方向鍵移動焦點，Esc 關閉。只有明確啟動「切換共用登入」按鈕才會切換，搜尋欄按 Return 不會觸發。保留重新整理、試算建議與結束功能。

### CswapClient 限定指令與資料來源

單一可替換的 CswapClient 負責尋找執行檔、建立參數、解析第 1 版 JSON、管理子程序和統一錯誤。介面只提供列出帳號、試算和指定帳號切換。現有 cswap-connector 的 CswapCore 是另一個套件內部的唯讀目標，它尚未對外提供函式庫，也缺少組織識別與切換結果。採用 cswap 公開命令列格式，沿用既有測試資料的欄位慣例。

由目前使用者的主目錄下 .local/bin、/opt/homebrew/bin、/usr/local/bin 依序尋找可執行的 cswap。每次操作沿用同一路徑，以 Process 傳入獨立參數。禁止透過 shell 組字串、使用目前目錄尋找程式或繼承自訂 Claude 登入環境。子程序沿用真實 HOME，只提供必要的系統路徑、語系和暫存目錄等值，移除設定目錄、驗證與路由覆寫。標準輸入關閉，持續讀取輸出，錯誤輸出導向空裝置。執行與解碼都在主執行緒外。

### 用量排序與試算分開

僅使用 LogosUsage 的 UsageWindow、PlanUsage、UsageLevel 與 UsageSorting.weeklyRunway 計算顯示值與排序，不啟動該模組的帳號模型、鑰匙圈讀取或網路查詢。把 sevenDay 及 scoped 轉成 seven_day 與 weekly_scoped:模型名稱，五小時額度只供顯示。以同一個時間基準計算各每週區間的剩餘百分點除以距重置小時數，取最小值。值小的先排，已重置列排在有限值之後，無讀值列最後，同分保持 cswap 順序。若直接選第一名，反而容易選到即將用完的帳號。

### 共用登入切換與回讀

由單一狀態模型管理面板關閉與重開。重新整理合併重複請求，試算建議只適用於當下的帳號清單。更新清單時移除建議，忽略稍後才回來的舊結果。切換中禁止第二次切換，關閉面板不取消操作。使用者點選後，先重讀清單並比對帳號編號、信箱與組織識別碼。若目標改變就中止並更新清單，不依舊編號猜測。只有外部 cswap 能執行切換。執行完畢後再次讀取清單，依實際結果更新，從不自行重試或回切。

## Implementation Contract

| 動作 | 固定參數 | 成功判斷 |
| --- | --- | --- |
| 開啟面板或重新整理 | list --json | 結束碼 0，schemaVersion 為整數 1，accounts 為陣列，activeAccountNumber 與各列 active 一致，或都沒有目前帳號 |
| 主動試算 | auto --once --dry-run --json | 逐行解析事件。結束碼 0 且 switch 事件的 dryRun 為真、to.number 與 to.email 對應同一列才顯示建議。2 表示不必切換，3 表示無可用目標。其他錯誤只影響建議 |
| 指定切換 | switch N --json | N 為核對過的正整數，結束碼 0、版本正確、switched 為真且 to 的編號及信箱吻合，再由新清單核對作用中的完整身分。already-active 且回讀相符時只顯示原已使用 |

- 僅接受各自格式正確且沒有錯誤物件的結果，忽略額外欄位。帳號欄位為 number、email、organizationUuid、organizationName、alias、active、usageStatus、usage。組織識別碼可為空字串，身分欄位缺漏或編號重複時禁止切換。相同信箱以組織及編號辨識。
- 顯示 fiveHour、sevenDay、scoped 的 pct 已用比例與 resetsAt 的本地時間。只把 usageStatus 為 ok 且數值有效的資料視為可用，缺少時標明未知。找不到程式、清單為空、讀取失敗或版本不符，提供對應說明與重試。過期清單不可操作。
- 讀取與試算逾 30 秒顯示逾時並收回子程序。切換逾 30 秒顯示仍待確認，持續等待程序退出，不中斷寫入。切換命令失敗或回讀不符時顯示失敗或結果未確認，保留重新整理，不宣稱工具已同步。無論成功或失敗皆不記錄信箱、原始回應與憑證。
- 驗收採注入的假執行檔，檢查參數順序、子程序環境與操作次數。用固定時鐘驗證排序、模擬同信箱跨組織、編號重排、快速連點、試算無候選、回讀失敗與外部切換。不接觸真實帳號。執行 swift test 與獨立封裝檢查。

## Risks / Trade-offs

- 外部工具在兩次查詢之間移動帳號 → 切換前後各核對一次。cswap 的編號操作無法保證跨程序原子性，無法確認就顯示實際狀態並停止。
- cswap 自行處理用量查詢、快取與登入更新 → 限縮允許的指令，延伸 RedLineScopeTests 涵蓋 LogosBar。保留套件內直接寫入鑰匙圈的禁令。
- 已開啟的 Claude Code 可能延遲更新 → 面板只宣告「共用登入」的結果，提醒獨立帳號不受影響。Orca 維持系統預設即可，無須控制其設定。

## Migration Plan

先以獨立應用程式並存，沿用現有 cswap 帳號。使用者可隨時結束 Logos Switch，原有 Logos 仍可照常啟動。結束工具不會自動撤銷已完成的共用登入切換。如需復原，明確選回原帳號。
