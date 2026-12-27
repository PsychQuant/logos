import AppKit
import SwiftUI
import Testing
@testable import Logos

/// A click must reach the tabs, which are not buttons because they can be dragged (#152).
@Suite(
    "Clicking tabs", .serialized,
    .enabled(if: CGSessionCopyCurrentDictionary() != nil, "no window server"))
@MainActor
final class SessionTabClickTests {

    private let bench = SessionBench()
    private let selection = WindowAccountSelection()
    private lazy var terminalConfig = TerminalConfig(
        persistence: SettingsPersistence(directory: bench.directory + "/settings"))
    deinit { try? FileManager.default.removeItem(atPath: bench.directory) }

    /// Takes clicks although it is not in front.
    private final class Window: NSWindow {
        override var isKeyWindow: Bool { true }
        override var canBecomeKey: Bool { true }
    }

    /// The window is off screen and gets the clicks directly, so nothing moves for the user.
    private func show(_ view: some View, size: CGSize) async -> Window {
        let window = Window(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered,
            defer: false)
        _ = NSApplication.shared
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
            rootView: view.frame(width: size.width, height: size.height)
                .environment(bench.store).environment(selection)
                .environment(bench.accounts).environment(terminalConfig))
        window.setFrameOrigin(CGPoint(x: -20_000, y: -20_000))
        window.orderFrontRegardless()
        await settle()
        return window
    }

    private func settle() async { try? await Task.sleep(for: .milliseconds(150)) }

    /// - Parameter point: From the top left corner, as in SwiftUI.
    private func click(_ point: CGPoint, in window: Window) async throws {
        let height = try #require(window.contentView?.bounds.height)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: point.x, y: height - point.y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
        }
        await settle()
    }

    private func pressReturn(in window: Window) throws {
        let key = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false,
            keyCode: 36))
        #expect(window.performKeyEquivalent(with: key))
    }

    @Test("a tab in the bar is selected")
    func tabBar() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.addTab(in: account)
        let project = try #require(bench.store.sessions(of: account).activeProject)
        #expect(project.activeTab?.id == project.tabs[1].id)
        let window = await show(SessionTabBar(project: project, account: account), size: .init(width: 400, height: 30))
        try await click(CGPoint(x: 25, y: 15), in: window)
        #expect(bench.store.sessions(of: account).activeTab?.id == project.tabs[0].id)
        window.close()
    }

    @Test("changing the tab starts what is new and ends nothing")
    func changingTheTab() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let window = await show(SessionArea(), size: .init(width: 600, height: 400))
        let first = try #require(bench.store.sessions(of: account).activeProject?.tabs.first)
        let session = bench.store.session(for: first.activePaneID, of: account)
        await session.settled()
        #expect(session.state == .running)
        bench.store.addTab(in: account)
        await settle()
        #expect(session.window == nil)
        let second = try #require(bench.store.sessions(of: account).activePane?.id)
        await bench.store.session(for: second, of: account).settled()
        #expect(bench.terminals.count == 2)

        try await click(CGPoint(x: 25, y: 15), in: window)
        #expect(session.window == selection.id)
        window.close()
        await settle()
        #expect(bench.terminals.map(\.requests) == [[], []])
        #expect(bench.store.runningCount(of: account) == 2)
    }

    @Test("Return continues a conversation that has ended")
    func continuing() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let window = await show(SessionArea(), size: .init(width: 600, height: 400))
        let session = bench.store.session(
            for: try #require(bench.store.sessions(of: account).activePane?.id), of: account)
        await session.settled()
        bench.transcripts = [try #require(session.conversation)]
        for count in 1...2 {
            bench.terminals.last?.onExit(1)
            await settle()
            try pressReturn(in: window)
            await session.settled()
            #expect(bench.terminals.count == count + 1)
            #expect(bench.terminals.last?.argument("--resume") == bench.transcripts.first)
        }
        window.close()
    }

    @Test("a pane that was ended before it started can be started")
    func endedBeforeItStarted() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        #expect(await bench.store.endSessions(of: account))
        let window = await show(SessionArea(), size: .init(width: 600, height: 400))
        #expect(bench.terminals.isEmpty)
        bench.store.keep(account)
        try pressReturn(in: window)
        await settle()
        #expect(bench.terminals.count == 1)
        window.close()
    }

    @Test("a session in the sidebar is selected, with its project")
    func sidebar() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        let alpha = try bench.folder("alpha")
        bench.store.openProject(at: alpha, in: account)
        bench.store.openProject(at: try bench.folder("beta"), in: account)
        let window = await show(ProjectSidebar(), size: .init(width: 200, height: 300))
        // The rows are a heading and one session for each project.
        try await click(CGPoint(x: 80, y: 40), in: window)
        #expect(bench.store.sessions(of: account).activeProject?.path == alpha)
        window.close()
    }

    @Test("a name is typed and ended with Return")
    func renaming() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let tab = try #require(bench.store.sessions(of: account).activeTab)
        selection.renaming = .init(tab: tab.id, place: .tabBar)
        let project = try #require(bench.store.sessions(of: account).activeProject)
        let window = await show(SessionTabBar(project: project, account: account), size: .init(width: 400, height: 30))
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.insertText("Docs", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        editor.insertNewline(nil)
        await settle()
        #expect(bench.store.sessions(of: account).activeTab?.name == "Docs")
        #expect(selection.renaming == nil)
        window.close()
    }
}
