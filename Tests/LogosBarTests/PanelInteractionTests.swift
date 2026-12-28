import AppKit
import Testing
@testable import LogosBar

@Suite @MainActor
struct PanelInteractionTests {
    /// macOS parks an icon outside the screen when the menu bar has no room for it.
    // spectra-scenario: cswap-switcher / Opening without a workspace / where the panel opens
    @Test(arguments: [
        (NSRect(x: 1200, y: 1085, width: 24, height: 32), 919.0),
        (NSRect(x: 1700, y: 1085, width: 24, height: 32), 1134.0),
        (NSRect(x: 0, y: -33, width: 24, height: 33), 571.0),
        (nil, 571.0)
    ] as [(NSRect?, Double)])
    func opensBelowTheIconOrInTheMiddle(icon: NSRect?, x: Double) {
        let screen = NSRect(x: 0, y: 0, width: 1728, height: 1117)
        let visible = NSRect(x: 0, y: 37, width: 1728, height: 1047)
        let frame = SwitcherPanel.frame(below: icon, on: screen, visible: visible)
        #expect(frame == NSRect(x: x, y: 444, width: 586, height: 634))
        let small = SwitcherPanel.frame(below: icon, on: screen, visible: NSRect(x: 0, y: 0, width: 400, height: 300))
        #expect(small == NSRect(x: 8, y: 6, width: 384, height: 288))
    }

    @Test func suggestionCanBeFoundByDisplayedNumberWithoutSwitching() async {
        let fake = ScriptedCswap([.list(), .suggestion])
        let model = SwitcherModel { fake }
        await model.refresh()
        model.query = "Lab"
        await model.preview()
        #expect(model.suggestion == .result(.suggested(7)))
        model.query = "#7"
        #expect(model.visibleRows.map(\.id.number) == [7])
        #expect(model.active?.id.number == 2)
        #expect(await fake.commands == [.list, .preview])
    }

    @Test func searchAndNavigationNeverChangeSharedLogin() async throws {
        let fake = ScriptedCswap([.list()])
        let model = SwitcherModel { fake }
        await model.refresh()
        let target = try #require(model.rows.last?.id)
        model.query = "Studio"
        #expect(model.visibleRows.map(\.id) == [target])
        #expect(model.active?.id.number == 2)
        model.moveFocus(.next)
        #expect(model.focusedAccount == target)
        model.order = .weeklyUrgency
        model.query = "not-found"
        model.moveFocus(.previous)
        #expect(model.visibleRows.isEmpty)
        #expect(model.focusedAccount == nil)
        #expect(model.active?.id.number == 2)
        #expect(await fake.commands == [.list])
    }

    @Test func keyboardTracksIdentityAndDropsAReassignedNumber() async {
        let fake = ScriptedCswap([.list(), .reply(CswapFixtures.list(secondOrganization: "changed"))])
        let model = SwitcherModel { fake }
        await model.refresh()
        model.moveFocus(.next)
        #expect(model.focusedAccount?.number == 7)
        model.moveFocus(.next)
        #expect(model.focusedAccount?.number == 7)
        await model.refresh()
        #expect(model.focusedAccount == nil)
        #expect(await fake.commands == [.list, .list])
    }

    // spectra-scenario: cswap-switcher / Empty list
    @Test func emptyListCannotRunActions() async {
        let fake = ScriptedCswap([.reply(Data(#"{"schemaVersion":1,"activeAccountNumber":null,"accounts":[]}"#.utf8))])
        let model = SwitcherModel { fake }
        await model.refresh()
        model.moveFocus(.next)
        await model.preview()
        #expect(model.problem == nil)
        #expect(!model.canAct)
        #expect(model.focusedAccount == nil)
        #expect(await fake.commands == [.list])
    }
}
