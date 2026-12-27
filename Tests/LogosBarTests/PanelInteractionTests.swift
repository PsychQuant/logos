import Foundation
import Testing
@testable import LogosBar

@Suite @MainActor
struct PanelInteractionTests {
    // spectra-scenario: switcher-dock-access / Verify the app and installer roles
    @Test func switcherBundleIsVisibleInDockWithItsOwnIcon() throws {
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: project.appending(path: "LogosBar-Info.plist"))
        let info = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(info["LSUIElement"] as? Bool != true)
        #expect(info["LSBackgroundOnly"] as? Bool != true)
        #expect(info["LSMultipleInstancesProhibited"] as? Bool == true)
        let name = try #require(info["CFBundleIconFile"] as? String)
        let icon = try Data(contentsOf: project.appending(path: "Resources").appending(path: name + ".icns"))
        #expect(icon.starts(with: "icns".utf8))
    }

    @Test func updatingCannotInterruptASharedLoginChange() {
        for status in [SwitcherModel.Status.checking, .switching, .pending, .managing] {
            #expect(LogosBarApp.terminationReply(for: status) == .terminateCancel)
        }
        for status in [SwitcherModel.Status.idle, .confirmed, .unconfirmed, .failed] {
            #expect(LogosBarApp.terminationReply(for: status) == .terminateNow)
        }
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
