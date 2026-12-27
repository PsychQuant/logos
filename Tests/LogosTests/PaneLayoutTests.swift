import CoreGraphics
import Foundation
import Testing
@testable import Logos

@Suite("Pane layout")
struct PaneLayoutTests {

    private let one = UUID(), two = UUID(), three = UUID(), four = UUID()

    // spectra-scenario: agent-sessions / Splitting and closing / three panes to two
    @Test("three panes to two")
    func closingGivesSpaceToTheNeighbor() throws {
        let layout = PaneLayout.pane(one)
            .splitting(one, .right, adding: two)
            .splitting(two, .down, adding: three)
        #expect(layout.frames() == [
            one: CGRect(x: 0, y: 0, width: 0.5, height: 1),
            two: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
            three: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        ])

        let closed = try #require(layout.removing(two))
        #expect(closed.neighbor == three)
        #expect(closed.layout.frames() == [
            one: CGRect(x: 0, y: 0, width: 0.5, height: 1),
            three: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        ])

        // The tab makes that neighbor the active pane.
        var sessions = AccountSessions()
        sessions.addTab(in: "/work/alpha")
        sessions.split(.right)
        let middle = try #require(sessions.activePane?.id)
        sessions.split(.down)
        let last = try #require(sessions.activePane?.id)
        sessions.activate(pane: middle)
        sessions.close(pane: middle)
        #expect(sessions.activePane?.id == last)
        sessions.split(.down)
        sessions.close(pane: sessions.activePane!.id)
        #expect(sessions.activePane?.id == last)
    }

    @Test("the last pane cannot be removed, and an unknown one changes nothing")
    func removingWithoutNeighbor() {
        #expect(PaneLayout.pane(one).removing(one) == nil)
        #expect(PaneLayout.pane(one).splitting(two, .right, adding: three) == .pane(one))
        #expect(PaneLayout.pane(one).splitting(one, .right, adding: two).removing(three) == nil)
    }

    // spectra-scenario: agent-sessions / Sizes / border positions
    @Test("border positions", arguments: [(0.3, 0.3), (0.02, 0.1), (0.99, 0.9)])
    func borderPositions(moved: Double, result: Double) throws {
        let layout = PaneLayout.pane(one).splitting(one, .right, adding: two)
        let border = try #require(layout.borders().first)
        let frames = layout.moving(border.id, to: moved).frames()
        #expect(frames[one]?.width == CGFloat(result))
    }

    @Test("a position that is not a number is ignored")
    func borderNotANumber() throws {
        let layout = PaneLayout.pane(one).splitting(one, .right, adding: two)
        let border = try #require(layout.borders().first)
        #expect(layout.moving(border.id, to: .nan) == layout)
    }

    // spectra-scenario: agent-sessions / Sizes / three in a row made equal
    @Test("three in a row made equal")
    func equalSizes() {
        let layout = PaneLayout.pane(one)
            .splitting(one, .right, adding: two)
            .splitting(two, .right, adding: three)
        let widths = layout.equalized().frames().values.map(\.width)
        #expect(widths.allSatisfy { abs($0 - 1.0 / 3) < 1e-9 })
        #expect(widths.count == 3)
    }

    // spectra-scenario: agent-sessions / Sizes / one beside two made equal
    @Test("one beside two made equal")
    func equalAreas() {
        let layout = PaneLayout.pane(one)
            .splitting(one, .right, adding: two)
            .splitting(two, .down, adding: three)
        let frames = layout.equalized().frames()
        #expect(frames.count == 3)
        #expect(frames.values.allSatisfy { abs($0.width * $0.height - 1.0 / 3) < 1e-9 })
        #expect(abs((frames[one]?.width ?? 0) - 1.0 / 3) < 1e-9)
    }

    // spectra-scenario: agent-sessions / Moving focus / four panes in a square
    @Test("four panes in a square")
    func nearestInDirection() {
        let layout = PaneLayout.pane(one)
            .splitting(one, .right, adding: two)
            .splitting(one, .down, adding: three)
            .splitting(two, .down, adding: four)
        #expect(layout.pane(.right, of: one) == two)
        #expect(layout.pane(.down, of: two) == four)
        #expect(layout.pane(.left, of: four) == three)
        #expect(layout.pane(.left, of: three) == nil)
        #expect(layout.pane(.up, of: three) == one)

        var sessions = AccountSessions()
        sessions.addTab(in: "/work/alpha")
        let first = sessions.activePane!.id
        sessions.split(.down)
        let third = sessions.activePane!.id
        sessions.split(.right)
        let fourth = sessions.activePane!.id
        sessions.activate(pane: first)
        sessions.split(.right)
        let second = sessions.activePane!.id
        sessions.activate(pane: first)
        let visited = [PaneLayout.Direction.right, .down, .left, .left].map { direction in
            sessions.movePane(direction)
            return sessions.activePane!.id
        }
        #expect(visited == [second, fourth, third, third])
    }

    @Test("next and previous go around")
    func cycling() {
        let layout = PaneLayout.pane(one)
            .splitting(one, .right, adding: two)
            .splitting(two, .down, adding: three)
        #expect(layout.paneIDs == [one, two, three])
        #expect(layout.pane(after: three) == one)
        #expect(layout.pane(before: one) == three)
        #expect(PaneLayout.pane(one).pane(after: one) == one)
    }

    @Test("a border knows its group, so that a drag can be turned into a position")
    func borderPlaces() {
        let layout = PaneLayout.pane(one)
            .splitting(one, .right, adding: two)
            .splitting(two, .down, adding: three)
        #expect(layout.borders().map(\.group) == [
            CGRect(x: 0, y: 0, width: 1, height: 1), CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        ])
        #expect(layout.borders().map(\.side) == [.right, .down])
    }
}
