import KernCore
import SwiftUI

/// Hosts today's board for a mode: generates the daily puzzle off-main, owns
/// the session, shows the first-run tutorial, and hands play to the mode view.
struct GameHostView: View {
    let mode: GameMode
    let world: World
    let dictionary: WordDictionary
    var isDaily = true

    @State private var session: GameSession?
    @State private var showTutorial = false

    var body: some View {
        ZStack {
            WorldSceneView(world: world)
                .ignoresSafeArea()
            if let session {
                playView(session)
                if showTutorial {
                    TutorialOverlay(mode: mode, world: world, isPresented: $showTutorial)
                        .zIndex(1)
                }
            } else {
                ProgressView()
                    .tint(world.tileFace)
            }
        }
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if let session, session.finalScore == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        session.requestHint()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "lightbulb.max")
                            Text(verbatim: "\(session.hintsRemaining)")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .contentTransition(.numericText(countsDown: true))
                        }
                    }
                    .disabled(session.hintsRemaining == 0)
                    .foregroundStyle(world.tileFace.opacity(0.9))
                    .accessibilityLabel(Text("Hint, \(session.hintsRemaining) remaining"))
                }
            }
        }
        .task {
            guard session == nil else { return }
            let mode = mode
            let dictionary = dictionary
            let isDaily = isDaily
            let worldID = world.id
            let storeKey = isDaily
                ? "daily.\(mode.rawValue).\(Progress.dayKey(.now))"
                : "free.\(mode.rawValue)"

            // Mid-game progress is sacred: reuse the live session from this
            // run, else (dailies) rehydrate today's snapshot from disk. A
            // finished free session yields a fresh board instead.
            if ScreenshotMode.demoSolveCount == nil,
               let kept = SessionStore.shared.session(for: storeKey),
               isDaily || kept.finalScore == nil {
                self.session = kept
                showTutorial = false
                MusicEngine.shared.start(world: world)
                return
            }

            let board = await Task.detached {
                isDaily
                    ? Daily.board(mode: mode, dictionary: dictionary)
                    : Daily.freeBoard(
                        mode: mode, world: worldID,
                        seed: UInt64(bitPattern: Int64(Date.now.timeIntervalSince1970 * 1000)),
                        dictionary: dictionary)
            }.value
            let session: GameSession
            if isDaily, ScreenshotMode.demoSolveCount == nil,
               let restored = GameSession.restoreDaily(
                   mode: mode, board: board, dictionary: dictionary) {
                session = restored
            } else {
                session = GameSession(
                    mode: mode, board: board, dictionary: dictionary, isDaily: isDaily)
            }
            if ScreenshotMode.demoSolveCount == nil {
                SessionStore.shared.keep(session, for: storeKey)
            }
            self.session = session
            // Captures stage mid-play honestly (real words on the real board)
            // and never show the tutorial unless the tutorial IS the shot.
            if let solve = ScreenshotMode.demoSolveCount {
                for word in demoWords(board).prefix(solve) { session.submit(word) }
                showTutorial = false
            } else {
                showTutorial = Tutorial.shouldShow(mode) || ScreenshotMode.scene == "tutorial"
            }
            MusicEngine.shared.start(world: world)
        }
    }

    /// Deterministic, highest-value-first words for staged captures.
    private func demoWords(_ board: Daily.Board) -> [String] {
        if let chain = board.chain {
            return chain.allWords.sorted { ($1.count, $1) < ($0.count, $0) }
        }
        if let wheel = board.wheel {
            return wheel.placements.map(\.word) + wheel.bonusWords.sorted()
        }
        if let search = board.search {
            return search.placements.map(\.word)
        }
        return []
    }

    private var title: String {
        switch mode {
        case .wheel: String(localized: "Wheel")
        case .search: String(localized: "Search")
        case .chain: String(localized: "Chain")
        }
    }

    @ViewBuilder
    private func playView(_ session: GameSession) -> some View {
        switch mode {
        case .chain: ChainPlayView(session: session, world: world)
        case .wheel: WheelPlayView(session: session, world: world)
        case .search: SearchPlayView(session: session, world: world)
        }
    }
}
