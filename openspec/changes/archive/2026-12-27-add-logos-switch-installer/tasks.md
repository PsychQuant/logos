## 1. 驗證與安裝

- [x] 1.1 實作 Verified installer and application 的兩個 SwiftPM 目標與「同一團隊的兩層簽章」檢查。用 VerificationTests 驗證錯誤識別碼、版本、執行檔及簽章皆被拒絕，用 swift build --product LogosBarInstaller 確認可獨立建置。
- [x] 1.2 [after: 1.1] 以 InstallationTests 的臨時資料夾驗證 Safe destination and version selection，涵蓋首次安裝、沿用個人與共用位置、兩份、同名異物、連結、重裝及降版。只接受通過 1.1 驗證的來源和目標。
- [x] 1.3 [after: 1.2] 用 InstallationTests 驗證 Safe exchange and recovery，實作「原位置交換與回復」。驗證暫存檔損毀、停止失敗、檔案變動、啟動失敗、回復失敗和先前未執行的情況。

## 2. 使用者操作與封裝

- [x] 2.1 [after: 1.3] 將安裝流程接上 macOS 程序、安裝結果視窗與只驗證模式。用 RunningAppTests 和已有的切換測試驗證路徑不符、一般結束遭拒、切換中防止結束、啟動結果及不安裝的命令列行為。
- [x] 2.2 [after: 2.1] 實作 Local release packaging 與「本機封裝與持續整合」，提供版本化雙 ZIP、SHA-256、安裝程式及 CI 工作。以 make switcher-installer、CI 建置、簽章驗證、解壓縮比對及 actionlint 核對。
- [x] 2.3 [after: 2.2] 將本機安裝與正式發布前的公證步驟寫入 README。以隔離目錄測試正式簽章與遭修改的副本、執行 Swift 全套及面板測試，並確認舊下載、原版 Logos 和既有安裝未被更動。
