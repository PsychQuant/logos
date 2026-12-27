## 1. 獨立工具與憑證界線

- [x] 1.1 [P] 建立 LogosBar 獨立啟動所需的 SwiftPM 執行與測試目標，僅連結 LogosUsage 所需的既有套件模組。用 swift package describe 檢查依賴，並以 swift build --product LogosBar 與 swift build --product Logos 驗證兩者均可建置。
- [x] 1.2 [after: 1.1] 擴充 RedLineScopeTests，涵蓋「The shared bare Keychain entry is never mutated」的直接存取限制。以假原始碼證明新目標違規時測試會失敗，保留舊測試並執行 swift test --filter RedLineScopeTests。

## 2. cswap 介面與用量

- [x] 2.1 [P] 為「The switcher restricts external commands to cswap」先寫 CswapProcessTests，再實作 CswapClient 限定指令與資料來源。以假執行檔驗證三組參數、真實主目錄、移除登入覆寫、拒用目前目錄、非同步讀取、讀取逾時、切換逾時仍等待、錯誤訊息不含原始輸出與身分。
- [x] 2.2 [P] 為「Account list and usage comparison」建立第一版清單解碼器與搜尋。先以 CswapListTests 驗證空清單、無目前帳號、同信箱跨組織、別名與編號篩選、錯誤版本、重複編號及矛盾的使用中標記，再確認所有案例通過。
- [x] 2.3 [P] 為「Explicit recommendation preview」建立逐行事件解碼器。用 CswapPreviewTests 先重現再驗證試算回傳碼 0、2、3 與錯誤、未知附加欄位、缺少 dryRun、建議目標不符及多個衝突事件。所有案例都不得送出切換。
- [x] 2.4 [after: 2.2] 為「Weekly urgency and usage display」實作用量排序與試算分開的規則。以 UsageComparisonTests 的固定時間驗證原順序、每週與模型額度取最小值、同分、重置時間已過及缺值，規格範例必須排成 2、1、3、5、4。檢查五小時額度只顯示且不影響排序。

## 3. 切換流程與操作面板

- [x] 3.1 [after: 2.1, 2.2, 2.3] 以 SwitcherModelTests 先重現過期資料問題，完成「Deliberate shared login change」的切換前檢查。驗證重新整理合併、舊建議失效、忽略延遲回應、切換前讀取失敗、目標已啟用或編號重排時零次切換，連點與面板重開最多執行一次指定切換。
- [x] 3.2 [after: 3.1] 完成「Verified switch outcome」所需的共用登入切換與回讀。用 SwitchOutcomeTests 驗證已切換、原已使用、明確失敗、逾時後完成、回讀失敗、其他程序改變帳號與結果不符。檢查只回讀、不自動重試或回切。
- [x] 3.3 [after: 2.4, 3.2] 實作「Independent menu bar access」及同一個面板的鍵盤操作。以注入假資料的面板驗證選單列與快速鍵開關、快速鍵衝突、搜尋與方向鍵不切換、Esc 關閉、明確按鈕才切換。目視核對共用登入的影響範圍、五小時與每週已用比例、重置時間、建議與失敗狀態。
- [x] 3.4 [after: 3.3] 在 Makefile 和 LogosBar-Info.plist 增加獨立封裝，執行 make switcher-bundle，再用 plutil 與封裝內容檢查驗證應用程式識別碼、LSUIElement、單一執行個體及 LogosBar 主程式，確認既有 Logos 安裝路徑未變。

## 4. 驗收與使用說明

- [x] 4.1 [P] 執行 swift test，確認既有隔離、用量排序及建置目標檢查通過。以假執行檔驗收從打開面板、試算到切換及回讀的參數紀錄，確認未呼叫真實 cswap、未啟動 Orca、未改動既有 Logos 帳號。
- [x] 4.2 [P] 在 README.md 說明獨立建置與啟動、cswap 1.7.0 基準、共用登入與原視窗切換的差異。核對操作說明涵蓋 Orca 系統預設、獨立設定目錄、用量排序、快取延遲、未確認時重新整理及如何選回原帳號。
