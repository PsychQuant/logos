import Foundation
import Testing
@testable import Logos

@Suite("Projects and tabs of an account")
struct AccountSessionsTests {

    private func names(_ sessions: AccountSessions) -> [String?] {
        sessions.activeProject?.tabs.map(\.name) ?? []
    }

    /// The tabs `A`, `B` and `C` of one project; `C` is active.
    private func threeTabs() -> (AccountSessions, [UUID]) {
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        let ids = ["A", "B", "C"].map { name in
            let id = sessions.addTab(in: "/work/alpha")
            sessions.rename(tab: id, to: name)
            return id
        }
        return (sessions, ids)
    }

    // spectra-scenario: agent-sessions / Closing and reopening / closing two of three
    @Test("closing two of three")
    func closingAndReopening() {
        var (sessions, tabs) = threeTabs()
        sessions.select(tab: tabs[1])

        sessions.close(tab: tabs[1])
        #expect(sessions.activeTab?.name == "C")
        sessions.close(tab: tabs[2])
        #expect(sessions.activeTab?.name == "A")

        #expect(sessions.reopenTab()?.name == "C")
        #expect(sessions.reopenTab()?.name == "B")
        #expect(names(sessions) == ["A", "B", "C"])
        #expect(sessions.activeTab?.name == "B")
        #expect(sessions.reopenTab() == nil)
    }

    // spectra-scenario: agent-sessions / Names and order / name and position
    @Test("name and position")
    func renamingAndMoving() {
        var (sessions, tabs) = threeTabs()
        func shown() -> [String] { sessions.activeProject!.tabs.map(\.title) }
        let pane = sessions.activeProject!.tabs[0].activePaneID
        sessions.update(pane: pane) { $0.title = "Reading files" }
        sessions.rename(tab: tabs[0], to: "Docs")
        sessions.move(tab: tabs[0], to: 2)
        #expect(shown() == ["B", "C", "Docs"])
        sessions.rename(tab: tabs[0], to: "  ")
        #expect(shown() == ["B", "C", "Reading files"])
    }

    @Test("a tab without a name or title shows its folder")
    func titleFallsBackToTheFolder() {
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        sessions.addTab(in: "/work/alpha")
        #expect(sessions.activeTab?.title == "alpha")
    }

    @Test("tabs are chosen by number and in turn")
    func choosingTabs() {
        var (sessions, tabs) = threeTabs()
        sessions.selectTab(number: 1)
        #expect(sessions.activeTab?.id == tabs[0])
        sessions.selectTab(number: 9)
        #expect(sessions.activeTab?.id == tabs[0])
        sessions.selectTab(offset: -1)
        #expect(sessions.activeTab?.id == tabs[2])
        sessions.selectTab(offset: 1)
        #expect(sessions.activeTab?.id == tabs[0])
    }

    @Test("closing the last tab leaves the project without one")
    func closingTheLastTab() {
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        let tab = sessions.addTab(in: "/work/alpha")
        sessions.close(tab: tab)
        #expect(sessions.activeTab == nil)
        #expect(sessions.activeProject?.path == "/work/alpha")
    }

    // spectra-scenario: agent-sessions / One pane fills the tab / filling and splitting
    @Test("filling and splitting")
    func fillingTheTab() throws {
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        sessions.addTab(in: "/work/alpha")
        let first = try #require(sessions.activePane)
        sessions.split(.right)
        #expect(sessions.activePane?.id != first.id)
        #expect(sessions.activePane?.folder == first.folder)

        sessions.activate(pane: first.id)
        sessions.toggleFill()
        #expect(sessions.activeTab?.shownPaneIDs == [first.id])
        sessions.split(.down)
        #expect(sessions.activeTab?.shownPaneIDs.count == 3)

        sessions.toggleFill()
        sessions.movePane(offset: 1)
        #expect(sessions.activeTab?.shownPaneIDs.count == 3)
    }

    @Test("a tab with one pane cannot be filled")
    func fillingWithOnePane() {
        var (sessions, _) = threeTabs()
        let before = sessions
        sessions.toggleFill()
        #expect(sessions == before)
    }

    @Test("closing a pane removes its record, and closing the last one its tab")
    func closingPanes() throws {
        var (sessions, tabs) = threeTabs()
        let first = try #require(sessions.activePane?.id)
        sessions.split(.right)
        let second = try #require(sessions.activePane?.id)
        sessions.close(pane: second)
        #expect(sessions.activeTab?.panes.map(\.id) == [first])
        #expect(sessions.activePane?.id == first)
        sessions.close(pane: first)
        #expect(sessions.activeProject?.tabs.map(\.id) == Array(tabs.prefix(2)))
    }

    @Test("a pane of a project that is not shown can be closed and changed")
    func panesElsewhere() throws {
        var (sessions, tabs) = threeTabs()
        let pane = try #require(sessions.activePane?.id)
        sessions.open("/work/beta")
        sessions.update(pane: pane) { $0.conversation = "x" }
        #expect(sessions.pane(pane)?.conversation == "x")
        sessions.close(pane: pane)
        #expect(sessions.projects.first?.tabs.map(\.id) == Array(tabs.prefix(2)))
        #expect(sessions.activeProject?.path == "/work/beta")
    }

    @Test("only the twenty tabs closed last can be reopened")
    func closedTabsAreLimited() {
        var sessions = AccountSessions()
        sessions.open("/work/alpha")
        for _ in 0..<25 { sessions.close(tab: sessions.addTab(in: "/work/alpha")) }
        var count = 0
        while sessions.reopenTab() != nil { count += 1 }
        #expect(count == 20)
    }
}
