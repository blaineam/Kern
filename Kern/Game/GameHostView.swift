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
    @AppStorage("kern.world.selection") private var storedSelection = "shuffle"

    /// A deliberately picked world is kept everywhere — the player chose that
    /// scene, so scenery and music stay in it even inside a daily (the board's
    /// words still come from the day's world; scoring never sees scenery).
    /// Only Shuffle lets dailies commit to their world-of-the-day so content,
    /// light, and sound agree. The screenshot pipeline's -KernWorld pin wins
    /// over both for stable captures.
    private var activeWorld: World {
        if let pinned = ScreenshotMode.worldOverride {
            return WorldCatalog.world(for: pinned)
        }
        if WorldID(rawValue: storedSelection) != nil {
            return world
        }
        if let session {
            return WorldCatalog.world(for: session.board.world)
        }
        return world
    }

    var body: some View {
        ZStack {
            WorldSceneView(world: activeWorld)
                .ignoresSafeArea()
            if let session {
                playView(session)
                if showTutorial {
                    TutorialOverlay(mode: mode, world: activeWorld, isPresented: $showTutorial)
                        .zIndex(1)
                }
            } else {
                ProgressView()
                    .tint(activeWorld.tileFace)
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
                    .foregroundStyle(activeWorld.tileFace.opacity(0.9))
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
                MusicEngine.shared.start(world: activeWorld)
                return
            }

            let recent = isDaily ? [] : RecentWords.shared.words(for: mode)
            let board = await Task.detached {
                isDaily
                    ? Daily.board(mode: mode, dictionary: dictionary)
                    : Daily.freeBoard(
                        mode: mode, world: worldID,
                        seed: UInt64(bitPattern: Int64(Date.now.timeIntervalSince1970 * 1000)),
                        dictionary: dictionary, avoiding: recent)
            }.value
            if !isDaily { RecentWords.shared.remember(Daily.shownWords(board), for: mode) }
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
            if ScreenshotMode.demoHint {
                showTutorial = false
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    session.requestHint()
                }
            }
            MusicEngine.shared.start(world: activeWorld)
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
        case .chain:
            ChainPlayView(
                session: session, world: activeWorld,
                continueTitle: continueTitle, onContinue: advanceToEndless)
        case .wheel:
            WheelPlayView(
                session: session, world: activeWorld,
                continueTitle: continueTitle, onContinue: advanceToEndless)
        case .search:
            SearchPlayView(
                session: session, world: activeWorld,
                continueTitle: continueTitle, onContinue: advanceToEndless)
        }
    }

    /// Completion never dead-ends: the daily flows into endless play, endless
    /// flows into the next board — same mode, same scene, fresh letters.
    private var continueTitle: String {
        session?.isDaily == true
            ? String(localized: "Keep playing")
            : String(localized: "Next puzzle")
    }

    private func advanceToEndless() {
        let mode = mode
        let dictionary = dictionary
        // A deliberately picked world keeps its scene board after board; under
        // Shuffle the next puzzle moves on — that's what shuffle promises.
        // (Every world visits before any repeats; never the same twice in a row.)
        let worldID: WorldID
        let previousWorldID = activeWorld.id
        if storedSelection == "shuffle" {
            WorldShuffler.shared.advance()
            worldID = WorldShuffler.shared.current
        } else {
            worldID = activeWorld.id
        }
        // The last few boards steer the next one away from their words: an
        // hour of "Next puzzle" shouldn't circle the same vocabulary.
        let recent = RecentWords.shared.words(for: mode)
        Task {
            let board = await Task.detached {
                Daily.freeBoard(
                    mode: mode, world: worldID,
                    seed: UInt64(bitPattern: Int64(Date.now.timeIntervalSince1970 * 1000)),
                    dictionary: dictionary, avoiding: recent)
            }.value
            RecentWords.shared.remember(Daily.shownWords(board), for: mode)
            let next = GameSession(
                mode: mode, board: board, dictionary: dictionary, isDaily: false)
            SessionStore.shared.keep(next, for: "free.\(mode.rawValue)")
            withAnimation(.easeInOut(duration: 0.35)) { session = next }
            if worldID != previousWorldID {
                MusicEngine.shared.start(world: WorldCatalog.world(for: worldID))
            }
        }
    }
}
