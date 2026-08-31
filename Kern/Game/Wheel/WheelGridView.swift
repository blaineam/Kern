import KernCore
import SwiftUI

/// The mini crossword. Slots render as subtle empty tiles; when a placement's
/// index enters the filled set, its letters flip in with a small stagger down
/// the word. Cells shared by two placements render once and reveal with
/// whichever word lands first. Scales to whatever space the layout offers.
struct WheelGridView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    struct Cell: Hashable {
        let row: Int
        let col: Int
    }

    private struct Spec {
        var letter: Character
        var placements: [Int]
        var delay: Double
    }

    let puzzle: WheelPuzzle
    let filled: Set<Int>
    let world: World

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 4
            let side = tileSide(in: geo.size, spacing: spacing)
            let specs = cellSpecs()
            SwiftUI.Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
                ForEach(0..<puzzle.rows, id: \.self) { row in
                    GridRow {
                        ForEach(0..<puzzle.cols, id: \.self) { col in
                            if let spec = specs[Cell(row: row, col: col)] {
                                tile(spec, side: side)
                            } else {
                                Color.clear.frame(width: side, height: side)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func tileSide(in size: CGSize, spacing: CGFloat) -> CGFloat {
        let cols = CGFloat(max(puzzle.cols, 1))
        let rows = CGFloat(max(puzzle.rows, 1))
        let fitWidth = (size.width - spacing * (cols - 1)) / cols
        let fitHeight = (size.height - spacing * (rows - 1)) / rows
        return max(min(fitWidth, fitHeight, sizeClass == .regular ? 62 : 44), 10)
    }

    private func cellSpecs() -> [Cell: Spec] {
        var specs = [Cell: Spec]()
        for (index, placement) in puzzle.placements.enumerated() {
            for (offset, letter) in placement.word.enumerated() {
                let cell = placement.across
                    ? Cell(row: placement.row, col: placement.col + offset)
                    : Cell(row: placement.row + offset, col: placement.col)
                let delay = Double(offset) * 0.05
                if var spec = specs[cell] {
                    spec.placements.append(index)
                    spec.delay = min(spec.delay, delay)
                    specs[cell] = spec
                } else {
                    specs[cell] = Spec(letter: letter, placements: [index], delay: delay)
                }
            }
        }
        return specs
    }

    private func tile(_ spec: Spec, side: CGFloat) -> some View {
        let revealed = spec.placements.contains { filled.contains($0) }
        let radius = side * 0.18
        return ZStack {
            RoundedRectangle(cornerRadius: radius)
                .fill(world.tileFace.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(world.tileFace.opacity(0.3), lineWidth: 1))
                .opacity(revealed ? 0 : 1)
            ZStack {
                RoundedRectangle(cornerRadius: radius)
                    .fill(world.tileFace)
                Text(verbatim: String(spec.letter).uppercased())
                    .font(.system(size: side * 0.52, weight: .semibold, design: .rounded))
                    .foregroundStyle(world.tileInk)
                    .minimumScaleFactor(0.5)
            }
            .opacity(revealed ? 1 : 0)
            .rotation3DEffect(
                .degrees(revealed || reduceMotion ? 0 : -88),
                axis: (x: 1, y: 0, z: 0),
                perspective: 0.4)
        }
        .frame(width: side, height: side)
        .animation(revealAnimation(delay: spec.delay), value: revealed)
        .accessibilityLabel(revealed
            ? Text(verbatim: String(spec.letter).uppercased())
            : Text("Blank tile"))
    }

    private func revealAnimation(delay: Double) -> Animation {
        reduceMotion
            ? .easeInOut(duration: 0.3).delay(delay)
            : .spring(response: 0.45, dampingFraction: 0.7).delay(delay)
    }
}
