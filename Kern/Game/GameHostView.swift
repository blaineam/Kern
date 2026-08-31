import KernCore
import SwiftUI

/// Hosts today's board for a mode. This build renders live engine output —
/// the real daily puzzle — with interaction landing in the gameplay pass.
struct GameHostView: View {
    let mode: GameMode
    let world: World
    let dictionary: WordDictionary

    @State private var board: Daily.Board?

    var body: some View {
        ZStack {
            world.backgroundGradient.ignoresSafeArea()
            if let board {
                boardView(board)
            } else {
                ProgressView()
                    .tint(world.tileFace)
            }
        }
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let mode = mode
            let dictionary = dictionary
            board = await Task.detached {
                Daily.board(mode: mode, dictionary: dictionary)
            }.value
        }
    }

    private var title: String {
        switch mode {
        case .wheel: String(localized: "Wheel")
        case .search: String(localized: "Search")
        case .chain: String(localized: "Chain")
        }
    }

    @ViewBuilder
    private func boardView(_ board: Daily.Board) -> some View {
        VStack(spacing: 24) {
            Spacer()
            switch mode {
            case .chain:
                if let chain = board.chain { chainGrid(chain) }
            case .search:
                if let search = board.search { searchGrid(search) }
            case .wheel:
                if let wheel = board.wheel { wheelBoard(wheel) }
            }
            Text("Par \(board.parPoints) · \(WorldCatalog.world(for: board.world).displayName)")
                .font(.footnote.smallCaps())
                .foregroundStyle(world.tileFace.opacity(0.6))
            Spacer()
        }
        .padding()
    }

    private func chainGrid(_ chain: ChainPuzzle) -> some View {
        grid(size: chain.size) { index in
            tile(String(ChainPuzzle.spelled(chain.letters[index])).uppercased(), large: true)
        }
    }

    private func searchGrid(_ search: SearchPuzzle) -> some View {
        grid(size: search.size) { index in
            tile(String(search.letters[index]).uppercased(), large: false)
        }
    }

    private func wheelBoard(_ wheel: WheelPuzzle) -> some View {
        VStack(spacing: 32) {
            // The crossword: empty slots to fill, revealed as words are found.
            SwiftUI.Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(0..<wheel.rows, id: \.self) { row in
                    GridRow {
                        ForEach(0..<wheel.cols, id: \.self) { col in
                            if cellUsed(wheel, row, col) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(world.tileFace.opacity(0.9))
                                    .frame(width: 30, height: 30)
                            } else {
                                Color.clear.frame(width: 30, height: 30)
                            }
                        }
                    }
                }
            }
            ZStack {
                Circle()
                    .stroke(world.tileFace.opacity(0.35), lineWidth: 1.5)
                    .frame(width: 220, height: 220)
                ForEach(Array(wheel.wheelLetters.enumerated()), id: \.offset) { index, letter in
                    let angle = Double(index) / Double(wheel.wheelLetters.count) * 2 * .pi - .pi / 2
                    tile(String(letter).uppercased(), large: true)
                        .offset(x: cos(angle) * 82, y: sin(angle) * 82)
                }
            }
        }
    }

    private func cellUsed(_ wheel: WheelPuzzle, _ row: Int, _ col: Int) -> Bool {
        wheel.placements.contains { p in
            if p.across {
                p.row == row && col >= p.col && col < p.col + p.word.count
            } else {
                p.col == col && row >= p.row && row < p.row + p.word.count
            }
        }
    }

    private func grid(size: Int, @ViewBuilder cell: @escaping (Int) -> some View) -> some View {
        SwiftUI.Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<size, id: \.self) { row in
                GridRow {
                    ForEach(0..<size, id: \.self) { col in
                        cell(row * size + col)
                    }
                }
            }
        }
    }

    private func tile(_ text: String, large: Bool) -> some View {
        Text(verbatim: text)
            .font(.system(size: large ? 24 : 15, weight: .semibold, design: .rounded))
            .foregroundStyle(world.tileInk)
            .frame(width: large ? 52 : 34, height: large ? 52 : 34)
            .background(world.tileFace, in: RoundedRectangle(cornerRadius: large ? 12 : 7))
    }
}
