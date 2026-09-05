import KernCore
import SwiftUI

/// The Chain letter grid: renders tiles in the world's palette, hosts the
/// path-building drag, and shows the selection three ways at once — a tint,
/// a drawn border, and a connecting stroke through tile centers — so state
/// never signals by color alone. Stays square and scales to whatever space
/// the parent offers (iPhone portrait through iPad windows).
struct ChainBoardView: View {
    let puzzle: ChainPuzzle
    let world: World
    @Binding var drag: ChainDragModel
    let pulsingTiles: Set<Int>
    let hintPath: [Int]?
    /// The ambient assist: one tile wiggled because a word starts there.
    var nudgeTile: Int? = nil
    /// The traveling spotlight: steps along hintPath, spelling the word.
    @State private var hintSpot: Int?
    /// Tiles the current hint has already stepped through — the word stays readable.
    @State private var hintTrail: [Int] = []
    let isEnabled: Bool
    /// Called with the new path length whenever the drag changes it.
    let onPathChanged: (Int) -> Void
    let onRelease: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// Boards stay readable; beyond this they just get sparse — but iPad
    /// earns a bigger stage.
    private var maxSide: CGFloat { sizeClass == .regular ? 780 : 560 }
    /// A touch counts for a tile only within this fraction of the cell around
    /// its center, so diagonal drags can't clip an orthogonal neighbor.
    private static let hitRadiusFraction: CGFloat = 0.38

    var body: some View {
        boardBody
            .task(id: hintPath) {
                hintSpot = nil
                hintTrail = []
                guard let path = hintPath, !path.isEmpty else { return }
                // 170ms a tile with one dot moving was gone before you could read it.
                // Each tile now holds, the path stays lit behind it, and the finished
                // word sits on the board for a beat before the second pass.
                for pass in 0..<2 {
                    hintTrail = []
                    for tile in path {
                        hintSpot = tile
                        hintTrail.append(tile)
                        try? await Task.sleep(for: .milliseconds(pass == 0 ? 380 : 300))
                        if Task.isCancelled { hintSpot = nil; hintTrail = []; return }
                    }
                    hintSpot = nil
                    try? await Task.sleep(for: .milliseconds(1_100))
                    if Task.isCancelled { hintTrail = []; return }
                }
                hintSpot = nil
                hintTrail = []
            }
    }

    private var boardBody: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height, maxSide)
            if side > 0 {
                board(side: side)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func board(side: CGFloat) -> some View {
        let cell = side / CGFloat(puzzle.size)
        return ZStack {
            ForEach(0..<puzzle.letters.count, id: \.self) { index in
                tile(index, cell: cell)
                    .position(center(of: index, cell: cell))
            }
            pathStroke(cell: cell)
                .allowsHitTesting(false)
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .gesture(pathGesture(side: side), isEnabled: isEnabled)
        .animation(
            reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.22, dampingFraction: 0.6),
            value: drag.path)
        .animation(
            reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.3, dampingFraction: 0.45),
            value: pulsingTiles)
    }

    private func tile(_ index: Int, cell: CGFloat) -> some View {
        let selected = drag.path.contains(index)
        let pulsing = pulsingTiles.contains(index)
        let hinted = hintSpot == index || nudgeTile == index
        let trailed = hintTrail.contains(index)
        let size = cell * 0.88
        let corner = size * 0.22
        return ZStack {
            RoundedRectangle(cornerRadius: corner)
                .fill(world.tileFace)
            if selected || pulsing || trailed {
                RoundedRectangle(cornerRadius: corner)
                    .fill(world.accent.opacity(selected ? 0.3 : (trailed ? 0.24 : 0.22)))
                RoundedRectangle(cornerRadius: corner)
                    .strokeBorder(world.accent,
                                  lineWidth: trailed && !selected ? max(1.5, cell * 0.03)
                                                                  : max(2, cell * 0.045))
            }
            Text(verbatim: ChainPuzzle.printed(puzzle.letters[index]))
                .font(.system(size: cell * 0.34, weight: .semibold, design: .rounded))
                .foregroundStyle(world.tileInk)
                .minimumScaleFactor(0.6)
        }
        .frame(width: size, height: size)
        .scaleEffect(scale(selected: selected, pulsing: pulsing))
        .shadow(
            color: world.backgroundTop.opacity(selected ? 0.35 : 0),
            radius: cell * 0.08, y: cell * 0.03)
        .hintWiggle(hinted, accent: world.accent)
        .accessibilityLabel(tileLabel(puzzle.letters[index]))
    }

    private func tileLabel(_ tile: Character) -> Text {
        Text(verbatim: ChainPuzzle.printed(tile))
    }

    private func scale(selected: Bool, pulsing: Bool) -> CGFloat {
        guard !reduceMotion else { return 1 }
        if pulsing { return 1.09 }
        if selected { return 1.06 }
        return 1
    }

    private func pathStroke(cell: CGFloat) -> some View {
        Path { stroke in
            guard let first = drag.path.first else { return }
            stroke.move(to: center(of: first, cell: cell))
            for index in drag.path.dropFirst() {
                stroke.addLine(to: center(of: index, cell: cell))
            }
        }
        .stroke(
            world.accent.opacity(0.5),
            style: StrokeStyle(lineWidth: cell * 0.12, lineCap: .round, lineJoin: .round))
    }

    private func center(of index: Int, cell: CGFloat) -> CGPoint {
        CGPoint(
            x: (CGFloat(index % puzzle.size) + 0.5) * cell,
            y: (CGFloat(index / puzzle.size) + 0.5) * cell)
    }

    private func pathGesture(side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                guard let index = tileIndex(at: value.location, side: side) else { return }
                let before = drag.path.count
                drag.touch(index, size: puzzle.size)
                if drag.path.count != before { onPathChanged(drag.path.count) }
            }
            .onEnded { _ in onRelease() }
    }

    private func tileIndex(at point: CGPoint, side: CGFloat) -> Int? {
        let cell = side / CGFloat(puzzle.size)
        let col = Int((point.x / cell).rounded(.down))
        let row = Int((point.y / cell).rounded(.down))
        guard (0..<puzzle.size).contains(row), (0..<puzzle.size).contains(col) else { return nil }
        let index = row * puzzle.size + col
        let center = center(of: index, cell: cell)
        let dx = point.x - center.x
        let dy = point.y - center.y
        let radius = cell * Self.hitRadiusFraction
        return dx * dx + dy * dy <= radius * radius ? index : nil
    }
}
