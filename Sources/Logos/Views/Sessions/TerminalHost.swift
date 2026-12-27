import AppKit
import SwiftUI

/// Shows the terminal of a session, which exists apart from any view (#152).
struct TerminalHost: NSViewRepresentable {
    let terminal: any PaneTerminal
    let appearance: ResolvedTerminalAppearance
    /// The pane that gets the keys.
    let isActive: Bool
    /// Another value gives the active terminal the focus again.
    let focusRequests: Int

    func makeNSView(context: Context) -> TerminalContainer { TerminalContainer() }

    func updateNSView(_ container: TerminalContainer, context: Context) {
        terminal.show(appearance)
        container.show(terminal, focus: isActive ? focusRequests : nil)
    }

    static func dismantleNSView(_ container: TerminalContainer, coordinator: ()) {
        container.leave()
    }
}

@MainActor
final class TerminalContainer: NSView {
    private weak var terminal: (any PaneTerminal)?
    /// The focus request that was carried out; `nil` while the terminal should not have it.
    private var focus: Int?
    private var isFocusDue = false

    func show(_ terminal: any PaneTerminal, focus: Int?) {
        let isNew = self.terminal !== terminal
        if isNew {
            leave()
            self.terminal = terminal
            if let view = terminal.view { addSubview(view) }
            needsLayout = true
        }
        if focus != nil, isNew || focus != self.focus { isFocusDue = true }
        if focus == nil {
            isFocusDue = false
            // The active pane can be one without a terminal yet, which cannot take the keys away.
            if self.focus != nil, let view = terminal.view,
               (window?.firstResponder as? NSView)?.isDescendant(of: view) == true {
                window?.makeFirstResponder(nil)
            }
        }
        self.focus = focus
        takeFocusIfDue()
    }

    /// Another container may have taken the terminal already.
    func leave() {
        if let view = terminal?.view, view.superview === self { view.removeFromSuperview() }
        terminal = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        takeFocusIfDue()
    }

    override func layout() {
        super.layout()
        // Before it has its place, the container is empty. The terminal keeps its size then:
        // `claude` would lay out everything again for a terminal without columns.
        guard let view = terminal?.view, view.superview === self,
              bounds.width >= 1, bounds.height >= 1, view.frame != bounds
        else { return }
        view.frame = bounds
    }

    private func takeFocusIfDue() {
        guard isFocusDue, window != nil, let terminal, terminal.view?.superview === self else { return }
        isFocusDue = false
        terminal.focus()
    }
}
