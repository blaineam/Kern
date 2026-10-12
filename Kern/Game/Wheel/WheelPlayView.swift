import Foundation
import KernCore
import SwiftUI

/// Interactive Wheel mode: the mini crossword above, the letter wheel below.
/// This view translates drags into candidate words and hands them to
/// `GameSession.submit` — it renders outcomes and never scores. Validity and
/// points have exactly one home (the session); everything here is theater.
struct WheelPlayView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// A submitted word mid-flight from the chip toward its destination —
    /// the crossword for grid words, the bonus bank for the rest.
    struct Flight: Equatable, Identifiable {
        let id: UUID
        let word: String
        let isBonus: Bool
        let start: CGPoint
        let end: CGPoint
    }

    private struct ChipFeedback: Equatable {
        enum Kind: Equatable { case rejected, duplicate }
        let id: UUID
        let word: String
        let kind: Kind
    }

    // nonisolated: read from the @Sendable `of:` transform of onGeometryChange.
    private nonisolated static let space = "wheelPlay"

    let session: GameSession
    let world: World
    let continueTitle: String
    let onContinue: (() -> Void)?
    private let puzzle: WheelPuzzle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @State private var arrangement: [Int]
    @State private var shuffleTaps = 0
    @State private var liveWord = ""
    @State private var feedback: ChipFeedback?
    @State private var shakeCount = 0
    @State private var bounceCount = 0
    @State private var bonusPopCount = 0
    @State private var flight: Flight?
    @State private var chipFrame = CGRect.zero
    @State private var defining: DefinedWord?
    @State private var showBonusList = false
    @State private var gridFrame = CGRect.zero
    @State private var bonusFrame = CGRect.zero

    init(
        session: GameSession, world: World,
        continueTitle: String = "", onContinue: (() -> Void)? = nil
    ) {
        self.session = session
        self.world = world
        self.continueTitle = continueTitle
        self.onContinue = onContinue
        // Wheel boards always carry a wheel puzzle; a missing one is a
        // programmer error upstream, so trapping here is the honest failure.
        let puzzle = session.board.wheel!
        self.puzzle = puzzle
        _arrangement = State(initialValue: Array(puzzle.wheelLetters.indices))
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                // Any wide canvas — a phone on its side, the unfolded iPhone
                // Duo, an iPad held sideways — gets the side-by-side split
                // (crossword left, wheel right); everything else stacks and
                // lets the grid/wheel shrink to what remains.
                let compactHeight = geo.size.height < 480 && geo.size.width > geo.size.height
                if compactHeight || PlayLayout.isWide(geo.size) {
                    landscapeLayout(in: geo.size, compact: compactHeight)
                } else {
                    portraitLayout(in: geo.size)
                }
            }
            if let flight {
                FlyingWordView(flight: flight, world: world)
                    .id(flight.id)
            }
            if session.isComplete {
                PuzzleCompleteOverlay(
                    session: session,
                    world: world,
                    detail: Text("^[\(bonusWordCount) bonus word](inflect: true)"),
                    continueTitle: continueTitle,
                    onContinue: onContinue
                ) {
                    dismiss()
                }
                .transition(reduceMotion
                    ? .opacity
                    : .scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .coordinateSpace(.named(Self.space))
        .definitionSheet(for: $defining)
        .sheet(isPresented: $showBonusList) {
            BonusWordsSheet(found: session.found.filter(\.isBonus), world: world)
        }
        .animation(
            reduceMotion
                ? .easeInOut(duration: 0.25)
                : .spring(response: 0.45, dampingFraction: 0.8),
            value: session.isComplete)
    }

    // MARK: - Layout

    private func portraitLayout(in size: CGSize) -> some View {
        let wheelSide = min(size.width - 32, size.height * 0.42, 400)
        return VStack(spacing: 14) {
            header
            grid
            chip
            #if DEBUG
            if UITestMode.isActive { UITestSubmitField(submit: handleSubmit) }
            #endif
            wheel
                .frame(width: wheelSide, height: wheelSide)
        }
        .padding()
        .frame(maxWidth: sizeClass == .regular ? 800 : 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func landscapeLayout(in size: CGSize, compact: Bool) -> some View {
        // A phone on its side keeps the small wheel; a roomy canvas lets it
        // grow, since the wheel is the thing the thumb works.
        let wheelSide = min(size.height - 96, size.width * 0.42, compact ? 340 : 520)
        return HStack(spacing: compact ? 24 : 40) {
            VStack(spacing: 12) {
                header
                grid
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 12) {
                chip
                #if DEBUG
                if UITestMode.isActive { UITestSubmitField(submit: handleSubmit) }
                #endif
                wheel
                    .frame(width: wheelSide, height: wheelSide)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var grid: some View {
        WheelGridView(
            puzzle: puzzle,
            filled: session.filledPlacements,
            world: world,
            hintedPlacement: {
                if case .wheelWord(_, let placement) = session.hint?.target { placement } else { nil }
            }()
        ) { word in
            defining = DefinedWord(word: word)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("wheel.grid")
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(Self.space))
            } action: { gridFrame = $0 }
    }

    private var wheel: some View {
        LetterWheelView(
            letters: puzzle.wheelLetters,
            arrangement: arrangement,
            world: world,
            isEnabled: !session.isComplete,
            hintNodes: {
                if case .wheelWord(let nodes, _) = session.hint?.target { nodes } else { nil }
            }(),
            onWordChanged: { word in
                if !word.isEmpty { feedback = nil }
                liveWord = word
                EventBus.shared.post(.selectionChanged(length: word.count))
            },
            onSubmit: { word in
                handleSubmit(word)
            })
            .accessibilityIdentifier("wheel.letters")
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(session.earnedPoints) of \(session.parPoints) par points")
                    .font(.footnote.smallCaps().weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(world.tileFace.opacity(0.85))
                    .contentTransition(.numericText())
                    .animation(.default, value: session.earnedPoints)
                    .accessibilityIdentifier("wheel.header.points")
                progressTrack
            }
            Spacer(minLength: 10)
            Text("\(session.filledPlacements.count) / \(puzzle.placements.count) words")
                .font(.footnote.smallCaps())
                .monospacedDigit()
                .foregroundStyle(world.tileFace.opacity(0.7))
                .contentTransition(.numericText())
                .animation(.default, value: session.filledPlacements.count)
                .accessibilityIdentifier("wheel.wordCount")
            bonusChip
            shuffleButton
        }
    }

    private var progressTrack: some View {
        Capsule()
            .fill(world.tileFace.opacity(0.2))
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(world.accent)
                        .frame(width: geo.size.width * session.quality)
                }
            }
            .frame(height: 6)
            .frame(maxWidth: 150)
            .animation(.spring(response: 0.5, dampingFraction: 0.9), value: session.quality)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Progress to par"))
            .accessibilityValue(Text("\(Int((session.quality * 100).rounded())) percent"))
            .accessibilityIdentifier("wheel.progress")
    }

    private var bonusChip: some View {
        Button {
            showBonusList = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.footnote)
                    .symbolEffect(.bounce, value: bonusPopCount)
                Text(verbatim: "\(bonusWordCount)")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .foregroundStyle(world.tileFace)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(world.tileFace.opacity(0.16), in: Capsule())
        }
        .buttonStyle(.plain)
        .animation(.default, value: bonusWordCount)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(Self.space))
        } action: { bonusFrame = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("^[\(bonusWordCount) bonus word](inflect: true)"))
        .accessibilityHint(Text("Shows the bonus words"))
        .accessibilityIdentifier("wheel.bonus")
    }

    private var shuffleButton: some View {
        Button {
            shuffleWheel()
        } label: {
            Image(systemName: "shuffle")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(world.tileFace)
                .padding(8)
                .background(world.tileFace.opacity(0.16), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!liveWord.isEmpty || session.isComplete)
        .accessibilityLabel(Text("Shuffle letters"))
        .accessibilityIdentifier("wheel.shuffle")
    }

    private var bonusWordCount: Int {
        session.found.filter(\.isBonus).count
    }

    // MARK: - Word chip

    private var chip: some View {
        let remnant = liveWord.isEmpty ? feedback : nil
        let display = liveWord.isEmpty ? (remnant?.word ?? "") : liveWord
        return Text(verbatim: display.uppercased())
            .font(.title3.weight(.semibold))
            .strikethrough(remnant?.kind == .rejected, color: world.tileInk.opacity(0.55))
            .foregroundStyle(world.tileInk)
            .padding(.vertical, 8)
            .padding(.horizontal, 18)
            .frame(minWidth: 84)
            .background(world.tileFace, in: Capsule())
            .opacity(display.isEmpty ? 0 : 1)
            .phaseAnimator([false, true], trigger: bounceCount) { content, lifted in
                content.offset(y: lifted && !reduceMotion ? -10 : 0)
            } animation: { _ in
                .spring(response: 0.22, dampingFraction: 0.45)
            }
            .modifier(ShakeEffect(travel: reduceMotion ? 0 : 8, shakes: CGFloat(shakeCount)))
            .animation(.linear(duration: 0.35), value: shakeCount)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(Self.space))
            } action: { chipFrame = $0 }
            .accessibilityLabel(display.isEmpty
                ? Text("No letters selected")
                : Text(verbatim: display.uppercased()))
            .accessibilityIdentifier("wheel.chip")
    }

    // MARK: - Outcomes

    private func handleSubmit(_ word: String) {
        switch session.submit(word) {
        case .accepted(_, _, let isBonus):
            handleAccepted(word: word, isBonus: isBonus)
        case .duplicate:
            showFeedback(word: word, kind: .duplicate)
        case .notAWord, .notOnBoard, .tooShort:
            showFeedback(word: word, kind: .rejected)
        }
    }

    private func handleAccepted(word: String, isBonus: Bool) {
        feedback = nil
        let target = isBonus ? bonusFrame : gridFrame
        guard !reduceMotion, target != .zero, chipFrame != .zero else {
            if isBonus { bonusPopCount += 1 }
            return
        }
        let item = Flight(
            id: UUID(), word: word, isBonus: isBonus,
            start: CGPoint(x: chipFrame.midX, y: chipFrame.midY),
            end: CGPoint(x: target.midX, y: target.midY))
        flight = item
        Task {
            try? await Task.sleep(for: .seconds(0.4))
            // The bank pops when the word lands, not when it launches.
            if isBonus, flight?.id == item.id { bonusPopCount += 1 }
            try? await Task.sleep(for: .seconds(0.2))
            if flight?.id == item.id { flight = nil }
        }
    }

    private func showFeedback(word: String, kind: ChipFeedback.Kind) {
        let item = ChipFeedback(id: UUID(), word: word, kind: kind)
        feedback = item
        switch kind {
        case .rejected: shakeCount += 1
        case .duplicate: bounceCount += 1
        }
        Task {
            try? await Task.sleep(for: .seconds(0.9))
            if feedback?.id == item.id {
                withAnimation(.easeOut(duration: 0.2)) { feedback = nil }
            }
        }
    }

    /// Visual only: re-seats the same nodes on new ring slots. The letters
    /// never change — the arrangement is a fresh permutation seeded by tap
    /// count, so a given tap sequence lands identically for everyone.
    private func shuffleWheel() {
        shuffleTaps += 1
        var rng = SplitMix64(seed: 0x5EED_0000 &+ UInt64(shuffleTaps))
        var next = Array(puzzle.wheelLetters.indices)
        next.shuffle(using: &rng)
        if reduceMotion {
            arrangement = next
        } else {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                arrangement = next
            }
        }
    }
}

/// The chip look, unmoored: a grid word launches toward the crossword as its
/// placement flips in; a bonus word drops into the bank chip.
private struct FlyingWordView: View {
    let flight: WheelPlayView.Flight
    let world: World

    @State private var progress: CGFloat = 0

    var body: some View {
        Text(verbatim: flight.word.uppercased())
            .font(.title3.weight(.semibold))
            .foregroundStyle(world.tileInk)
            .padding(.vertical, 8)
            .padding(.horizontal, 18)
            .background(world.tileFace, in: Capsule())
            .scaleEffect(1 - 0.6 * progress)
            .opacity(1 - progress)
            .position(
                x: flight.start.x + (flight.end.x - flight.start.x) * progress,
                y: flight.start.y + (flight.end.y - flight.start.y) * progress)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeIn(duration: 0.45)) { progress = 1 }
            }
    }
}

/// Horizontal shake for rejected words. Whole-number rest values map to zero
/// offset, so each +1 to the trigger runs three clean oscillations and stops.
private struct ShakeEffect: GeometryEffect {
    var travel: CGFloat
    var shakes: CGFloat

    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(
            CGAffineTransform(translationX: travel * sin(shakes * .pi * 6), y: 0))
    }
}
