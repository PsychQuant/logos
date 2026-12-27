import SwiftUI

/// The panes of a tab, with borders that can be moved.
struct SplitPanesView: View {
    fileprivate static let space = "logos.split"

    let tab: TabRecord
    let account: String

    @Environment(SessionStore.self) private var store
    /// The border that is being moved. Its place is saved when it is let go.
    @State private var moving: (border: UUID, position: Double)?

    var body: some View {
        GeometryReader { geometry in
            let layout = shownLayout
            let frames = layout.frames(in: CGRect(origin: .zero, size: geometry.size))
            ZStack(alignment: .topLeading) {
                // One list for every arrangement: a terminal stays where it is when a pane is
                // added beside it.
                ForEach(tab.shownPaneIDs, id: \.self) { id in
                    let frame = frames[id] ?? .zero
                    PaneView(
                        session: store.session(for: id, of: account),
                        isActive: id == tab.activePaneID,
                        marksActive: tab.shownPaneIDs.count > 1)
                        // A reopened pane has another session.
                        .id(ObjectIdentifier(store.session(for: id, of: account)))
                        .padding(borderGaps(of: frame, in: geometry.size))
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
                ForEach(layout.borders(in: CGRect(origin: .zero, size: geometry.size))) { border in
                    PaneBorder(border: border) { position in
                        moving = (border.id, position)
                    } onEnd: {
                        if let moving {
                            store.change(account) { $0.moveBorder(moving.border, to: moving.position) }
                        }
                        moving = nil
                    }
                }
            }
            .coordinateSpace(.named(Self.space))
        }
    }

    private var shownLayout: PaneLayout {
        if let filled = tab.filledPaneID { return .pane(filled) }
        return moving.map { tab.layout.moving($0.border, to: $0.position) } ?? tab.layout
    }

    /// Room for half of the line between two panes.
    private func borderGaps(of frame: CGRect, in size: CGSize) -> EdgeInsets {
        let half = PaneBorder.thickness / 2
        return EdgeInsets(
            top: frame.minY > 1 ? half : 0, leading: frame.minX > 1 ? half : 0,
            bottom: frame.maxY < size.height - 1 ? half : 0,
            trailing: frame.maxX < size.width - 1 ? half : 0)
    }
}

private struct PaneBorder: View {
    static let thickness: CGFloat = 2
    private static let grip: CGFloat = 8

    let border: PaneLayout.Border
    let onMove: (Double) -> Void
    let onEnd: () -> Void

    var body: some View {
        let group = border.group
        let isUpright = border.side == .right
        Color.clear
            .overlay {
                Rectangle()
                    .fill(Color.secondary.opacity(0.4))
                    .frame(width: isUpright ? Self.thickness : nil, height: isUpright ? nil : Self.thickness)
            }
            .contentShape(.rect)
            .pointerStyle(isUpright ? .columnResize : .rowResize)
            .frame(width: isUpright ? Self.grip : group.width, height: isUpright ? group.height : Self.grip)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(SplitPanesView.space))
                    .onChanged { drag in
                        onMove(isUpright
                            ? (drag.location.x - group.minX) / group.width
                            : (drag.location.y - group.minY) / group.height)
                    }
                    .onEnded { _ in onEnd() })
            .offset(
                x: isUpright ? group.minX + group.width * border.position - Self.grip / 2 : group.minX,
                y: isUpright ? group.minY : group.minY + group.height * border.position - Self.grip / 2)
            .accessibilityHidden(true)
    }
}
