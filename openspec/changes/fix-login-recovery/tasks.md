## 1. 登入與取消

- [x] 1.1 實作「先選擇再執行」與 Explicit sign-in method。以 PanelSmokeTests、CswapToolTests、ToolWorkspaceTests 和 CswapTerminalTests 驗證選取帳號不會開始登入、預設手動連結、明確選用瀏覽器、連結複製與失敗時保留手動選取。
- [x] 1.2 [after: 1.1] 在上述登入流程加入「取消與重試」與 Recover from an abandoned login。以等待輸入的假 cswap、原始輸入模式的終端機與隱藏視窗測試兩個取消入口、核對時取消、回讀、身分變動及重新登入，確認其他工作階段仍在執行。

## 2. 交付

- [x] 2.1 [after: 1.2] 更新說明與 0.2.1 版本，驗證 Swift、面板與互動測試和畫面，建置與公證安裝程式和 App，公開發布後驗證下載及本機更新。
