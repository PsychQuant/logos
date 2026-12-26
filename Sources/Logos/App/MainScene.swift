import SwiftUI
import AppKit
import os
import UniformTypeIdentifiers
import LogoSwitch
import LogosUsage

struct MainScene: Scene {

    // Owned by `LogosApp` as App-level `@State` and injected into BOTH the main
    // WindowGroup and the `Settings` scene (#20). A separate `Settings` scene does
    // NOT inherit the WindowGroup's environment — these must be the SAME instances
    // shared across both scenes so Settings edits affect the running app.
    let layout: WindowLayoutState
    let activityBar: ActivityBarSelection
    let statusBar: StatusBarViewModel
    let terminalConfig: TerminalConfig
    let autoHandleEngine: AutoHandleEngine
    let accountManager: AccountManager
    /// #90: the shared plan-usage registry model, threaded into the main window so the
    /// status bar's 5-hour plan bar can read the active account's `five_hour` window.
    /// The SAME instance `LogosApp` injects into the 帳號用量 window — one registry, so
    /// the status bar and the usage window can never disagree.
    let registryUsage: RegistryUsageModel
    /// #111: the app-level census of which accounts open windows are using. Threaded in
    /// so each `WindowRoot` can register its own account; the 帳號用量 window reads the
    /// SAME instance, which is the whole point — it is the only cross-window view of a
    /// per-window (#42) value.
    let accountWindowCensus: AccountWindowCensus
    let workspace: WorkspaceModel
    let pdfPreview: PDFLivePreviewModel
    let generalSettings: GeneralSettings
    let advancedSettings: AdvancedSettings
    let projectList: ProjectList

    var body: some Scene {
        WindowGroup(for: String.self) { $presentedAccountID in
            windowContent(for: $presentedAccountID)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Workspace…") {
                    openWorkspaceViaDialog()
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            // #42: open a new window bound to a specific account. Each window of the
            // value-based WindowGroup carries its own account; this routes through
            // `openWindow(value:)` so the spawned claude uses that account's config dir.
            CommandGroup(after: .newItem) {
                OpenProjectMenu(projectList: projectList, workspace: workspace)
                NewWindowForAccountMenu(accountManager: accountManager)
            }
        }
    }

    /// The per-window content + all global-model injections (#42). Extracted from the
    /// `WindowGroup` closure into a named `some View` helper: the value-based
    /// `WindowGroup(for:)` binding-closure plus the eleven `.environment` injections forms
    /// one expression large enough to crash the Swift 6.2 type-checker (signal 6) when
    /// inlined — the function gives the type-checker a discrete anchor. `WindowRoot`
    /// owns the per-window account; the global models (incl. `AccountManager`) are
    /// injected here exactly as before, so the #20 Settings-scene contract is unchanged.
    @ViewBuilder
    private func windowContent(for presentedAccountID: Binding<String?>) -> some View {
        WindowRoot(presentedAccountID: presentedAccountID)
            .environment(layout)
            .environment(activityBar)
            .environment(statusBar)
            .environment(terminalConfig)
            .environment(autoHandleEngine)
            .environment(accountManager)
            .environment(registryUsage)
            .environment(accountWindowCensus)
            .environment(workspace)
            .environment(pdfPreview)
            .environment(generalSettings)
            .environment(advancedSettings)
            .environment(projectList)
            .frame(
                minWidth: 900,
                idealWidth: 1400,
                minHeight: 600,
                idealHeight: 900
            )
            .preferredColorScheme(generalSettings.theme.colorScheme)
            .onAppear {
                Task { @MainActor in
                    // Launch lifecycle marker (#22 follow-up): the main scene is up.
                    // Anchors the headless smoke sequence; no payload.
                    Log.app.notice("launch finished — main scene up")

                    // Auth is claude's own job (#34): Logos no longer imports,
                    // captures, or migrates credentials on launch. It just switches
                    // per-account CLAUDE_CONFIG_DIR profiles and lets claude manage
                    // login in its own terminal (`/login`).

                    await autoLoadWorkspaceIfNeeded()
                }
            }
    }

    private func autoLoadWorkspaceIfNeeded() async {
        guard workspace.rootNode == nil else { return }
        // #11: use the model's persistence (one source of truth) rather than
        // constructing a second WorkspacePersistence instance here.
        let persistence = workspace.workspacePersistence
        let persisted = persistence.loadLastPath()

        // Resolve which workspace to auto-load at launch (#8). Precedence:
        // explicit `--workspace <path>` arg → persisted → guarded cwd → welcome.
        // Both arg and cwd are routed through WorkspaceLoader.isSystemPath so a
        // system path (notably cwd=`/` on GUI launch) is refused — structurally
        // cannot re-introduce #2's cwd=`/` walk.
        guard let target = Self.resolveLaunchWorkspace(
            arguments: CommandLine.arguments,
            persisted: persisted,
            cwd: FileManager.default.currentDirectoryPath,
            isSystem: { WorkspaceLoader.isSystemPath(WorkspaceLoader.canonical($0)) }
        ) else { return }

        // Validate the chosen locator exists, off MainActor (#5/#9). A locator is an
        // existing directory OR an existing .code-workspace file (#96).
        guard await Self.locatorExistsOffMain(target) else {
            // Only the persisted path is cleared on a stale/invalid result — an
            // invalid arg/cwd shouldn't nuke a (different) persisted workspace.
            if target == persisted { persistence.clear() }
            return
        }
        await workspace.openWorkspaceAsync(at: target)
    }

    /// Pure precedence resolver for the launch workspace (#8). Injected inputs
    /// + `isSystem` predicate keep it deterministically testable without reading
    /// the real `CommandLine` / cwd. Returns nil → welcome state.
    ///
    /// `nonisolated` (#28): pure (args-in/value-out, no main-actor state), so it
    /// drops the `@MainActor` it would otherwise inherit from `MainScene: Scene`.
    /// This lets the non-`@MainActor` synchronous `@Test`s call it without an
    /// isolation violation under the strict Swift-6 toolchain (the CI compile
    /// failure), while the main-actor Scene body can still call it freely.
    nonisolated static func resolveLaunchWorkspace(
        arguments: [String],
        persisted: String?,
        cwd: String,
        isSystem: (String) -> Bool
    ) -> String? {
        // A candidate is acceptable only if it's an ABSOLUTE, non-system path.
        // Absolute: a relative arg (`.`, `..`, `Sources`) would resolve against
        // the process cwd unpredictably and slip past the system guard (#8 verify
        // M1). Non-system: routes through WorkspaceLoader.isSystemPath so `/`,
        // `/Users` (all-users tree), and system roots are refused.
        func acceptable(_ path: String) -> Bool {
            path.hasPrefix("/") && !isSystem(path)
        }
        // 1. Explicit --workspace arg (user's clear intent).
        if let arg = parseWorkspaceArgument(arguments), acceptable(arg) {
            return arg
        }
        // 2. Persisted workspace (current default behavior). Persisted paths
        //    were validated when first opened, so they're trusted as-is.
        if let persisted { return persisted }
        // 3. Guarded cwd fallback — only when no arg + no persisted. cwd=`/`
        //    (GUI launch), `/Users`, and system paths are refused → cannot
        //    re-introduce #2's unintended-large-tree walk.
        if acceptable(cwd) {
            return cwd
        }
        return nil
    }

    /// Extracts the value of `--workspace <path>` / `--workspace=<path>` from
    /// launch arguments. No positional support: macOS injects positional and
    /// `-psn_*` args on GUI launch, which a positional reader would misread (#8 D1).
    /// `nonisolated` (#28): pure, so it sheds the inherited `@MainActor` and is
    /// callable from the nonisolated sync `@Test`s under the strict CI toolchain.
    nonisolated static func parseWorkspaceArgument(_ args: [String]) -> String? {
        var i = 1   // skip arg[0] (binary path)
        while i < args.count {
            let a = args[i]
            if a == "--workspace", i + 1 < args.count {
                return args[i + 1]
            }
            if a.hasPrefix("--workspace=") {
                return String(a.dropFirst("--workspace=".count))
            }
            i += 1
        }
        return nil
    }

    /// Reports whether `path` exists **and is a directory**, evaluated off
    /// MainActor so a slow `stat(2)` (network mount unreachable, iCloud
    /// placeholder, ejected USB) doesn't block the UI thread (#5). The
    /// directory check guards against a persisted path that became a file (#9).
    static func directoryExistsOffMain(_ path: String) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            var isDir: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: path, isDirectory: &isDir)
            return exists && isDir.boolValue
        }.value
    }

    /// A launch locator is valid if it's an existing directory OR an existing
    /// `.code-workspace` file (#96). Evaluated off the main actor (slow `stat`).
    static func locatorExistsOffMain(_ locator: String) async -> Bool {
        if CodeWorkspaceReader.isCodeWorkspaceFile(locator) {
            return await Task.detached(priority: .userInitiated) {
                var isDir: ObjCBool = false
                let exists = FileManager.default.fileExists(atPath: locator, isDirectory: &isDir)
                return exists && !isDir.boolValue    // a regular .code-workspace file
            }.value
        }
        return await directoryExistsOffMain(locator)
    }

    private func openWorkspaceViaDialog() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true          // #96: allow a .code-workspace file too
        panel.allowsMultipleSelection = false
        // Restrict file selection to `.code-workspace`; folders stay choosable.
        if let codeWorkspace = UTType(filenameExtension: "code-workspace") {
            panel.allowedContentTypes = [.folder, codeWorkspace]
        }
        if panel.runModal() == .OK, let url = panel.url {
            Task { @MainActor in
                await workspace.openWorkspaceAsync(at: url.path)
            }
        }
    }
}
