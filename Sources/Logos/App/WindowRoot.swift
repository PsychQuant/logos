import LogoSwitch
import SwiftUI

/// Root of every window in the value-based `WindowGroup` (#42).
///
/// Owns THIS window's `WindowAccountSelection` (which account it shows), seeds it
/// from the scene-presented/restored value (falling back to the global new-window
/// default), mirrors changes back to the presented value so that *if* the OS restores
/// the window it can reopen on the same account (scene restoration is not yet opted-in
/// — see #43), re-seeds when the account list changes so a deleted account never
/// strands the window, titles the window with the account label, and injects the
/// selection into `MainView`'s subtree. The account list, the per-account isolation and the
/// sessions stay global.
struct WindowRoot: View {
    @Environment(AccountManager.self) private var accountManager
    @Environment(SessionStore.self) private var store
    @Environment(\.controlActiveState) private var activeState
    @Binding var presentedAccountID: String?
    @State private var selection = WindowAccountSelection()

    var body: some View {
        MainView()
            .environment(selection)
            .focusedSceneValue(\.sessionWindow, selection)
            .navigationTitle(windowTitle)
            .onAppear(perform: seedIfNeeded)
            .onDisappear { store.windowClosed(selection.id) }
            // Mirror the window-local selection back to the presented value so that IF
            // the OS restores the window it can reopen on the same account. Scene
            // restoration is not yet opted-in (#43), so this may currently be inert —
            // it is harmless either way. Setting `presentedAccountID` never feeds back
            // into `selection.accountId`, so there is no cycle.
            .onChange(of: selection.accountId) { oldValue, newValue in
                presentedAccountID = newValue
                // The window used last can change its account while another app is in front.
                if store.frontAccount == oldValue { store.frontAccount = newValue }
                prepareAccount()
            }
            .onChange(of: activeState) { noteFrontAccount() }
            // #42 verify (DA-1/M1 + DA-2/M2): when the account list changes, drop a
            // since-deleted selection (else this window is stranded on
            // "No active account" until relaunch) and seed an empty-at-launch window
            // once accounts exist. Keeps a still-live selection untouched.
            .onChange(of: accountManager.accounts) { _, newAccounts in
                selection.accountId = WindowAccountResolver.reseededId(
                    current: selection.accountId,
                    default: accountManager.activeAccountId,
                    accounts: newAccounts
                )
            }
    }

    private var account: Account? {
        WindowAccountResolver.resolve(
            selected: selection.accountId, accounts: accountManager.accounts)
    }

    private var windowTitle: String { account?.label ?? "Logos" }

    /// Runs before a session of this account can start, because it writes what `claude` reads
    /// at its start.
    private func prepareAccount() {
        installContextWindowChannel()
        noteFrontAccount()
        guard let account else { return }
        store.beginStartUp(
            in: account.id, arguments: CommandLine.arguments,
            currentDirectory: FileManager.default.currentDirectoryPath)
    }

    private func noteFrontAccount() {
        Self.noteFrontAccount(
            selection.accountId, isKey: activeState == .key, store: store, accounts: accountManager)
    }

    /// Notes the account of the window that is used, or of any when the noted one is gone.
    static func noteFrontAccount(
        _ account: String?, isKey: Bool, store: SessionStore, accounts: AccountManager
    ) {
        let isKnown = WindowAccountResolver.resolve(
            selected: store.frontAccount, accounts: accounts.accounts) != nil
        if isKey || !isKnown { store.frontAccount = account }
    }

    /// #113: make sure this window's account reports its own context window.
    ///
    /// The status bar's denominator was stuck at 200k because there is no readable signal for
    /// the 1M selection — not in settings.json, not in env, not anywhere on disk (all searched
    /// exhaustively). The one authoritative source is what a session pushes to a `statusLine`
    /// command, so Logos configures one.
    ///
    /// **Only for isolated accounts.** The system-default account is the user's own
    /// `~/.claude`; Logos does not write there (the same line #54 draws for the gateway), so
    /// Main keeps the inference ladder and reads its window late rather than wrongly.
    /// `install` is idempotent, declines to touch a `statusLine` the user configured, and
    /// refuses to rewrite a settings file it could not parse.
    private func installContextWindowChannel() {
        guard let account, !account.isSystemDefault else { return }
        StatusLineChannel.install(inConfigDir: account.usageConfigDir)
    }

    /// Seed once per window. Guards on `nil` so a SwiftUI re-render (or a window the
    /// user already switched) never re-seeds over the live selection.
    private func seedIfNeeded() {
        defer { store.windowOpened(selection.id) }
        guard selection.accountId == nil else { return }
        selection.accountId = Self.firstAccount(
            presented: presentedAccountID, store: store, accounts: accountManager)
    }

    /// The account a new window shows.
    static func firstAccount(
        presented: String?, store: SessionStore, accounts: AccountManager
    ) -> String? {
        WindowAccountResolver.seed(
            presented: presented ?? store.accountOfNextWindow,
            default: accounts.activeAccountId, accounts: accounts.accounts)
    }
}

/// `File ▸ New Window for Account ▸ <account>` (#42). A real `View` (not a bare
/// `.commands` closure) so reading `accountManager.accounts` registers `@Observable`
/// tracking — the submenu stays in sync as accounts are added/renamed/removed.
///
/// #44: `openWindow(value:)` dedups by value — opening a window for an account that
/// already has one *raises* the existing window instead of creating a duplicate. This is
/// intentional (prevents accidental multi-window clutter for one account); after an
/// in-window switch rewrites a window's account, the dedup key moves with it.
struct NewWindowForAccountMenu: View {
    let accountManager: AccountManager
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Menu("New Window for Account") {
            ForEach(accountManager.accounts) { account in
                Button(account.label) { openWindow(value: account.id) }
            }
        }
        .disabled(accountManager.accounts.isEmpty)
    }
}
