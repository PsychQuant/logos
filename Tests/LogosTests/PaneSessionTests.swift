import AppKit
import Foundation
import LogoSwitch
import Testing
@testable import Logos

@Suite("Running sessions", .serialized)
@MainActor
final class PaneSessionTests {

    private let bench = SessionBench()
    deinit { try? FileManager.default.removeItem(atPath: bench.directory) }

    // spectra-scenario: agent-sessions / Moving between tabs / three tabs, two visited
    @Test("three tabs, two visited")
    func switchingTabs() async throws {
        let account = try bench.account("a"), alpha = try bench.folder("alpha")
        bench.store.openProject(at: alpha, in: account)
        let first = try #require(bench.store.sessions(of: account).activeTab?.id)
        bench.store.change(account) { sessions in
            sessions.addTab(in: alpha)
            sessions.addTab(in: alpha)
            sessions.select(tab: first)
        }
        let tabs = try #require(bench.store.sessions(of: account).activeProject?.tabs)
        let window = UUID()
        for tab in [first, tabs[1].id, first] {
            let before = bench.activePane(account)!.id
            bench.store.change(account) { $0.select(tab: tab) }
            let shown = await bench.show(account, in: window)
            // As in a window, which takes the old tab away after it shows the new one.
            if before != shown[0].id { bench.store.session(for: before, of: account).hide(in: window) }
            await bench.store.settled()
            #expect(shown[0].window == window)
        }

        #expect(tabs.count == 3)
        #expect(tabs.map { bench.store.isRunning(anyOf: $0.layout.paneIDs) } == [true, true, false])
        #expect(bench.terminals.count == 2)
        #expect(bench.terminals.allSatisfy { $0.started != nil && $0.requests.isEmpty })
        #expect(bench.terminals[0].started?.workingDirectory == alpha)
    }

    @Test("a window that goes away late does not take the terminal from another")
    func twoWindows() async throws {
        let account = try bench.account("a"), one = UUID(), two = UUID()
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account, in: one).first)
        #expect(session.window == one)
        await bench.show(account, in: two)
        #expect(session.window == two)
        // The first window goes away late; that must not take the terminal from the second.
        session.hide(in: one)
        #expect(session.window == two)
        await bench.show(account, in: one)
        #expect(session.window == one)
        session.hide(in: one)
        #expect(session.window == nil)
        #expect(bench.terminals.count == 1)
    }

    // spectra-scenario: agent-sessions / Closing a running session / one of two panes
    @Test("one of two panes")
    func closingPanes() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let first = try #require(bench.activePane(account)?.id)
        bench.store.change(account) { $0.split(.right) }
        await bench.show(account)
        #expect(bench.gatewayLog.all == ["start"])

        bench.store.change(account) { $0.close(pane: first) }
        await bench.store.settled()
        #expect(bench.terminals.map(\.requests) == [["stop"], []])
        #expect(bench.gatewayLog.all == ["start"])

        let tab = try #require(bench.store.sessions(of: account).activeTab?.id)
        bench.store.change(account) { $0.close(tab: tab) }
        await bench.store.settled()
        #expect(bench.terminals.map(\.requests) == [["stop"], ["stop"]])
        #expect(bench.gatewayLog.all == ["start", "stop"])
    }

    // spectra-scenario: agent-sessions / Closing a running session / when closing asks
    @Test("when closing asks", arguments: [
        (["running"], true), (["not started"], false), (["ended"], false), (["ended", "running"], true)
    ])
    func closingAsks(states: [String], asks: Bool) async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        if states.count == 2 { bench.store.change(account) { $0.split(.right) } }
        if states != ["not started"] { await bench.show(account) }
        for (terminal, state) in zip(bench.terminals, states) where state == "ended" { terminal.onExit(0) }

        let earlier = SessionClosing.ask
        defer { SessionClosing.ask = earlier }
        for agrees in [false, true] {
            var questions = 0
            SessionClosing.ask = { _, _, _ in questions += 1; return agrees }
            guard let tab = bench.store.sessions(of: account).activeTab else { break }
            SessionClosing.close(tab: tab, of: account, in: bench.store)
            #expect(questions == (asks ? 1 : 0))
            let isOpen = bench.store.sessions(of: account).activeTab != nil
            #expect(isOpen == (asks && !agrees))
        }
    }

    /// A terminal around a process that does not react when it is asked to stop.
    private final class Stubborn: PaneTerminal {
        var onChunk: ([UInt8]) -> Void = { _ in }
        var onExit: (Int32?) -> Void = { _ in }
        var onTitle: (String) -> Void = { _ in }
        var onFocus: () -> Void = {}
        let view: NSView? = nil
        let process = Process()

        func start(_ config: ClaudeProcessConfig) -> Bool {
            let ready = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", "trap '' TERM; echo ready; while :; do sleep 0.1; done"]
            process.standardOutput = ready
            process.terminationHandler = { [weak self] _ in
                Task { @MainActor in self?.onExit(nil) }
            }
            try? process.run()
            _ = ready.fileHandleForReading.availableData
            return true
        }

        func send(_ bytes: [UInt8]) {}
        func focus() {}
        func show(_ appearance: ResolvedTerminalAppearance) {}
        func askToStop() { kill(process.processIdentifier, SIGTERM) }
        func forceStop() { kill(process.processIdentifier, SIGKILL) }
    }

    // spectra-scenario: agent-sessions / claude does not react / a process that ignores the request
    @Test("a process that ignores the request")
    func forcedStop() async throws {
        let stubborn = Stubborn()
        bench.makeTerminal = { stubborn }
        bench.grace = .milliseconds(300)
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        await bench.show(account)
        #expect(stubborn.process.isRunning)

        let start = ContinuousClock.now
        bench.store.change(account) { $0.close(tab: $0.activeTab!.id) }
        await bench.store.settled()
        #expect(!stubborn.process.isRunning)
        #expect(ContinuousClock.now - start >= .milliseconds(300))
    }

    // spectra-scenario: session-restore / Panes after a relaunch / what happens to a saved pane
    @Test("what happens to a saved pane")
    func savedPanes() async throws {
        let account = try bench.account("a"), alpha = try bench.folder("alpha")
        let gone = try bench.folder("gone")
        bench.store.openProject(at: alpha, in: account)
        let ids = Dictionary(uniqueKeysWithValues: ["continues", "unused", "lost", "gone"].map {
            ($0, UUID().uuidString.lowercased())
        })
        let saved = { (id: String, used: Bool) in
            self.bench.store.change(account) { sessions in
                let tab = sessions.addTab(in: alpha, folder: id == "gone" ? gone : nil)
                sessions.select(tab: tab)
                sessions.update(pane: sessions.activePane!.id) {
                    $0.conversation = ids[id == "again" ? "continues" : id]
                    $0.isUsed = used
                }
            }
        }
        saved("continues", true)
        saved("unused", false)
        saved("lost", true)
        saved("again", true)
        saved("gone", true)
        try FileManager.default.removeItem(atPath: gone)
        bench.transcripts = [ids["continues"]!, ids["gone"]!]
        bench.restart()

        var outcomes: [String] = []
        for tab in bench.store.sessions(of: account).activeProject!.tabs.dropFirst() {
            bench.store.change(account) { $0.select(tab: tab.id) }
            let count = bench.terminals.count
            let session = try #require(await bench.show(account).first)
            switch session.state {
            case .running:
                #expect(bench.terminals.count == count + 1)
                let terminal = bench.terminals.last!
                outcomes.append(ids.first { $0.value == terminal.argument("--resume") }?.key ?? (
                    terminal.argument("--session-id") == bench.activePane(account)?.next
                        ? "new" : "?"))
            case .stopped(let problem):
                #expect(bench.terminals.count == count)
                outcomes.append("\(problem)")
            default:
                outcomes.append("\(session.state)")
            }
        }
        #expect(outcomes == [
            "continues", "new", "conversationIsGone", "conversationIsOpen", "folderIsGone"
        ])
        #expect(bench.store.sessions(of: account).activeProject?.tabs.count == 6)
    }

    // spectra-scenario: session-restore / claude has ended / continuing after exit
    @Test("continuing after exit")
    func afterExit() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.change(account) { $0.split(.right) }
        let sessions = await bench.show(account)
        let old = bench.terminals.map { $0.argument("--session-id") }
        bench.transcripts = Set(old.compactMap(\.self))
        bench.terminals.forEach { $0.onExit(0) }
        #expect(sessions.map(\.state) == [.ended, .ended])

        sessions[0].restart(.continuing)
        await sessions[0].settled()
        sessions[1].restart(.anew)
        await sessions[1].settled()
        #expect(bench.terminals[2].argument("--resume") == old[0])
        let new = try #require(bench.terminals[3].argument("--session-id"))
        #expect(new != old[1])
        let conversation = { self.bench.store.sessions(of: account).pane(sessions[1].id)?.conversation }
        #expect(conversation() == old[1])
        try bench.report(new, for: sessions[1].id)
        sessions[1].readReport()
        #expect(conversation() == new)
    }

    @Test("a tab closed while it starts gives its gateway back and starts nothing")
    func closedWhileStarting() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let pane = try #require(bench.activePane(account)?.id)
        bench.store.session(for: pane, of: account).show(in: UUID())
        bench.store.change(account) { $0.close(pane: pane) }
        await bench.store.settled()
        #expect(bench.terminals.allSatisfy { $0.started == nil })
        #expect(await bench.gateways.activeAccountIDs.isEmpty)
    }

    @Test("a reopened tab continues its conversation once the old claude is gone")
    func reopening() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let pane = try #require(await bench.show(account).first?.id)
        let id = try #require(bench.terminals[0].argument("--session-id"))
        bench.transcripts = [id]
        bench.store.change(account) { $0.close(pane: pane) }
        bench.store.change(account) { $0.reopenTab() }
        await bench.show(account)
        #expect(bench.terminals[0].requests == ["stop"])
        #expect(bench.terminals[1].argument("--resume") == id)
    }

    /// An account with one project whose `claude` does not react to being asked to stop.
    private func stubbornSession() async throws -> (account: String, session: PaneSession) {
        bench.makeTerminal = {
            let terminal = FakeTerminal()
            terminal.isStubborn = true
            return terminal
        }
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        return (account, try #require(await bench.show(account).first))
    }

    @Test("a report just before closing counts for the reopened tab")
    func reportBeforeClosing() async throws {
        let (account, session) = try await stubbornSession()
        let cleared = "22222222-2222-2222-2222-222222222222", last = "33333333-3333-3333-3333-333333333333"
        try bench.report(cleared, for: session.id)
        bench.store.change(account) { $0.close(pane: session.id) }
        #expect(bench.store.sessions(of: account).pane(session.id)?.conversation == cleared)

        // It can also change after that, for as long as claude ends.
        try bench.report(last, for: session.id)
        bench.transcripts = [last]
        bench.store.change(account) { $0.reopenTab() }
        let reopened = bench.store.session(for: session.id, of: account)
        reopened.show(in: UUID())
        #expect(bench.terminals.count == 1)
        bench.terminals[0].onExit(0)
        await reopened.settled()
        #expect(bench.terminals.last?.argument("--resume") == last)
    }

    @Test("a conversation stays taken until the claude in it is gone")
    func takenWhileClosing() async throws {
        let (account, session) = try await stubbornSession()
        let id = try #require(session.conversation)
        bench.transcripts = [id]
        bench.store.change(account) { $0.addTab(in: $0.activeProject!.path) }
        bench.store.change(account) { sessions in
            sessions.update(pane: sessions.activePane!.id) { $0.conversation = id }
        }
        bench.store.change(account) { $0.close(pane: session.id) }
        let other = try #require(await bench.show(account).first)
        #expect(other.state == .stopped(.conversationIsOpen))
        #expect(bench.store.runningCount(of: account) == 1)
        #expect(bench.store.activity != nil)

        bench.terminals[0].onExit(0)
        #expect(bench.store.runningCount(of: account) == 0)
        #expect(bench.store.activity == nil)
        await bench.store.settled()
        other.restart(.continuing)
        await other.settled()
        #expect(bench.terminals.last?.argument("--resume") == id)
    }

    @Test("a conversation in which claude never answered is used too")
    func usedWithoutAnswer() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        bench.transcripts = [try #require(session.conversation)]
        bench.terminals[0].onExit(0)
        await session.settled()
        #expect(bench.activePane(account)?.isUsed == true)
        bench.transcripts = []
        session.restart(.continuing)
        await session.settled()
        #expect(session.state == .stopped(.conversationIsGone))
    }

    @Test("nothing starts in a pane whose last claude could not be ended")
    func predecessor() async throws {
        bench.grace = .milliseconds(30)
        bench.forcedGrace = .milliseconds(30)
        let (account, session) = try await stubbornSession()
        bench.store.change(account) { $0.close(pane: session.id) }
        await bench.store.settled()
        bench.store.change(account) { $0.reopenTab() }
        let reopened = try #require(await bench.show(account).first)
        #expect(reopened.state == .stopped(.predecessorRuns))
        reopened.restart(.anew)
        await reopened.settled()
        #expect(bench.terminals.count == 1)

        bench.terminals[0].onExit(nil)
        reopened.restart(.anew)
        await reopened.settled()
        #expect(reopened.state == .running)
        #expect(bench.store.runningCount(of: account) == 1)
    }

    @Test("a conversation named by the saved arguments opens once")
    func conversationOfTheArguments() async throws {
        let id = "44444444-4444-4444-4444-44444444ABCD"
        bench.settings.extraArguments = ["--resume=" + id]
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.change(account) { $0.split(.right) }
        let sessions = await bench.show(account)
        #expect(sessions.map(\.state) == [.running, .stopped(.conversationIsOpen)])
        #expect(bench.terminals.count == 1)
        sessions[1].restart(.anew)
        await sessions[1].settled()
        #expect(bench.terminals[1].argument("--session-id") != nil)
    }

    @Test("a new conversation that does not start leaves the one before")
    func failedNewConversation() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        let id = try #require(session.conversation)
        bench.transcripts = [id]
        bench.terminals[0].onTitle("Fix login")
        bench.terminals[0].onExit(0)
        await session.settled()
        bench.makeTerminal = {
            let terminal = FakeTerminal()
            terminal.fails = true
            return terminal
        }
        session.restart(.anew)
        await session.settled()
        #expect(session.state == .stopped(.notStarted))
        let record = try #require(bench.activePane(account))
        #expect(record.conversation == id && record.isUsed && record.title == "Fix login")
    }

    // spectra-scenario: session-restore / A new conversation that does not begin / when the old one stays
    @Test("when the old one stays", arguments: [
        ("nothing", true), ("a report", false), ("a transcript", false)
    ])
    func newConversationThatEndsAtOnce(sign: String, returns: Bool) async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        let old = try #require(session.conversation)
        bench.transcripts = [old]
        bench.terminals[0].onTitle("Fix login")
        bench.terminals[0].onExit(0)
        await session.settled()

        session.restart(.anew)
        await session.settled()
        let new = try #require(session.conversation)
        #expect(new != old)
        // Of a program that starts `claude`, so it says nothing about a conversation.
        bench.terminals[1].onTitle("Starting")
        if sign == "a report" { try bench.report(new, for: session.id) }
        if sign == "a transcript" { bench.transcripts.insert(new) }
        // Logos can be gone before `claude` is, so what is saved until then counts too.
        #expect(bench.activePane(account)?.conversation == old)
        bench.terminals[1].onExit(1)
        await session.settled()
        #expect(bench.activePane(account)?.conversation == (returns ? old : new))
        #expect(bench.activePane(account)?.title == (returns ? "Fix login" : "Starting"))
        session.restart(.continuing)
        await session.settled()
        let record = try #require(bench.activePane(account))
        #expect((record.title == "Fix login") == returns)
        #expect((bench.terminals[2].argument("--resume") == old) == returns)
    }

    // spectra-scenario: session-restore / Another pane is in the conversation / going there inside claude
    @Test("going there inside claude")
    func sharedConversation() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.change(account) { $0.split(.right) }
        let sessions = await bench.show(account)
        let first = try #require(sessions[0].conversation), second = try #require(sessions[1].conversation)
        try bench.report(first, for: sessions[1].id)
        sessions[1].readReport()
        #expect(sessions.map(\.sharesConversation) == [false, true])
        sessions[1].readReport()
        #expect(sessions[1].sharesConversation)
        try bench.report(second, for: sessions[1].id)
        sessions[1].readReport()
        #expect(sessions.map(\.sharesConversation) == [false, false])

        // The same id in another account is another conversation.
        let other = try bench.account("b")
        bench.store.openProject(at: try bench.folder("alpha"), in: other)
        let elsewhere = try #require(await bench.show(other).first)
        try bench.report(first, for: elsewhere.id)
        elsewhere.readReport()
        #expect(!elsewhere.sharesConversation)
    }

    @Test("a pane no longer says that it shares a conversation when the other pane has left it")
    func sharingEnds() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        bench.store.change(account) { $0.split(.right) }
        let sessions = await bench.show(account)
        try bench.report(try #require(sessions[0].conversation), for: sessions[1].id)
        sessions[1].readReport()
        #expect(sessions[1].sharesConversation)
        bench.terminals[0].onExit(0)
        #expect(!sessions[1].sharesConversation)
    }

    @Test("a saved pane that was never used starts a new conversation whatever the saved arguments name")
    func unusedPaneWithSavedArguments() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        await bench.show(account)
        bench.settings.extraArguments = ["--continue"]
        bench.restart()
        await bench.show(account)
        let arguments = try #require(bench.terminals[0].started?.arguments)
        #expect(!arguments.contains("--continue"))
        #expect(bench.terminals[0].argument("--session-id") == bench.activePane(account)?.next)
    }

    // spectra-scenario: session-restore / Logos ends while a new conversation begins / after a crash
    @Test("after a crash", arguments: [true, false])
    func newConversationAfterACrash(isWritten: Bool) async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        let old = try #require(session.conversation)
        bench.transcripts = [old]
        bench.terminals[0].onExit(0)
        await session.settled()
        session.restart(.anew)
        await session.settled()
        let new = try #require(session.conversation)
        if isWritten { bench.transcripts.insert(new) }
        bench.restart()
        await bench.show(account)
        #expect(bench.terminals[0].argument("--resume") == (isWritten ? new : old))
        let record = try #require(bench.activePane(account))
        #expect(record.conversation == (isWritten ? new : old) && record.next == nil)
    }

    @Test("a new conversation is saved with its first message, before there is an answer")
    func firstMessage() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        let old = try #require(session.conversation)
        bench.transcripts = [old]
        bench.terminals[0].onExit(0)
        await session.settled()
        session.restart(.anew)
        await session.settled()
        #expect(bench.activePane(account)?.conversation == old)
        session.usage.onTranscript()
        #expect(bench.activePane(account)?.conversation == session.conversation)
        #expect(session.conversation != old && bench.activePane(account)?.isUsed == true)
    }

    @Test("a pane whose conversation claude picked goes back to the saved arguments")
    func unknownConversation() async throws {
        let account = try bench.account("a")
        bench.settings.extraArguments = ["--continue", "--settings", "s.json"]
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        #expect(bench.activePane(account)?.conversation == nil)
        bench.terminals[0].onExit(0)
        session.restart(.anew)
        await session.settled()
        #expect(bench.terminals[1].argument("--session-id") != nil)
        bench.terminals[1].onExit(1)
        await session.settled()
        session.restart(.continuing)
        await session.settled()
        #expect(bench.terminals[2].started?.arguments.contains("--continue") == true)
    }

    @Test("a claude that cannot be started is no session")
    func notStarted() async throws {
        bench.makeTerminal = {
            let terminal = FakeTerminal()
            terminal.fails = true
            return terminal
        }
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        #expect(session.state == .stopped(.notStarted))
        #expect(bench.store.runningCount(of: account) == 0)
        #expect(bench.gatewayLog.all == ["start", "stop"])
    }

    @Test("a conversation counts as used once it has a transcript")
    func used() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        #expect(bench.activePane(account)?.isUsed == false)
        session.usage.onTranscript()
        #expect(bench.activePane(account)?.isUsed == true)
    }

    @Test("the title loses its moving sign", arguments: [
        ("✳ Fix login", "Fix login"), ("⠂ Fix login", "Fix login"), ("Fix login", "Fix login"),
        // Neither says what the session is about.
        ("✳ ", "alpha"), ("✳ Claude Code", "alpha")
    ])
    func titles(raw: String, shown: String) async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        await bench.show(account)
        bench.terminals[0].onTitle(raw)
        #expect(bench.store.sessions(of: account).activeTab?.title == shown)
    }

    // spectra-scenario: session-restore / Tabs that did not start yet / a title read back
    @Test("a title read back")
    func titleAfterRelaunch() async throws {
        let account = try bench.account("a")
        bench.store.openProject(at: try bench.folder("alpha"), in: account)
        let session = try #require(await bench.show(account).first)
        bench.transcripts = [try #require(session.conversation)]
        bench.terminals[0].onTitle("✳ Fix login")
        bench.restart()
        #expect(bench.store.sessions(of: account).activeTab?.title == "Fix login")
        #expect(bench.terminals.isEmpty)

        // Another conversation is about something else.
        await bench.show(account)
        #expect(bench.store.sessions(of: account).activeTab?.title == "Fix login")
        try bench.report("22222222-2222-2222-2222-222222222222", for: session.id)
        bench.store.session(for: session.id, of: account).readReport()
        #expect(bench.store.sessions(of: account).activeTab?.title == "alpha")
    }
}
