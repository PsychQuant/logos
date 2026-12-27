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

    /// Notes that a drag would begin, instead of beginning it.
    private final class HostingView<Content: View>: NSHostingView<Content>, DragNoting {
        var drags = 0
        override func beginDraggingSession(
            with items: [NSDraggingItem], event: NSEvent, source: any NSDraggingSource
        ) -> NSDraggingSession {
            drags += 1
            return NSDraggingSession()
        }
    }

    @MainActor private protocol DragNoting: AnyObject { var drags: Int { get } }

    /// The window is off screen and gets the clicks directly, so nothing moves for the user.
    private func show(
        _ view: some View, size: CGSize, selection: WindowAccountSelection? = nil
    ) async -> Window {
        let selection = selection ?? self.selection
        let window = Window(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered,
            defer: false)
        _ = NSApplication.shared
        window.isReleasedWhenClosed = false
        window.contentView = HostingView(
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

    /// Whether moving the mouse with the button down begins to drag what is at this point.
    private func drags(from point: CGPoint, in window: Window) async throws -> Bool {
        let view = try #require(window.contentView as? any DragNoting)
        let height = try #require(window.contentView?.bounds.height), before = view.drags
        for step in 0...6 {
            let type: NSEvent.EventType = step == 0 ? .leftMouseDown : step == 6 ? .leftMouseUp : .leftMouseDragged
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: point.x + CGFloat(step * 4), y: height - point.y),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1)))
            try await Task.sleep(for: .milliseconds(20))
        }
        await settle()
        return view.drags > before
    }

    @Test("projects and tabs can be dragged")
    func dragging() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.addTab(in: account)
        let project = try #require(bench.store.sessions(of: account).activeProject)
        let bar = await show(SessionTabBar(project: project, account: account), size: .init(width: 400, height: 30))
        #expect(try await drags(from: CGPoint(x: 25, y: 15), in: bar))
        bar.close()
        let sidebar = await show(ProjectSidebar(), size: .init(width: 200, height: 300))
        #expect(try await drags(from: CGPoint(x: 60, y: 18), in: sidebar))
        sidebar.close()
    }

    private func pressReturn(in window: Window) throws { try press("\r", code: 36, in: window) }

    private func press(_ character: String, code: UInt16, in window: Window) throws {
        let key = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: character, charactersIgnoringModifiers: character, isARepeat: false,
            keyCode: code))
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

    private func isShown(_ terminal: FakeTerminal, in window: Window) -> Bool {
        terminal.view.map { $0.window === window } ?? false
    }

    // spectra-scenario: agent-sessions / A window changes its account / two accounts with one tab each
    @Test("two accounts with one tab each")
    func changingTheAccount() async throws {
        let a = try bench.account("a"), b = try bench.account("b")
        for (account, folder, name) in [(a, "alpha", "Fix login"), (b, "beta", "Section 2")] {
            bench.store.openProject(at: try bench.folder(folder), in: account)
            bench.store.change(account) { $0.rename(tab: $0.activeTab!.id, to: name) }
            await bench.show(account)
        }
        #expect([a, b].map { bench.store.runningCount(of: $0) } == [1, 1])
        selection.accountId = a
        let window = await show(SessionArea(), size: .init(width: 600, height: 400))
        await settle()
        #expect(isShown(bench.terminals[0], in: window))
        selection.accountId = b
        await settle()
        #expect(bench.terminals.map { isShown($0, in: window) } == [false, true])
        selection.accountId = a
        await settle()
        #expect(bench.terminals.map { isShown($0, in: window) } == [true, false])
        #expect(bench.terminals.map(\.requests) == [[], []])
        #expect([a, b].map { bench.store.sessions(of: $0).activeTab?.name } == ["Fix login", "Section 2"])
        window.close()
    }

    // spectra-scenario: agent-sessions / Two windows with one account / the terminal moves
    @Test("the terminal moves")
    func twoWindows() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = bench.store.session(for: try #require(bench.activePane(account)?.id), of: account)
        let one = WindowAccountSelection(accountId: account), two = WindowAccountSelection(accountId: account)
        let size = CGSize(width: 600, height: 400)
        let first = await show(SessionArea(), size: size, selection: one)
        await session.settled()
        await settle()
        #expect(isShown(bench.terminals[0], in: first))
        let second = await show(SessionArea(), size: size, selection: two)
        #expect(isShown(bench.terminals[0], in: second))
        #expect(session.window == two.id)
        // "Show Here" of the first window.
        session.show(in: one.id)
        await settle()
        #expect(isShown(bench.terminals[0], in: first))
        first.close()
        second.close()
        #expect(bench.terminals.count == 1)
    }

    // spectra-scenario: agent-sessions / Moving focus / four panes in a square
    @Test("four panes in a square")
    func focusInFourPanes() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        // In the order of the terminals: top left, bottom left, bottom right, top right.
        bench.store.change(account) { sessions in
            let first = sessions.activePane!.id
            sessions.split(.down)
            sessions.split(.right)
            sessions.activate(pane: first)
            sessions.split(.right)
            sessions.activate(pane: first)
        }
        let window = await show(SessionArea(), size: .init(width: 800, height: 600))
        let sessions = bench.store.sessions(of: account).panes.map {
            bench.store.session(for: $0.id, of: account)
        }
        for session in sessions { await session.settled() }
        await settle()
        func focused() -> UUID? {
            sessions.first { $0.terminal?.view === window.firstResponder }?.id
        }
        let ids = sessions.map(\.id)
        #expect(focused() == ids[0])
        var visited: [Int?] = []
        for command in [SessionCommand.focusRight, .focusDown, .focusLeft, .focusLeft] {
            command.perform(in: bench.store, selection)
            await settle()
            visited.append(focused().flatMap(ids.firstIndex))
        }
        #expect(visited == [3, 2, 1, 1])
        window.close()
    }

    @Test("the keys do not go to the old pane while a new one starts")
    func focusOfANewPane() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let window = await show(SessionArea(), size: .init(width: 600, height: 400))
        await bench.store.session(for: try #require(bench.activePane(account)?.id), of: account).settled()
        await settle()
        #expect(window.firstResponder === bench.terminals[0].view)

        bench.makeTerminal = {
            let terminal = FakeTerminal()
            terminal.fails = true
            return terminal
        }
        bench.store.change(account) { $0.split(.right) }
        await settle()
        #expect(window.firstResponder !== bench.terminals[0].view)
        #expect(isShown(bench.terminals[0], in: window))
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

    @Test("Escape closes a pane whose claude has ended, and only that one")
    func closingWithEscape() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.change(account) { $0.split(.right) }
        let window = await show(SessionArea(), size: .init(width: 600, height: 400))
        for pane in bench.store.sessions(of: account).panes {
            await bench.store.session(for: pane.id, of: account).settled()
        }
        let active = try #require(bench.activePane(account)?.id)
        bench.terminals.forEach { $0.onExit(0) }
        await settle()
        try press("\u{1B}", code: 53, in: window)
        await settle()
        let left = bench.store.sessions(of: account).panes.map(\.id)
        #expect(left.count == 1 && !left.contains(active))
        window.close()
    }

    @Test("a pane without claude starts when the path to one is imported")
    func programFoundLater() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.program = nil
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let window = await show(SessionArea(), size: .init(width: 600, height: 400))
        let session = bench.store.session(for: try #require(bench.activePane(account)?.id), of: account)
        await session.settled()
        #expect(session.state == .stopped(.noProgram))
        await settle()
        bench.settings.adopt(.init(claudePath: "/bin/sh", arguments: [], skipsPermissions: false))
        await settle()
        await session.settled()
        #expect(session.state == .running)
        window.close()
    }

    @Test("a pane that was not shown when the path was imported starts when it is")
    func programFoundWhileHidden() async throws {
        let account = try bench.account("a")
        bench.program = nil
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let window = UUID()
        let session = try #require(await bench.show(account, in: window).first)
        #expect(session.state == .stopped(.noProgram))
        session.hide(in: window)
        bench.program = "/bin/sh"
        await bench.show(account, in: window)
        #expect(session.state == .running)
    }

    // spectra-scenario: session-restore / Another pane is in the conversation / going there inside claude
    @Test("going there inside claude")
    func sharingIsShown() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.change(account) { $0.split(.right) }
        let window = await show(SessionArea(), size: .init(width: 700, height: 400))
        let sessions = bench.store.sessions(of: account).panes.map {
            bench.store.session(for: $0.id, of: account)
        }
        for session in sessions { await session.settled() }
        await settle()
        // The notice takes its space from the terminal.
        func heights() -> [CGFloat] { sessions.map { $0.terminal?.view?.frame.height ?? 0 } }
        let before = heights(), second = try #require(sessions[1].conversation)
        try bench.report(try #require(sessions[0].conversation), for: sessions[1].id)
        sessions[1].readReport()
        await settle()
        #expect(heights()[0] == before[0] && heights()[1] < before[1])
        try bench.report(second, for: sessions[1].id)
        sessions[1].readReport()
        await settle()
        #expect(heights() == before)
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

    @Test("without an account, the sidebar still lists the projects")
    func sidebarWithoutAccount() async throws {
        func drawn() -> Data? {
            ImageRenderer(content: ProjectSidebarList(projects: bench.projects.projects, store: bench.store)
                .frame(width: 200, height: 100)).nsImage?.tiffRepresentation
        }
        let empty = drawn()
        try bench.projects.add([Project(path: "/work/alpha", name: "")])
        #expect(drawn() != empty)
    }

    @Test("a project in the sidebar is opened")
    func sidebarProject() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        let alpha = try bench.folder("alpha")
        bench.store.openProject(at: alpha, in: account)
        bench.store.openProject(at: try bench.folder("beta"), in: account)
        let window = await show(ProjectSidebar(), size: .init(width: 200, height: 300))
        try await click(CGPoint(x: 60, y: 18), in: window)
        #expect(bench.store.sessions(of: account).activeProject?.path == alpha)
        window.close()
    }

    // spectra-scenario: agent-sessions / Renaming a tab that is not shown / a tab of another project
    @Test("a tab of another project")
    func renamingInTheSidebar() async throws {
        let account = try bench.account("a")
        selection.accountId = account
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let tab = try #require(bench.store.sessions(of: account).activeTab)
        let beta = try bench.folder("beta")
        bench.store.openProject(at: beta, in: account)
        let window = await show(
            HStack(spacing: 0) {
                ProjectSidebar().frame(width: 200)
                SessionArea()
            }, size: .init(width: 700, height: 400))
        await bench.store.session(for: try #require(bench.activePane(account)?.id), of: account).settled()
        await settle()
        selection.renaming = .init(tab: tab.id, place: .sidebar)
        await settle()
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.insertText("Docs", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        editor.insertNewline(nil)
        await settle()
        let sessions = bench.store.sessions(of: account)
        #expect(sessions.projects.first?.tabs.first?.name == "Docs")
        #expect(sessions.activeProject?.path == beta)
        #expect(bench.terminals.map(\.started?.workingDirectory) == [beta])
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
