## 1. 顯示修正

- [x] 1.1 依用量狀態決定顯示欄位，落實 Distinguish absent five-hour quotas from unavailable readings。以 UsageComparisonTests 驗證省略、空值、異常、零值、每週排序及登入失效。
- [x] 1.2 [after: 1.1] 在帳號列省略不適用的五小時欄並重排週額度，登入失效只留提示。以 PanelSmokeTests 驗證實際欄位與按鈕，並目視確認面板。

## 2. 發布及更新

- [x] 2.1 [after: 1.2] 建置 0.1.2（3），跑 Swift 測試與安裝程式驗證，將兩份成品送交 Apple 公證，解壓縮驗證簽章、Gatekeeper 和票證。
- [x] 2.2 [after: 2.1] 將已驗證的安裝與直接下載版發布到 GitHub Releases，更新本機說明和這台 Mac。以公開下載檔複驗 SHA-256、舊版下載、執行路徑與程式版本。
