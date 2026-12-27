import Foundation
import Observation

/// Per-window account binding (#42). Each window of the value-based `WindowGroup`
/// owns exactly one of these — it holds ONLY "which account THIS window shows".
///
/// The account list, CRUD, per-account `CLAUDE_CONFIG_DIR` isolation (#12), and
/// live-401 state all stay GLOBAL on `AccountManager` (the launcher model, #34).
/// Switching the account inside a window mutates this `accountId`, NOT the global
/// `AccountManager.activeAccountId` (which is now just the seed for *newly opened*
/// windows) — so windows stay independent (the #42 window-local decision).
@Observable
@MainActor
final class WindowAccountSelection {
    /// The account id this window currently shows. `nil` until `WindowRoot` seeds it on
    /// appear; `WindowRoot` also re-seeds it (via `WindowAccountResolver.reseededId`)
    /// whenever the account list changes — e.g. this window's account was deleted — so a
    /// window is never stranded on a dead id (#42 verify, DA-1).
    var accountId: String?

    /// Tells the windows apart: a terminal is in one of them only (#152).
    let id = UUID()
    /// The tab whose name is being edited in this window, and where. Two fields would take the
    /// focus from each other.
    var renaming: Renaming?

    struct Renaming: Equatable {
        let tab: UUID
        let place: Place
    }

    /// Where the window shows the tabs.
    enum Place {
        case tabBar, sidebar
    }

    init(accountId: String? = nil) {
        self.accountId = accountId
    }
}
