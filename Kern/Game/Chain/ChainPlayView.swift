import KernCore
import SwiftUI

/// Chain gameplay: drag a path through adjacent tiles, release to submit.
/// This view translates the gesture into candidate words and renders the
/// outcome — the session stays the only authority on validity and points
/// (the fairness law), and every reaction beyond this screen rides the bus.
struct ChainPlayView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let session: GameSession
    let world: World
    var continueTitle: String = ""
    var onContinue: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var drag = ChainDragModel()
    @State private var feedback: ChainSubmitFeedback?
    @State private var pulsingTiles = Set<Int>()
    @State private var pulseStamp: UUID?
    @State private var lastPostedLength = 0
    @State private var shakeStamp = 0
    @State private var bounceStamp = 0
    @State private var nudgeTile: Int?
    @State private var defining: DefinedWord?

    var body: some View {
        Group {
            if let chain = session.board.chain {
                content(chain)
            }
        }
        .overlay {
            if session.finalScore != nil {
                PuzzleCompleteOverlay(
                    session: session,
                    world: world,
                    detail: Text("\(qualityPercent)% of par · \(session.found.count) words"),
                    parReached: session.quality >= 1,
                    continueTitle: continueTitle,
                    onContinue: onContinue
                ) {
                    dismiss()
                }
                .transition(.opacity)
            }
        }
        .task(id: pulseStamp) { await expirePulse() }
        .task(id: feedback?.id) { await expireFeedback() }
        .task(id: session.isComplete) { await runNudges() }
        .definitionSheet(for: $defining)
    }

    /// The ambient nudge: every so often, one tile that STARTS a findable
    /// unfound word gives a little wiggle. Gentler than a hint (it costs
    /// nothing and spells nothing) — just "psst, try starting here."
    private func runNudges() async {
        guard !session.isComplete, !ScreenshotMode.isActive else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled else { return }
            guard !session.isComplete, session.hint == nil, drag.path.isEmpty,
                  let chain = session.board.chain else { continue }
            let foundSet = Set(session.found.map(\.word))
            let unfound = chain.allWords.subtracting(foundSet)
            let friendly = unfound.filter { session.isCommonWord($0) }
            let candidates = (friendly.isEmpty ? Array(unfound) : Array(friendly))
                .sorted { ($0.count, $0) < ($1.count, $1) }
                .prefix(12)
            guard let word = candidates.randomElement(),
                  let tile = chain.startTile(for: word) else { continue }
            nudgeTile = tile
            try? await Task.sleep(for: .seconds(1.4))
            nudgeTile = nil
        }
    }

    private func content(_ chain: ChainPuzzle) -> some View {
        GeometryReader { geo in
            if PlayLayout.isWide(geo.size) {
                wideContent(chain, in: geo.size)
            } else {
                stackedContent(chain)
            }
        }
    }

    private func stackedContent(_ chain: ChainPuzzle) -> some View {
        VStack(spacing: 14) {
            header
            wordChip(chain)
            uiTestSubmitField(chain)
            board(chain)
            ChainFoundTray(found: session.found, world: world) { word in
                defining = DefinedWord(word: word)
            }
            .accessibilityIdentifier("chain.tray")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: sizeClass == .regular ? 840 : 640)
        .frame(maxWidth: .infinity)
    }

    /// Wide canvas: score, the word being spelled, and every word found on the
    /// left (the tray grows to the column's height instead of a 150pt strip);
    /// the board — what the finger works — on the right, as large as the
    /// canvas lets it be.
    private func wideContent(_ chain: ChainPuzzle, in size: CGSize) -> some View {
        HStack(alignment: .center, spacing: 36) {
            VStack(alignment: .leading, spacing: 16) {
                header
                wordChip(chain)
                uiTestSubmitField(chain)
                ChainFoundTray(found: session.found, world: world, maxHeight: .infinity) { word in
                    defining = DefinedWord(word: word)
                }
                .accessibilityIdentifier("chain.tray")
            }
            .frame(width: min(size.width * 0.38, 480))
            .frame(maxHeight: .infinity, alignment: .top)
            board(chain)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func board(_ chain: ChainPuzzle) -> some View {
        ChainBoardView(
            puzzle: chain,
            world: world,
            drag: $drag,
            pulsingTiles: pulsingTiles,
            hintPath: {
                if case .chainPath(let path) = session.hint?.target { path } else { nil }
            }(),
            nudgeTile: nudgeTile,
            isEnabled: !session.isComplete,
            onPathChanged: { length in postSelectionLength(length) },
            onRelease: { release(chain) })
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chain.board")
    }

    /// The UI-test word entry (DEBUG + UI-test mode only), shared by both layouts.
    @ViewBuilder
    private func uiTestSubmitField(_ chain: ChainPuzzle) -> some View {
        #if DEBUG
        if UITestMode.isActive {
            UITestSubmitField { word in
                let outcome = withAnimation(acceptedAnimation) { session.submit(word) }
                apply(outcome, word: word, path: chain.path(for: word.lowercased()) ?? [])
            }
        }
        #endif
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(session.earnedPoints)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(world.tileFace)
                        .contentTransition(.numericText(value: Double(session.earnedPoints)))
                        .accessibilityIdentifier("chain.score")
                    Text("of \(session.parPoints) par points")
                        .font(.footnote)
                        .foregroundStyle(world.tileFace.opacity(0.7))
                }
                parProgress
                Text("\(session.found.count) found")
                    .accessibilityIdentifier("chain.foundCount")
                    .font(.caption)
                    .foregroundStyle(world.tileFace.opacity(0.6))
            }
            Spacer()
            Button {
                drag.clear()
                postSelectionLength(0)
                withAnimation(completionAnimation) { session.finish() }
            } label: {
                Text("Finish")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(world.tileInk)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 18)
                    .background(world.tileFace, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(session.isComplete)
            .accessibilityIdentifier("chain.finish")
        }
    }

    private var parProgress: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(world.tileFace.opacity(0.18))
                Capsule()
                    .fill(world.accent)
                    .frame(width: proxy.size.width * session.quality)
            }
        }
        .frame(height: 6)
        .frame(maxWidth: 220)
        .accessibilityElement()
        .accessibilityLabel(Text("Progress to par"))
        .accessibilityValue(Text("\(Int((session.quality * 100).rounded())) percent"))
        .accessibilityIdentifier("chain.progress")
    }

    // MARK: - Word chip

    private func wordChip(_ chain: ChainPuzzle) -> some View {
        let live = drag.word(in: chain).uppercased()
        let held = feedback?.word.uppercased() ?? ""
        let shown = live.isEmpty ? held : live
        let accepted = live.isEmpty && feedback?.kind == .accepted
        return VStack(spacing: 6) {
            Group {
                if shown.isEmpty {
                    Text("Drag through letters to spell a word")
                        .font(.subheadline)
                        .foregroundStyle(world.tileFace.opacity(0.55))
                } else {
                    Text(verbatim: shown)
                        .accessibilityIdentifier("chain.chip")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .kerning(1.5)
                        .foregroundStyle(world.tileInk)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 22)
            .frame(minHeight: 46)
            .background(chipFill(isEmpty: shown.isEmpty, accepted: accepted), in: Capsule())
            .phaseAnimator([0.0, -7, 7, -4.5, 4.5], trigger: shakeStamp) { chip, offset in
                chip.offset(x: reduceMotion ? 0 : offset)
            } animation: { _ in
                .linear(duration: 0.055)
            }
            .phaseAnimator([0.0, -7], trigger: bounceStamp) { chip, offset in
                chip.offset(y: reduceMotion ? 0 : offset)
            } animation: { offset in
                offset == 0
                    ? .spring(response: 0.3, dampingFraction: 0.45)
                    : .easeOut(duration: 0.12)
            }

            // The verdict in words, not just motion: rejections shake AND say why.
            Text(verbatim: feedback?.message ?? " ")
                .font(.caption.weight(.medium))
                .foregroundStyle(accepted ? world.accent : world.tileFace.opacity(0.85))
                .opacity(live.isEmpty && feedback != nil ? 1 : 0)
        }
    }

    private func chipFill(isEmpty: Bool, accepted: Bool) -> Color {
        if isEmpty { return world.tileFace.opacity(0.12) }
        return accepted ? world.accent : world.tileFace
    }

    private var qualityPercent: Int {
        Int((session.quality * 100).rounded())
    }

    // MARK: - Submission

    private func release(_ chain: ChainPuzzle) {
        let path = drag.path
        drag.clear()
        postSelectionLength(0)
        guard !path.isEmpty else { return }
        let word = path.map { ChainPuzzle.spelled(chain.letters[$0]) }.joined()
        let outcome = withAnimation(acceptedAnimation) { session.submit(word) }
        apply(outcome, word: word, path: path)
    }

    private func apply(_ outcome: GameSession.SubmitOutcome, word: String, path: [Int]) {
        let next: ChainSubmitFeedback
        switch outcome {
        case .accepted(let points, _, _):
            next = ChainSubmitFeedback(
                id: UUID(), word: word, kind: .accepted,
                message: String(localized: "+\(points)"))
            pulsingTiles = Set(path)
            pulseStamp = UUID()
        case .duplicate:
            next = ChainSubmitFeedback(
                id: UUID(), word: word, kind: .duplicate,
                message: String(localized: "Already found"))
            bounceStamp += 1
        case .notAWord:
            next = ChainSubmitFeedback(
                id: UUID(), word: word, kind: .rejected,
                message: String(localized: "Not a word"))
            shakeStamp += 1
        case .notOnBoard:
            next = ChainSubmitFeedback(
                id: UUID(), word: word, kind: .rejected,
                message: String(localized: "Not on this board"))
            shakeStamp += 1
        case .tooShort:
            next = ChainSubmitFeedback(
                id: UUID(), word: word, kind: .rejected,
                message: String(localized: "Too short"))
            shakeStamp += 1
        }
        withAnimation(.easeOut(duration: 0.15)) { feedback = next }
    }

    private func postSelectionLength(_ length: Int) {
        guard length != lastPostedLength else { return }
        lastPostedLength = length
        EventBus.shared.post(.selectionChanged(length: length))
    }

    // MARK: - Timed cleanup

    private func expirePulse() async {
        guard pulseStamp != nil else { return }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { pulsingTiles = [] }
    }

    private func expireFeedback() async {
        guard feedback != nil else { return }
        try? await Task.sleep(for: .seconds(1.8))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.3)) { feedback = nil }
    }

    // MARK: - Animations

    private var acceptedAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.6)
    }

    private var completionAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.25) : .spring(response: 0.45, dampingFraction: 0.75)
    }
}

/// What the chip shows for a beat after a release; value-typed so the view
/// can drive its expiry task off the id alone.
private struct ChainSubmitFeedback: Equatable {
    enum Kind: Equatable {
        case accepted, duplicate, rejected
    }

    let id: UUID
    let word: String
    let kind: Kind
    let message: String
}
