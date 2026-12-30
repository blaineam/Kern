import KernCore
import MillerKit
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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            // The day's world drives the words; the scenery is only the day's
            // world when the player may use it, else the one they are in.
            let boardWorld = session.board.world
            return WorldPackStore.shared.isUnlocked(boardWorld) ? WorldCatalog.world(for: boardWorld) : world
        }
        return world
    }

    var body: some View {
        ZStack {
            WorldSceneView(world: activeWorld)
                .ignoresSafeArea()
            if let session {
                // Paused means paused: the board goes away entirely, so a
                // stopped clock buys thinking time about nothing. Opacity (not
                // removal) keeps every bit of in-flight play state alive;
                // hit-testing and VoiceOver go with it, or the grid would still
                // be readable by finger or by ear.
                playView(session)
                    .opacity(session.isPaused ? 0 : 1)
                    .allowsHitTesting(!session.isPaused)
                    .accessibilityHidden(session.isPaused)
                if session.isPaused {
                    PauseOverlay(
                        world: activeWorld,
                        elapsed: session.elapsed,
                        onResume: { withAnimation(pauseAnimation) { session.resume() } },
                        onExit: { dismiss() })
                        .zIndex(2)
                        .transition(.opacity)
                }
                if showTutorial {
                    TutorialOverlay(mode: mode, world: activeWorld, isPresented: $showTutorial)
                        .zIndex(1)
                }
            } else {
                ProgressView()
                    .tint(activeWorld.tileFace)
                    .accessibilityIdentifier("game.loading")
            }
        }
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            // The pause control lives in the chrome every mode already shares,
            // next to the hint — so Wheel, Chain and Search get it once. Both
            // buttons stand down while paused: the overlay owns the screen, and
            // a hint spent with the clock stopped would be a free reveal.
            if let session, session.finalScore == nil, !session.isPaused {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation(pauseAnimation) { session.pause() }
                    } label: {
                        Image(systemName: "pause.circle")
                            .foregroundStyle(activeWorld.tileFace.opacity(0.9))
                    }
                    .accessibilityLabel(Text("Pause"))
                    .accessibilityIdentifier("game.pause")
                }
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
                    .accessibilityIdentifier("game.hint")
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
                // A board already in play skips the card, unless the player
                // asked for it again (Settings > Replay the tutorial), which
                // otherwise never showed for a mode already opened this run.
                showTutorial = kept.finalScore == nil && Tutorial.shouldShow(mode)
                MusicEngine.shared.start(world: activeWorld)
                return
            }

            let recent = isDaily ? [] : RecentWords.shared.words(for: mode)
            let boardDay: Date = {
                #if DEBUG
                // XCUITest pins the board's day so the tests can compute the same board.
                if let pinned = UITestMode.day { return pinned }
                #endif
                return .now
            }()
            let board = await Task.detached {
                isDaily
                    ? Daily.board(mode: mode, day: boardDay, dictionary: dictionary)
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
        // The scored clock may only run while this screen is the thing in
        // front of the player, so both halves of that are watched: the scene
        // phase, and the session arriving (a board finishes generating, or a
        // kept one is handed back after a trip to the menu — which can land
        // while the app is already in the background).
        .onChange(of: scenePhase, initial: true) { _, _ in syncClock() }
        .onChange(of: session != nil, initial: true) { _, _ in syncClock() }
        // Walking back to the menu is leaving the board too. The session lives
        // on in SessionStore, so its clock has to stop with it.
        .onDisappear { session?.setAway(true) }
        // A quiet week around the plans, in either direction (PlansOffer).
        .requestReviewAfterSuccess(
            ReviewAsk.rating,
            when: session?.finishedNow == true && PlansOffer.center.policy.mayAskForReview)
    }

    /// `.inactive` counts as away, not only `.background`, and that is
    /// deliberate on two grounds. It is the phase where the player is reading
    /// the notification shade, peeking at Control Center, or scrubbing the app
    /// switcher — none of it play. And it is the phase iOS snapshots for the
    /// app switcher: hiding the board here means the saved thumbnail shows the
    /// pause screen, so backgrounding the app can't be turned into a frozen,
    /// studyable copy of the grid. The cost is that a system banner pauses the
    /// game, which only ever helps the player: a stopped clock cannot lower a
    /// score. A pause the player asked for is untouched by any of this — only
    /// Resume clears that one.
    private func syncClock() {
        session?.setAway(scenePhase != .active)
    }

    private var pauseAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.28)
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
