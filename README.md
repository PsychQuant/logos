# Logos

## Logos Switch（macOS 帳號切換工具）

用 Logos Switch 比較多個 Claude Code 帳號的用量，並透過 `cswap` 切換**共用的預設登入**。原版 Logos 的 `⌘K` 只切換目前視窗的帳號。兩個程式可以分開使用。

**搭配 Orca** 時，請將 Claude 帳號設為「系統預設」（System default）。Orca 自行管理的帳號和使用獨立設定目錄（`CLAUDE_CONFIG_DIR`）的工作階段不會跟著切換。

### 安裝與更新

需要 Apple Silicon 與 macOS 15 以上版本。請先安裝 [claude-swap](https://github.com/realiti4/claude-swap)，登入及執行 Claude Code 也需要本機的 Claude Code。Logos Switch 以 `cswap` 1.7.0 的 JSON 格式第 1 版為準，依序尋找 `~/.local/bin/cswap`、`/opt/homebrew/bin/cswap`、`/usr/local/bin/cswap`。

**[下載「安裝 Logos Switch」](https://github.com/PsychQuant/logos/releases/download/logos-switch-v0.2.2/Install-Logos-Switch-0.2.2.zip)** · [只下載 App](https://github.com/PsychQuant/logos/releases/download/logos-switch-v0.2.2/Logos-Switch-0.2.2.zip) · [SHA-256 校驗檔](https://github.com/PsychQuant/logos/releases/download/logos-switch-v0.2.2/SHA256SUMS)

[0.2.2（建置編號 6）](https://github.com/PsychQuant/logos/releases/tag/logos-switch-v0.2.2) 的安裝程式和 App 均已使用 Developer ID 簽署、通過 Apple 公證並附加票證。舊版 [0.2.1](https://github.com/PsychQuant/logos/releases/tag/logos-switch-v0.2.1)、[0.2.0](https://github.com/PsychQuant/logos/releases/tag/logos-switch-v0.2.0)、[0.1.2](https://github.com/PsychQuant/logos/releases/tag/logos-switch-v0.1.2) 與 [0.1.1](https://github.com/PsychQuant/logos/releases/tag/logos-switch-v0.1.1) 仍可下載。

解壓縮後，開啟「安裝 Logos Switch.app」。首次安裝放在個人的「應用程式」資料夾（`~/Applications`），已有一份正式簽署的 App 時沿用原位置。同版重開只會啟動現有 App。

**從 Dock 找回視窗**　Logos Switch 執行時會在 Dock 顯示圖示。點一下即可回到已開啟或縮到最小的管理視窗，接續登入或編輯表單。沒有開啟管理視窗時，會顯示帳號面板。關閉視窗後程式會繼續執行。要結束程式，請先完成或取消進行中的操作，再按 `⌘Q`。

更新前請先結束管理視窗中的工作，等候帳號切換完成。安裝程式會確認身分與版本，準備好完整新版後才要求舊版正常結束。更新不會變更偏好設定、`cswap` 帳號或原版 `Logos.app`。新版啟動失敗會嘗試回復舊版，若無法安全回復，請保留視窗中顯示的備份資料夾。

以下情況會停止安裝。

- 兩個「應用程式」資料夾都有同名副本，或另一個位置有執行中的副本。請先確認要保留的位置。
- 同名檔案身分不符、是符號連結、屬於臨時簽章的開發版，或已安裝的版本較新。安裝程式不會覆蓋它。若之前手動放入 0.1.0 開發版，可先確認來源、結束並移到其他資料夾保留，再開啟安裝程式。
- 無法寫入原位置或舊版無法結束。安裝程式不會要求提高權限或強制結束。

### 本機建置與發行準備

開發時在專案根目錄執行下列指令，可獨立建置並啟動臨時簽章版，不需要 Logos 主程式。

```bash
make switcher-bundle
open ".build/Logos Switch.app"
```

具備專案 Developer ID Application 憑證時，執行 `make switcher-installer`，產物位於 `.build/switcher-release/0.3.0-7/`。該指令會一併封裝 SwiftTerm 資源和授權文件，分別簽署 App 和安裝程式，核對兩個 ZIP，並保留既有版本目錄。發行新內容時請同步調整 `LogosBar-Info.plist` 的版本和建置編號。CI 執行 `make switcher-installer-ci`，只驗證封裝，臨時簽章不能用來取代已安裝的 App。

在產物目錄內可執行以下檢查，不會啟動安裝。校驗檔包含兩個 ZIP，請將兩者放在同一目錄。

```bash
shasum -a 256 -c SHA256SUMS
"安裝 Logos Switch.app/Contents/MacOS/LogosBarInstaller" --verify-only
```

本機建置與 CI 不會上傳檔案。取得發布授權後，依 [Apple 公證流程](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) 在獨立目錄處理發行副本。

1. 先用 `xcrun notarytool submit` 提交獨立 App 的 ZIP。取得 Accepted 後，對獨立 App 與安裝程式內的同一份 App 執行 `xcrun stapler staple`，核對兩份內容及外層簽章。
2. 重新封裝安裝程式送交公證，取得 Accepted 後對安裝程式附加票證。用 `ditto -c -k --sequesterRsrc --keepParent` 建立兩份最終 ZIP，重新計算 SHA-256。
3. 解壓縮後，對安裝程式、內含 App 和獨立 App 執行 `codesign --verify --deep --strict`、`xcrun stapler validate` 和 `spctl --assess --type execute`，並執行上面的 `--verify-only`。發布後從公開連結重新下載核對，保留舊版連結與校驗值。

### 選擇帳號

1. **開啟面板**可按 `⌃⌥⌘L`、點選單列的循環箭頭，或從「視窗」選單選「顯示帳號面板」。按 `Esc` 收起面板。
2. **搜尋帳號**可用別名、信箱、組織或編號。輸入 `#7` 只會顯示第 7 號帳號。按 `↑`、`↓` 移動焦點，搜尋時按 Return 不會切換。
3. **比較用量**時，可查看五小時與每週的已用比例和重置時間。「帳號順序」沿用 `cswap` 的排列。「重置緊迫度」以每週剩餘額度除以距重置的小時數，越少越靠前。整體與個別模型的每週額度取最吃緊的一項，五小時用量不影響排序。
4. **試算建議**會讓 `cswap` 依設定推薦帳號。按「查看建議帳號」只會篩選清單。核對編號、信箱和組織後，按該列的「切換共用登入」才會變更登入。

若 `cswap` 回報有效的每週用量且未列出五小時限制，面板會省略整個五小時欄位。仍有限制但缺少數值時顯示「未知」，實際用量為 0% 時照常顯示。

切換後，已開啟的工具可能因快取而稍晚更新。若顯示「切換仍在進行」，請先等候。若顯示「切換結果尚未確認」，按 `⌘R` 重新整理，查看面板頂端的「共用登入」。

結束 Logos Switch 不會自動還原。要換回原帳號，請在原帳號那一列再按「切換共用登入」。

### 用量上限與帳號操作（0.3.0 起）

按 `⌃⌥⌘L`，選「用量上限」，或在「管理」搜尋「上限」、「切換門檻」或 `threshold`。這裡設定的是 cswap 自動輪替時評估切換帳號的**已用百分比**。儲存設定不會自行開啟輪替、切換共用登入或提高 Claude 方案額度。

| 設定 | 可用範圍 | 套用方式 |
| --- | --- | --- |
| 共用上限 | 40–99.9% | 沒有個別設定的帳號沿用此值。 |
| 個別上限 | 40–99.9% | 指定帳號優先使用此值，可還原為共用上限。 |
| 每週上限 | 50–99.9% | 另設時優先套用至所有帳號的週額度與納入輪替的模型週額度，未另設時各自沿用個別或共用上限。 |

例如共用設為 90%、某帳號設為 80%，該帳號預設在五小時或每週用量達 80% 時評估切換。另設每週 95% 後，五小時仍用 80%，每週改用 95%。只有週額度的帳號此時只看 95%。

按「調整」輸入百分比，或選擇還原設定，再按「儲存」並確認。每次只修改一項，App 會重新讀取 cswap 的實際設定。若看到無法核對的提示，請先按「重新整理」。按「自動輪替…」可先試算，實際切換還會考慮其他帳號的可用額度與切換間隔。

每個帳號旁的「⋯」提供上限、優先順序、別名、暫停或恢復輪替、重新登入、指定帳號執行 Claude Code、遠端控制、Claude Desktop、資料夾對應、編號管理和匯出。選取後會先帶入帳號，確認表單再執行。

管理視窗也能搜尋 \`cswap threshold\` 等指令和 \`ls\`、\`rm\`、\`update\` 等別名。搜尋只會篩選操作，不會執行指令或帶入貼上的參數。

### 登入與管理 cswap

- **重新登入**　按帳號列的「重新登入」會開啟已選好帳號的表單。確認信箱和組織，選好登入方式，再按「開始登入」。需要單一登入時可勾選 SSO。完成後 App 會重新讀取用量，不會另行執行帳號切換。
- **手動開啟連結（預設）**　按「複製登入連結」，在正確的瀏覽器使用者視窗或私密視窗貼上網址，完成授權後將授權碼貼回管理視窗的互動區，按 Return。若尚未出現完整連結，請稍後再試，或選取連結按 `⌘C`。確定預設瀏覽器已登入正確帳號時，也能選「預設瀏覽器」。
- **開錯視窗或關掉授權分頁**　按 `⌃⌥⌘L`，選「回到登入」接續操作，或按「取消登入」。管理視窗也有「取消登入」。若登入程序仍在等候，兩秒後可按「再次取消登入」。程式結束並重新讀取清單後，按「重新選擇登入方式」再開始，使用新連結。先前的授權分頁可以關閉。
- **加入帳號**　尚無帳號時可直接按「新增登入」，或從「管理」選擇「新增登入」。若已登入 Claude Code，可選「加入目前帳號」。
- **其他操作**　在「管理」搜尋中文名稱或指令，可使用 `cswap` 1.7.0 的 32 個公開子指令、查詢版本及調整 17 項設定。帳號、額度、輪替、工作階段、資料和工具各有操作表單。匯出、覆寫、刪除等操作會先顯示影響，預設按鈕為「取消」。

互動提示會出現在管理視窗。密碼與金鑰只在 `cswap` 提示時輸入。按「中斷（Ctrl-C）」可要求停止長時間工作，等程序結束後再繼續。Logos Switch 不儲存終端機內容，亦未開放 `--debug` 記錄選項。

「cswap 選單列」是另一個可選工具，需安裝 `claude-swap[menubar]`。一般登入和切換不需要這個套件。Logos Switch 不會自動安裝常駐服務或開啟自動輪替。

### 驗證面板

登入 macOS 桌面後，可分別執行下列測試。測試用模擬帳號與測試用執行檔操作隱藏視窗，涵蓋快速切換、重新登入、管理表單、取消確認及互動式終端機。若 Xcode 未安裝原版 Logos 所需的 Metal 編譯工具，可在 `swift test` 後加上 `--build-system native`。

```bash
LOGOS_SWITCH_UI=1 swift test --filter PanelSmokeTests
LOGOS_SWITCH_TERMINAL_UI=1 swift test --filter CswapTerminalTests
```

## Logos 主程式

> Native macOS app that hosts Claude Code with auto-recovery, multi-account, and zero render tearing.

**Status**: Sub-plans A + B + D complete ✅ — real `claude` CLI runs in native Mac terminal pane, with 5-rule auto-handle intercepting permission/rate-limit/trust prompts.

![Logos with auto-handle armed](docs/screenshots/auto-handle-live.png)

See [design doc](docs/design/2026-05-25-logos-design.md), [sub-plan A](docs/superpowers/plans/2026-05-25-app-shell-foundation.md), [sub-plan B](docs/superpowers/plans/2026-05-25-swiftterm-claude-host.md), [sub-plan D](docs/superpowers/plans/2026-05-25-auto-handle.md), [sub-plan C.1](docs/superpowers/plans/2026-05-25-renderer-rewrite-c1-fork-harness.md) (partial — see [PR #1](https://github.com/PsychQuant/logos/pull/1)).

**Working name**: `Logos` (λόγος — word, reason, rational order). Trademark validation pending.

## Why this exists

Claude Code is powerful but **leaks pain** at the seams:
- Stuck on `Press "keep going" to retry` when rate-limited and you stepped away
- Render flickering as tool calls redraw the terminal
- One terminal, one account — switching accounts is `claude logout && claude login`
- PDF / file output requires alt-tabbing to a separate viewer
- VS Code terminal is shared real-estate with everything else; xterm.js inherits all of the above

Existing solutions (Ghostty, Wave, Warp, VS Code terminal, Cursor agent) each fix **one** of these. None are designed **for Claude Code specifically**. Logos is.

## Architecture in one paragraph

VS Code-like shell (activity bar + file explorer + main area with PDF live-render + bottom terminal panel + status bar). The terminal panel hosts the `claude` CLI as a subprocess via a forked SwiftTerm with a rewritten frame-rate renderer (zero tearing). A stream-tee parses the PTY output to trigger auto-recovery (rate-limit retry, trust-prompt approval, MCP permission rules) and updates the status bar (account, cost, tokens, auto-handle armed/fired). Multi-account via Keychain Services with quick switcher. File explorer + viewer are read-only — editing stays in your real IDE.

## What this is NOT

- ❌ A code editor (no LSP, no IntelliSense — use VS Code/Cursor)
- ❌ A general terminal emulator (designed for `claude`, not for `vim` / `htop`)
- ❌ A Claude API chat client (hosts the CLI, not the API)
- ❌ Cross-platform (macOS only, native Swift)

## Sister project

[`claude-code-logos`](https://github.com/...../claude-code-logos) — plugin marketplace under the same Logos brand. Different repo, same philosophy: science-backed improvements to Claude Code.

## Repo status

**Sub-plan A — App shell foundation: COMPLETE ✅**
**Sub-plan B — SwiftTerm + claude subprocess: COMPLETE ✅**
**Sub-plan C.1 — SwiftTerm fork + capture/replay harness: COMPLETE ✅** (merged)
**Sub-plan D — Auto-handle: COMPLETE ✅**
**Sub-plan E + E.2 — Multi-account: COMPLETE ✅** (real Keychain swap working — see [retrospective](docs/sub-plan-e-retrospective.md) for E.2 architecture)
**Sub-plan F — File explorer + viewer: COMPLETE ✅** (Highlightr code viewer, Markdown render, file tree sidebar, ⌘O Open Workspace)
**Sub-plan G — PDF live render: COMPLETE ✅** (PDFKit + FSEvents watcher + BuildPipeline + WorkspaceConfig YAML)
**Sub-plan H — Settings UI: COMPLETE ✅** (6 tabs wired: General/Terminal/Auto-handle/Accounts/Live preview/Advanced; persistence to `~/Library/Application Support/Logos/*.json`)

- Launchable native macOS app with VS Code-like layout (activity bar + sidebar + main area top/bottom + status bar)
- **Real `claude` CLI runs as PTY subprocess in terminal pane** (SwiftTerm 1.13, theme `Menlo 13pt` dark `#1e1e1e` / `#d4d4d4`)
- **5-rule auto-handle**: rate-limit "keep going", trust folder, trust files, Bash permission, Press Enter — all auto-approved per-rule with 5s cooldown + runaway-disable (3 fires in 30s → rule auto-disables, status bar turns yellow)
- `--dangerously-skip-permissions` removed; claude asks normally, `AutoHandleEngine` answers per-rule
- **Multi-account with per-account credential isolation** (⌘K opens switcher sheet). Each account spawns `claude` with its own `CLAUDE_CONFIG_DIR` / `CLAUDE_SECURESTORAGE_CONFIG_DIR` (`~/.logos/accounts/<id>/.claude`), so claude stores that account's credentials in its **own** per-directory Keychain item (`Claude Code-credentials-<hash>`). Switching accounts is pure local state — Logos never writes the shared system Keychain entry, which eliminates the macOS 26 "找不到鑰匙圈" reset-dialog risk ([#12](https://github.com/PsychQuant/logos/issues/12), follow-up to [#3](https://github.com/PsychQuant/logos/issues/3)). Accounts without a per-directory credential are surfaced as "needs login" in the switcher; authenticate by running `claude login` under that account. A one-time, non-destructive migration marks existing accounts needs-reauth and leaves the bare `Claude Code-credentials` entry untouched so plain-terminal `claude` keeps working.
- Drag-resize between all panes with persistence (UserDefaults)
- Multi-tab Settings stub (⌘,)
- **113 unit tests passing** in 24 suites (covers all models + services across A/B/D/E/F/G/H)
- **File explorer**: multi-root workspace tree in sidebar — one collapsible section per root folder (DisclosureGroup recursive), so a VS Code multi-root `.code-workspace` renders all its folders in file order ([#96](https://github.com/PsychQuant/logos/issues/96)); hidden-files toggle, honors `files.exclude` from both a `.code-workspace`'s workspace-level `settings` and each folder's `.vscode/settings.json` — merged the VS Code way (folder overrides workspace per key, including un-hiding via `false`) — so the tree hides the same entries VS Code hides ([#97](https://github.com/PsychQuant/logos/issues/97)), `⌘O` opens NSOpenPanel for a workspace switch (accepts either a plain directory or a `.code-workspace` file), last-opened workspace auto-loaded on relaunch via UserDefaults (`logos.lastWorkspacePath`); welcome empty state on first launch. Loader has `maxDepth=10` / `maxFiles=50_000` safety limits and refuses system roots (`/`, `/System`, `/Library`, etc.) — see [#2](https://github.com/PsychQuant/logos/issues/2). TCC-protected dirs (`~/Documents`, `~/Library`, photo libraries) are shown as locked, non-expandable nodes rather than walked (no consent-dialog cascade) — see [#7](https://github.com/PsychQuant/logos/issues/7)/[#13](https://github.com/PsychQuant/logos/issues/13)
- **Launching in a project directory** ([#8](https://github.com/PsychQuant/logos/issues/8)): pass `--workspace <path>` — a folder or a `.code-workspace` file — to open a specific workspace at launch:
  ```bash
  open -a Logos --args --workspace ~/Developer/logos
  # a VS Code multi-root workspace file works too:
  open -a Logos --args --workspace ~/Developer/logos/logos.code-workspace
  # or, launching the binary directly (inherits cwd as a fallback):
  cd ~/Developer/logos && /Applications/Logos.app/Contents/MacOS/Logos
  ```
  Precedence: `--workspace` arg → the saved sessions → last-opened (only for users of an earlier version) → current directory (as long as no project is saved; system paths like `/` are refused so a normal GUI launch is unaffected) → welcome. When the locator is a `.code-workspace` file, its `folders` become the workspace roots and the hosted claude spawns in the first folder ([#96](https://github.com/PsychQuant/logos/issues/96)). An ergonomic `logos .` CLI shim is future work.
- **Read-only viewer**: tabbed editor pane, Highlightr xcode-theme syntax highlighting (~250 languages), Markdown rendered via AttributedString, 5MB file size cap with `Open in external editor` fallback
- Tearing/flicker still inherited from upstream SwiftTerm — fix lives in sub-plan C.2+ (renderer rewrite)
- claude not in `$PATH`? App shows `ClaudeNotFoundBanner` with install link
- No active account? The window says so and directs to the status bar

**How to install + run:**

```bash
# One-time install to /Applications (then launch via Spotlight: cmd+space → Logos)
make install

# Other useful targets
make run               # Build + bundle + open (dev iteration)
make tests             # Run all unit tests
make uninstall         # Remove from /Applications
make release-signed    # Developer ID sign + notarize + .dmg (for distribution)
make help              # List all targets
```

Local installs sign with your Apple Development certificate when one is in the keychain
(so keychain authorizations — e.g. the usage HUD's read of claude's credentials — are granted
once and persist across rebuilds, [#101](https://github.com/PsychQuant/logos/issues/101));
without a certificate the build falls back to ad-hoc signing, which may show an
"unidentified developer" warning on first launch (right-click → Open once) and re-prompts
keychain authorization after every rebuild.

For distribution to others, `make release-signed` produces a notarized `.dmg` (requires the `che-mcps-notary` keychain profile and Developer ID cert per `~/.claude/CLAUDE.md`).

**Next**:
- Merge [PR #1](https://github.com/PsychQuant/logos/pull/1) (sub-plan C.1) into main after review
- Collect remaining baseline captures (plan mode / rate-limit / permission) organically
- Sub-plan C.2 — frame-rate renderer (the moat work begins)
- Sub-plan E — multi-account Keychain switcher (independent of C)

Design doc: [`docs/design/2026-05-25-logos-design.md`](docs/design/2026-05-25-logos-design.md)
All plans: [`docs/superpowers/plans/`](docs/superpowers/plans/)

## Projects, tabs and split panes

An account can have many `claude` sessions at once
([#152](https://github.com/PsychQuant/logos/issues/152)). The sidebar lists the projects with their
sessions, and a tab can be split into panes, each with its own `claude`.

- **A session goes on while it is not shown**, also when its window is closed. It ends when you close
  it (running ones ask first) or quit Logos.
- **After a relaunch** every tab is back. Each `claude` starts when you first look at its tab, and
  continues its conversation, also after `/clear` or `/resume`. When that is not possible, the pane
  says why and leaves the choice to you.
- **A window belongs to one account.** Switching the account shows the sessions of the other one;
  those of the first go on. `File → New Window for Account` shows two accounts side by side.
- The arrangement is saved in `~/Library/Application Support/Logos/sessions.json`: folders, names,
  and the id and title of each conversation, but nothing that was said in it.

| Action | Shortcut |
|---|---|
| New tab · close pane · reopen closed tab · rename | ⌘T · ⌘W · ⇧⌘T · ⌘R |
| Close window | ⇧⌘W |
| Next · previous tab · tab 1 to 9 | ⇧⌘] · ⇧⌘[ · ⌃1 to ⌃9 |
| Split right · split down | ⌘D · ⇧⌘D |
| Next · previous pane · pane in a direction | ⌘] · ⌘[ · ⌥⌘ arrow |
| Fill the tab with a pane | ⇧⌘↩ |

If you pass your own `--settings` in Settings → Advanced, Logos leaves it alone and knows only the
conversation it started, not one you change to later.

## Importing settings from Orca

[Orca](https://github.com/stablyai/orca) is an open-source agent manager. **Settings → General →
Import from Orca…** reads the Orca profile in use on this Mac and shows what would change before
anything does ([#130](https://github.com/PsychQuant/logos/issues/130)).

| Imported | Where it goes |
|---|---|
| App theme | Settings → General |
| Font, size, weight, line height, cursor, dark and light palettes, padding, scrollback, Option key | Settings → Terminal |
| Program and arguments for `claude` | Settings → Advanced |
| Projects on this Mac | File → Open Project |

- Orca is only read, also while it is running. Nothing is written back, and the two apps are not
  kept in sync afterwards.
- Tokens, cookies and environment variables stay in Orca. Settings that stay behind are listed by
  name, with the reason.
- If Orca starts `claude` with `--dangerously-skip-permissions`, that shows up as a change of its
  own and is not selected. Orca has turned it on for existing users by itself.
- A command that needs a shell, sets environment variables or names one session is not imported.
- Terminal settings are saved in `terminal.json` and projects in `projects.json`, both in
  `~/Library/Application Support/Logos/`.

The built-in Orca palettes are copied from Orca under its MIT license, Copyright (c) 2026 Lovecast
Inc.; the full text is in `Sources/LogosOrcaImport/OrcaThemeCatalog.swift`.

## Local data & privacy

Logos stores window layout and non-secret app preferences in a standard macOS
`UserDefaults` plist at `~/Library/Preferences/app.getlogos.logos.plist`
(e.g. the last-opened workspace path under `logos.lastWorkspacePath`). Because
Logos is **not sandboxed**, this file is readable by other unsandboxed processes
running as your user account — this is standard macOS behaviour for non-sandboxed
apps, not a defect. No credentials or tokens are written there: account secrets
live in the macOS Keychain (service `app.getlogos.logos.credentials`), guarded by
the system's per-item access controls.

## Built with

What you need:

| Software | For |
|---|---|
| macOS 15 or later | everything |
| [Claude Code](https://docs.claude.com/en/docs/claude-code/) (`claude`) | the sessions Logos runs |
| [claude-swap](https://github.com/realiti4/claude-swap) (`cswap`, MIT) | Logos Switch: comparing the usage of accounts and switching the shared login |

What is built in: [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) and
[Highlightr](https://github.com/raspu/Highlightr), both as [forks](https://github.com/PsychQuant)
of ours, and [Yams](https://github.com/jpsim/Yams), all under the MIT license.

**[Orca](https://github.com/stablyai/orca)** (MIT, Lovecast Inc.) is the model for the way Logos
arranges sessions: projects with tabs and split panes, the shortcuts, and continuing each
conversation after a relaunch. Logos is written from scratch in Swift; the only thing copied is the
color palettes, as noted [above](#importing-settings-from-orca). Logos is not affiliated with Orca.

## License

MIT — see [LICENSE](LICENSE).
