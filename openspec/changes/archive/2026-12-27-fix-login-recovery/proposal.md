## Why

Logos Switch 0.2.0 在按下失效帳號時會直接用預設瀏覽器登入。若開到另一個帳號的視窗，關閉分頁後登入仍會等候回應，快速面板的其他操作也一直停用。

## Root Cause

帳號列直接執行帶有瀏覽器選項的登入，Claude Code 無法藉由信箱指定瀏覽器使用者。快速面板只看到管理操作正在執行，沒有取消該次登入的入口。管理視窗只送出終端機控制字元，登入程序不一定會處理該字元。

## What Changes

- 從帳號列進入時先選好帳號，預設使用手動連結，由使用者決定何時開始登入。
- 快速面板及管理視窗都可以回到或取消正在等候授權的登入。等程序退出後重新讀取帳號，允許改用正確的視窗重試。
- 只中斷這一次登入，保留既有帳號、共用登入及其他操作。

## Capabilities

### New Capabilities

- `cswap-login-recovery`: 選擇登入方式並從未完成的登入回到可操作狀態。

### Modified Capabilities

(none)

## Success Criteria

選擇帳號時不啟動登入，未選用預設瀏覽器時指令不含瀏覽器旗標。能在面板和管理視窗取消久候的登入，確認程序結束後才重試，過程不執行切換指令。

## Impact

- Affected specs: cswap-login-recovery
- Affected code:
  - Modified: `Sources/LogosBar/`, `Tests/LogosBarTests/`, `README.md`, `LogosBar-Info.plist`, `.github/workflows/ci.yml`
