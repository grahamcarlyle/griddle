import CoreGraphics

/// The windows a dynamic layout is based on, on every screen, in the same coordinates as `ScreenInfo`.
public struct WindowArrangement: Equatable {
    /// The window about to be moved, taken to be in front of the others.
    public var focused: CGRect?
    /// Every other window on screen, front to back.
    public var others: [CGRect]

    public init(focused: CGRect? = nil, others: [CGRect] = []) {
        self.focused = focused
        self.others = others
    }
}

/// Builds a grid whose lines follow the edges of the windows already on screen.
enum WindowEdgeGrid {
    static let maxColumns = 6
    /// Four rows is also the most that number keys can cover with six columns.
    static let maxRows = 4
    /// Window edges alone never give more rows than letter keys can reach with one key press.
    private static let maxRowsFromEdges = 3

    /// Lines closer together than this would make cells too small to be useful.
    private static let minCellSize = CGSize(width: 160, height: 120)
    /// Edges this close count as one line when judging which lines matter most.
    private static let alignmentTolerance: CGFloat = 20
    /// An edge needs at least this much showing to count, so hidden windows are ignored.
    private static let minVisibleLength: CGFloat = 40

    /// `base` with its grid replaced by one that follows the windows within `area`.
    ///
    /// When the windows give fewer columns or rows than `base` has, the biggest are split evenly
    /// to make it up. The window being moved only counts when it's the only one to be seen.
    static func layout(from base: GridLayout, windows: WindowArrangement, area: CGRect) -> GridLayout {
        var clipped = visibleOthers(in: windows, area: area)
        if clipped.isEmpty, let focused = windows.focused?.intersection(area), !focused.isEmpty {
            clipped = [focused]
        }
        let transposed = clipped.map(\.transposed)

        let columnLines = lines(from: verticalEdges(of: clipped), start: area.minX, end: area.maxX,
                                minGap: minCellSize.width, limit: maxColumns - 1)
        let rowLines = lines(from: verticalEdges(of: transposed), start: area.minY, end: area.maxY,
                             minGap: minCellSize.height, limit: maxRowsFromEdges - 1)
        let columns = split(sizes(lines: columnLines, start: area.minX, end: area.maxX),
                            into: min(base.columns, maxColumns), minSize: minCellSize.width)
        let rows = split(sizes(lines: rowLines, start: area.minY, end: area.maxY),
                         into: min(base.rows, maxRows), minSize: minCellSize.height)

        var layout = GridLayout.uniform(id: base.id, name: base.name, columns: columns.count, rows: rows.count)
        layout.kind = base.kind
        layout.columnWeights = weights(columns)
        layout.rowWeights = weights(rows)
        return layout
    }

    /// The parts of the other windows within `area`, leaving out windows that can't be seen,
    /// including those behind the focused window.
    private static func visibleOthers(in windows: WindowArrangement, area: CGRect) -> [CGRect] {
        let others = windows.others.map { $0.intersection(area) }.filter { !$0.isEmpty }
        let focused = windows.focused.map { [$0] } ?? []
        return others.enumerated().filter { index, window in
            let inFront = focused + others[..<index]
            return !verticalEdges(of: window, behind: inFront).isEmpty
                || !verticalEdges(of: window.transposed, behind: inFront.map(\.transposed)).isEmpty
        }.map(\.element)
    }

    /// Indices of the cells that are at least half covered by other windows.
    static func occupiedCells(in layout: GridLayout, windows: WindowArrangement, on screen: ScreenInfo) -> Set<Int> {
        let others = visibleOthers(in: windows, area: screen.visibleFrame)
        let samples = 10
        var occupied: Set<Int> = []
        for (index, cell) in layout.cells.enumerated() {
            let frame = WindowMover.frame(for: cell, in: layout, on: screen)
            var covered = 0
            for i in 0..<(samples * samples) {
                let point = CGPoint(
                    x: frame.minX + (CGFloat(i % samples) + 0.5) / CGFloat(samples) * frame.width,
                    y: frame.minY + (CGFloat(i / samples) + 0.5) / CGFloat(samples) * frame.height)
                if others.contains(where: { $0.contains(point) }) { covered += 1 }
            }
            if covered * 2 >= samples * samples { occupied.insert(index) }
        }
        return occupied
    }

    // MARK: - Edges

    private struct Edge {
        var position: CGFloat
        var visibleLength: CGFloat
    }

    /// Left and right edges, leaving out any that are hidden behind windows further forward.
    private static func verticalEdges(of windows: [CGRect]) -> [Edge] {
        windows.enumerated().flatMap { index, window in verticalEdges(of: window, behind: Array(windows[..<index])) }
    }

    private static func verticalEdges(of window: CGRect, behind windows: [CGRect]) -> [Edge] {
        [window.minX, window.maxX].compactMap { x in
            let covering = windows.filter { $0.minX < x && x < $0.maxX }
            let length = uncoveredLength(from: window.minY, to: window.maxY, by: covering)
            return length >= minVisibleLength ? Edge(position: x, visibleLength: length) : nil
        }
    }

    private static func uncoveredLength(from start: CGFloat, to end: CGFloat, by windows: [CGRect]) -> CGFloat {
        var length: CGFloat = 0
        var position = start
        for window in windows.sorted(by: { $0.minY < $1.minY }) {
            length += max(0, min(window.minY, end) - position)
            position = max(position, window.maxY)
        }
        return length + max(0, end - position)
    }

    /// Picks the lines with the most window edge along them, keeping cells a usable size.
    private static func lines(from edges: [Edge], start: CGFloat, end: CGFloat,
                              minGap: CGFloat, limit: Int) -> [CGFloat] {
        let ranked = edges
            .map { edge in
                (position: edge.position,
                 shared: edges.filter { abs($0.position - edge.position) <= alignmentTolerance }
                     .reduce(0) { $0 + $1.visibleLength },
                 own: edge.visibleLength)
            }
            .sorted { ($0.shared, $0.own, -$0.position) > ($1.shared, $1.own, -$1.position) }

        var lines: [CGFloat] = []
        for candidate in ranked where lines.count < limit {
            if (lines + [start, end]).allSatisfy({ abs($0 - candidate.position) >= minGap }) {
                lines.append(candidate.position)
            }
        }
        return lines.sorted()
    }

    // MARK: - Weights

    private static func sizes(lines: [CGFloat], start: CGFloat, end: CGFloat) -> [CGFloat] {
        zip([start] + lines, lines + [end]).map { $1 - $0 }
    }

    /// Splits the biggest sizes into equal parts until there are `count` in all.
    /// The boundaries between the original sizes stay where they are.
    private static func split(_ sizes: [CGFloat], into count: Int, minSize: CGFloat) -> [CGFloat] {
        var parts = sizes.map { _ in 1 }
        while parts.reduce(0, +) < count {
            // The first of any equally big ones, so the result doesn't vary
            var biggest = 0
            for i in sizes.indices where sizes[i] / CGFloat(parts[i]) > sizes[biggest] / CGFloat(parts[biggest]) + 0.5 {
                biggest = i
            }
            guard sizes[biggest] / CGFloat(parts[biggest] + 1) >= minSize else { break }
            parts[biggest] += 1
        }
        return zip(sizes, parts).flatMap { size, parts in Array(repeating: size / CGFloat(parts), count: parts) }
    }

    /// Averages 1, like the weights of a saved layout, so Shift+arrow changes them by as much.
    private static func weights(_ sizes: [CGFloat]) -> [Double] {
        let total = sizes.reduce(0, +)
        guard total > 0 else { return sizes.map { _ in 1 } }
        return sizes.map { Double($0 / total) * Double(sizes.count) }
    }
}

private extension CGRect {
    /// Swaps the axes, so horizontal edges can be handled as vertical ones.
    var transposed: CGRect { CGRect(x: minY, y: minX, width: height, height: width) }
}
