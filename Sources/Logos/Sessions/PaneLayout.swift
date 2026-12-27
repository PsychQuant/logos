import CoreGraphics
import Foundation

/// How the panes of a tab share its space: one pane, or two parts beside or above each other.
///
/// Every place and size is a share of the tab, from 0 to 1, with the origin at the top left.
indirect enum PaneLayout: Codable, Equatable, Sendable {
    case pane(UUID)
    case split(Split)

    struct Split: Codable, Equatable, Sendable {
        let id: UUID
        /// Where `second` is, seen from `first`.
        let side: Side
        /// The share of `first`.
        var fraction: Double
        var first: PaneLayout
        var second: PaneLayout
    }

    enum Side: String, Codable, Sendable { case right, down }
    enum Direction: Sendable { case left, right, up, down }

    /// The border between the two parts of a split.
    struct Border: Equatable, Identifiable {
        let id: UUID
        let side: Side
        let position: Double
        /// The space both parts share.
        let group: CGRect
    }

    static let fractions = 0.1...0.9
    static let whole = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// Every pane has a size, and every border can be told apart.
    var isShowable: Bool {
        let splits = splits
        return splits.allSatisfy { $0.fraction > 0 && $0.fraction < 1 }
            && Set(splits.map(\.id)).count == splits.count
    }

    private var splits: [Split] {
        guard case .split(let split) = self else { return [] }
        return [split] + split.first.splits + split.second.splits
    }

    /// From left to right and top to bottom.
    var paneIDs: [UUID] {
        switch self {
        case .pane(let id): [id]
        case .split(let split): split.first.paneIDs + split.second.paneIDs
        }
    }

    // MARK: Changes

    func splitting(_ pane: UUID, _ side: Side, adding added: UUID) -> PaneLayout {
        switch self {
        case .pane(pane):
            .split(Split(id: UUID(), side: side, fraction: 0.5, first: self, second: .pane(added)))
        case .pane:
            self
        case .split(let split):
            .split(split.mapping { $0.splitting(pane, side, adding: added) })
        }
    }

    /// The layout without this pane, and the pane that got its space. `nil` when it is the only
    /// pane or not one of them.
    func removing(_ pane: UUID) -> (layout: PaneLayout, neighbor: UUID)? {
        guard case .split(var split) = self else { return nil }
        if split.first == .pane(pane) { return (split.second, split.second.paneIDs[0]) }
        if split.second == .pane(pane) { return (split.first, split.first.paneIDs.last!) }
        if let (first, neighbor) = split.first.removing(pane) {
            split.first = first
            return (.split(split), neighbor)
        }
        guard let (second, neighbor) = split.second.removing(pane) else { return nil }
        split.second = second
        return (.split(split), neighbor)
    }

    func moving(_ border: UUID, to position: Double) -> PaneLayout {
        guard case .split(var split) = self, position.isFinite else { return self }
        guard split.id == border else {
            return .split(split.mapping { $0.moving(border, to: position) })
        }
        split.fraction = min(max(position, Self.fractions.lowerBound), Self.fractions.upperBound)
        return .split(split)
    }

    /// All panes get the same area.
    func equalized() -> PaneLayout {
        guard case .split(let split) = self else { return self }
        var equal = split.mapping { $0.equalized() }
        equal.fraction = Double(split.first.count) / Double(count)
        return .split(equal)
    }

    private var count: Int {
        guard case .split(let split) = self else { return 1 }
        return split.first.count + split.second.count
    }

    // MARK: Places

    func frames(in space: CGRect = whole) -> [UUID: CGRect] {
        switch self {
        case .pane(let id):
            return [id: space]
        case .split(let split):
            let (first, second) = split.parts(of: space)
            return split.first.frames(in: first)
                .merging(split.second.frames(in: second)) { first, _ in first }
        }
    }

    func borders(in space: CGRect = whole) -> [Border] {
        guard case .split(let split) = self else { return [] }
        let (first, second) = split.parts(of: space)
        return [Border(id: split.id, side: split.side, position: split.fraction, group: space)]
            + split.first.borders(in: first) + split.second.borders(in: second)
    }

    // MARK: Neighbors

    func pane(after pane: UUID) -> UUID? { self.pane(offset: 1, from: pane) }
    func pane(before pane: UUID) -> UUID? { self.pane(offset: -1, from: pane) }

    private func pane(offset: Int, from pane: UUID) -> UUID? {
        let ids = paneIDs
        return ids.firstIndex(of: pane).map { ids[($0 + offset + ids.count) % ids.count] }
    }

    /// The nearest pane there; of several, the one beside the most of this pane.
    func pane(_ direction: Direction, of pane: UUID) -> UUID? {
        // Places are sums of shares, so panes that touch can be off by a rounding error.
        let rounding = 1e-9
        let frames = frames()
        guard let from = frames[pane] else { return nil }
        let candidates = paneIDs.compactMap { id -> (id: UUID, gap: Double, shared: Double)? in
            guard id != pane, let to = frames[id] else { return nil }
            let gap: Double, shared: Double
            switch direction {
            case .left, .right:
                gap = direction == .left ? from.minX - to.maxX : to.minX - from.maxX
                shared = min(from.maxY, to.maxY) - max(from.minY, to.minY)
            case .up, .down:
                gap = direction == .up ? from.minY - to.maxY : to.minY - from.maxY
                shared = min(from.maxX, to.maxX) - max(from.minX, to.minX)
            }
            return gap > -rounding && shared > rounding ? (id, gap, shared) : nil
        }
        return candidates.min {
            abs($0.gap - $1.gap) > rounding ? $0.gap < $1.gap : $0.shared > $1.shared
        }?.id
    }
}

private extension PaneLayout.Split {
    func mapping(_ change: (PaneLayout) -> PaneLayout) -> Self {
        var split = self
        split.first = change(first)
        split.second = change(second)
        return split
    }

    func parts(of space: CGRect) -> (slice: CGRect, remainder: CGRect) {
        side == .right
            ? space.divided(atDistance: space.width * fraction, from: .minXEdge)
            : space.divided(atDistance: space.height * fraction, from: .minYEdge)
    }
}
