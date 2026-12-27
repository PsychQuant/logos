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
                .environment(bench.store).environment(selection))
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
