import SwiftUI
import os
import LogoSwitch
import LogosBar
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
    let generalSettings: GeneralSettings
    let advancedSettings: AdvancedSettings
    let projectList: ProjectList
    let sessionStore: SessionStore
    let sharedLogin: SharedLogin

    var body: some Scene {
        WindowGroup(for: String.self) { $presentedAccountID in
            windowContent(for: $presentedAccountID)
        }
        .windowResizability(.contentSize)
        .commands {
            SessionMenus(store: sessionStore, accounts: accountManager) {
                // An opened project must be seen, also when the sidebar is hidden.
                activityBar.reveal(.projects)
                layout.revealSidebar()
            }
            CommandGroup(before: .windowList) {
                Button("切換共用登入…", action: sharedLogin.openPanel)
            }
        }
    }

    /// The per-window content + all global-model injections (#42). Extracted from the
    /// `WindowGroup` closure into a named `some View` helper: the value-based
    /// `WindowGroup(for:)` binding-closure plus the many `.environment` injections forms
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
            .environment(generalSettings)
            .environment(advancedSettings)
            .environment(projectList)
            .environment(sessionStore)
            .environment(sharedLogin)
            .frame(
                minWidth: 900,
                idealWidth: 1400,
                minHeight: 600,
                idealHeight: 900
            )
            .preferredColorScheme(generalSettings.theme.colorScheme)
            .onAppear {
                // Launch lifecycle marker (#22 follow-up): the main scene is up.
                // Anchors the headless smoke sequence; no payload. Auth is claude's own job
                // (#34), and `SessionStore.startUp` opens the workspace.
                Log.app.notice("launch finished — main scene up")
            }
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
}
