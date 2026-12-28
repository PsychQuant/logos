# Logos

> Native macOS app that hosts Claude Code with auto-recovery, multi-account, and zero render tearing.

**Status**: Sub-plans A + B + D complete ✅ — real `claude` CLI runs in native Mac terminal pane, with 5-rule auto-handle intercepting permission/rate-limit/trust prompts.

![Logos with auto-handle armed](docs/screenshots/auto-handle-live.png)

See [design doc](docs/design/2026-05-25-logos-design.md), [sub-plan A](docs/superpowers/plans/2026-05-25-app-shell-foundation.md), [sub-plan B](docs/superpowers/plans/2026-05-25-swiftterm-claude-host.md), [sub-plan D](docs/superpowers/plans/2026-05-25-auto-handle.md), [sub-plan C.1](docs/superpowers/plans/2026-05-25-renderer-rewrite-c1-fork-harness.md) (partial — see [PR #1](https://github.com/PsychQuant/logos/pull/1)).

**Working name**: `Logos` (λόγος — word, reason, rational order). Trademark validation pending.

## Download

Get `Logos-<version>.zip` from the [latest release](https://github.com/PsychQuant/logos/releases/latest),
unpack it and move `Logos.app` to Applications ([#175](https://github.com/PsychQuant/logos/issues/175)).

- It runs on Apple silicon and Intel, with macOS 15 or later. It is signed and notarized.
- It needs the [`claude` CLI](https://code.claude.com/docs/en/setup). `cswap` is only for
  [共用登入](#共用登入用-cswap-切換帳號).
- At the first start, add an account from the status bar (👤): a new one that signs in with `claude`, or
  the login that a plain `claude` uses already.
- When a program in Logos, such as `claude`, wants to control another app or use the microphone, macOS
  asks in the name of Logos.
- It does not update itself. For a new version, quit Logos and replace the app. Accounts, settings and
  sessions stay.
- To check the file: `shasum -a 256 -c SHA256SUMS`, with both files in one folder.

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
make package-check     # Make and check the download, with a stand-in signature
make release-signed    # Make the signed and notarized download
make help              # List all targets
```

Local installs sign with your Apple Development certificate when one is in the keychain
(so keychain authorizations — e.g. the usage HUD's read of claude's credentials — are granted
once and persist across rebuilds, [#101](https://github.com/PsychQuant/logos/issues/101));
without a certificate the build falls back to ad-hoc signing, which may show an
"unidentified developer" warning on first launch (right-click → Open once) and re-prompts
keychain authorization after every rebuild.

`make release-signed` makes the download in `.build/packages` and publishes nothing. It needs a Developer ID
certificate and a profile for the notary (`DEVELOPER_ID=…`, `NOTARY_PROFILE=…`), and a source without open
changes. `make package-check` does the same with a stand-in signature; CI runs it.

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

## 共用登入：用 cswap 切換帳號

Logos 的帳號各有自己的登入，一個視窗屬於一個帳號。另外有一份登入是大家共用的：一般終端機的 `claude`，以及 Logos 裡標著 `system` 的帳號。
Logos 可以比較這份登入的候選帳號、看各帳號的用量，並透過 [claude-swap](https://github.com/realiti4/claude-swap)（`cswap`）切換它。沒有安裝 `cswap` 時，Logos 的其他功能照常，面板會說明怎麼安裝。

| | 切換什麼 | 影響 |
|---|---|---|
| `⌘K` 選帳號 | 目前視窗顯示哪一個 Logos 帳號 | 只有這個視窗 |
| `⌃⌥⌘L` 共用登入 | `cswap` 的哪一個帳號是共用登入 | 一般終端機，以及 Logos 的 `system` 帳號 |

**打開面板**：按 `⌃⌥⌘L`、點選單列的循環箭頭、從「Window → 切換共用登入…」，或在帳號清單的 `system` 那一列。關掉所有視窗後仍然可用。不想要選單列圖示時，在 Settings → General → 共用登入 關掉它。

- **比較用量**：每個帳號列出五小時與每週的已用比例與重置時間。「重置緊迫度」以每週剩餘額度除以距重置的小時數排序，越少越靠前。
- **切換**：核對編號、信箱和組織後，按該列的「切換共用登入」。搜尋、排序和「試算建議」都不會切換。
- **執行中的 session** 不會停止或重啟。Claude Code 在 macOS 上約 30 秒內會自己改用新的登入，可能先問你一次「這個 session 屬於另一個帳號」。面板會寫出 Logos 有幾個 session 正在用這份登入。
- **切換或登入進行中按 `⌘Q`**，Logos 會先不結束，並顯示正在進行的操作。
- **搭配 Orca**：Claude 帳號要設為「系統預設」（System default）才會跟著切換。

顯示「切換仍在進行」時請先等候；顯示「切換結果尚未確認」時按 `⌘R` 重新整理。要換回原帳號，在那一列再按一次「切換共用登入」。

### 用量上限

按「用量上限」設定 `cswap` 自動輪替時評估切換的**已用百分比**。儲存設定不會開啟輪替、不會切換登入，也不會提高方案額度。

| 設定 | 可用範圍 | 套用方式 |
|---|---|---|
| 共用上限 | 40–99.9% | 沒有個別設定的帳號沿用此值 |
| 個別上限 | 40–99.9% | 指定帳號優先使用此值，可還原為共用上限 |
| 每週上限 | 50–99.9% | 另設時優先套用至所有帳號的週額度與納入輪替的模型週額度 |

### 登入與管理

- **重新登入**：帳號列的「重新登入」會開啟已選好帳號的表單。預設是手動連結：按「複製登入連結」，在正確的瀏覽器視窗貼上網址，再把授權碼貼回來。
- **開錯視窗**：按 `⌃⌥⌘L`，選「回到登入」接續，或「取消登入」後重來。
- **其他操作**：在「管理」搜尋中文名稱或 `cswap` 的指令，可使用 1.7.0 的 32 個公開子指令與 17 項設定。每列的「⋯」有常用的幾項。匯出、覆寫、刪除會先說明影響，預設按鈕是「取消」。

Logos 自己不讀、不寫也不記錄這些登入資料，全部交給 `cswap`。密碼與金鑰只在 `cswap` 提示時輸入，終端機的內容不會儲存。
`cswap` 依序在 `~/.local/bin`、`/opt/homebrew/bin`、`/usr/local/bin` 尋找，以 1.7.0 的 JSON 格式第 1 版為準。

### 獨立版 Logos Switch

這些功能原本是另一個 App，現在併入 Logos（[#166](https://github.com/PsychQuant/logos/issues/166)）。[0.2.2](https://github.com/PsychQuant/logos/releases/tag/logos-switch-v0.2.2) 是最後一版，仍可下載；用量上限只有 Logos 有。

兩個都裝的時候，獨立版執行中就由它使用選單列圖示與快速鍵，它結束後由 Logos 接手。Settings → General → 共用登入 可以把它移到垃圾桶，`cswap` 的帳號與設定不受影響。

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
| [claude-swap](https://github.com/realiti4/claude-swap) (`cswap`, MIT), optional | [the shared login](#共用登入用-cswap-切換帳號): comparing accounts and switching between them |

What is built in: [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) and
[Highlightr](https://github.com/raspu/Highlightr), both as [forks](https://github.com/PsychQuant)
of ours, and [Yams](https://github.com/jpsim/Yams), all under the MIT license.

**[Orca](https://github.com/stablyai/orca)** (MIT, Lovecast Inc.) is the model for the way Logos
arranges sessions: projects with tabs and split panes, the shortcuts, and continuing each
conversation after a relaunch. Logos is written from scratch in Swift; the only thing copied is the
color palettes, as noted [above](#importing-settings-from-orca). Logos is not affiliated with Orca.

## License

MIT — see [LICENSE](LICENSE).
