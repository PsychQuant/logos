import SwiftUI
import Testing
@testable import Logos

@Suite("Session commands", .serialized)
@MainActor
final class SessionCommandTests {

    private let bench = SessionBench()
    deinit { try? FileManager.default.removeItem(atPath: bench.directory) }

    // spectra-scenario: agent-sessions / Shortcuts in the menus / the shortcuts
    @Test("the shortcuts")
    func shortcuts() throws {
        let expected: [(SessionCommand, KeyEquivalent, EventModifiers)] = [
            (.newTab, "t", .command),
            (.closePane, "w", .command),
            (.closeWindow, "w", [.command, .shift]),
            (.reopenTab, "t", [.command, .shift]),
            (.renameTab, "r", .command),
            (.nextTab, "]", [.command, .shift]),
            (.previousTab, "[", [.command, .shift]),
            (.splitRight, "d", .command),
            (.splitDown, "d", [.command, .shift]),
            (.nextPane, "]", .command),
            (.previousPane, "[", .command),
            (.focusLeft, .leftArrow, [.command, .option]),
            (.focusRight, .rightArrow, [.command, .option]),
            (.focusUp, .upArrow, [.command, .option]),
            (.focusDown, .downArrow, [.command, .option]),
            (.fillTab, .return, [.command, .shift])
        ] + (1...9).map { (.tab($0), KeyEquivalent(Character("\($0)")), .control) }
        #expect(expected.map(\.0.shortcut) == expected.map { KeyboardShortcut($0.1, modifiers: $0.2) })
        // The same in the menus themselves, where the order tells which command an item is.
        let account = try bench.account("a")
        let window = WindowAccountSelection(accountId: account)
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        var inMenus: [SessionCommand: String] = [:]
        func text(_ key: String, _ flags: [Bool]) -> String { "\(key.debugDescription) \(flags)" }
        for groups in [SessionCommand.opening, SessionCommand.closing, SessionCommand.arranging] {
            let menu = NSHostingMenu(
                rootView: SessionMenuItems(groups: groups, store: bench.store, window: window))
            menu.update()
            let items = menu.items.filter { !$0.isSeparatorItem }
            #expect(menu.items.count == items.count + groups.count - 1)
            for (item, command) in zip(items, groups.flatMap(\.self)) where !item.keyEquivalent.isEmpty {
                let mask = item.keyEquivalentModifierMask
                inMenus[command] = text(item.keyEquivalent, [
                    mask.contains(.command), mask.contains(.shift), mask.contains(.option), mask.contains(.control)
                ])
            }
        }
        #expect(inMenus == Dictionary(uniqueKeysWithValues: expected.map { command, key, modifiers in
            (command, text(String(key.character), [
                modifiers.contains(.command), modifiers.contains(.shift),
                modifiers.contains(.option), modifiers.contains(.control)
            ]))
        }))
        // Every command with a shortcut is in the table, and no two share one.
        let all = SessionCommand.all.compactMap(\.shortcut)
        #expect(all.count == expected.count)
        #expect(Set(all).count == all.count)
    }

    @Test("commands act on the active tab and pane")
    func actions() throws {
        let account = try bench.account("a"), store = bench.store!
        store.openProject(at: try bench.folder("alpha"), in: account)
        let window = WindowAccountSelection(accountId: account)
        func perform(_ command: SessionCommand) { command.perform(in: store, window) }
        func tabs() -> [TabRecord] { store.sessions(of: account).activeProject?.tabs ?? [] }

        perform(.splitRight)
        perform(.splitDown)
        #expect(tabs().map(\.panes.count) == [3])
        let layout = tabs()[0].layout
        perform(.previousPane)
        #expect(tabs()[0].activePaneID == layout.paneIDs[1])
        perform(.focusLeft)
        #expect(tabs()[0].activePaneID == layout.paneIDs[0])
        perform(.fillTab)
        #expect(tabs()[0].shownPaneIDs == [layout.paneIDs[0]])
        perform(.fillTab)
        perform(.equalPanes)
        perform(.newTab)
        perform(.tab(1))
        #expect(store.sessions(of: account).activeTab?.id == tabs()[0].id)
        perform(.nextTab)
        perform(.renameTab)
        #expect(window.renaming == .init(tab: tabs()[1].id, place: .tabBar))
        perform(.closePane)
        #expect(tabs().count == 1)
        perform(.reopenTab)
        #expect(tabs().count == 2)
    }

    @Test("without a tab there is nothing to act on")
    func nothingOpen() throws {
        let account = try bench.account("a")
        let window = WindowAccountSelection(accountId: account)
        #expect(!SessionCommand.splitRight.isAvailable(in: bench.store, window))
        #expect(!SessionCommand.newTab.isAvailable(in: bench.store, window))
        #expect(!SessionCommand.splitRight.isAvailable(in: bench.store, nil))
        // These also close windows without sessions, such as Settings.
        #expect(SessionCommand.closePane.isAvailable(in: bench.store, nil))
        #expect(SessionCommand.closeWindow.isAvailable(in: bench.store, nil))
    }
}
