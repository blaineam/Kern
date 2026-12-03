import SwiftUI

/// The one end-of-puzzle card, every mode: the score lands with a spring
/// inside a burst ring, then the record book — high score, solve time, best
/// time — and the road onward (Keep playing / Next puzzle, or Home).
/// Presentation only: every number was decided by the session and Progress.
struct PuzzleCompleteOverlay: View {
    let session: GameSession
    let world: World
    /// Per-mode flavor line ("87% of par · 12 words", "2 bonus words", …).
    let detail: Text
    /// Chain's verdict: did the run reach par? nil hides the badge (Wheel and
    /// Search can only complete AT par, so a badge there is noise).
    var parReached: Bool? = nil
    let continueTitle: String
    let onContinue: (() -> Void)?
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set when this puzzle is a friends race: the scoreboard replaces the record book.
    @Environment(\.raceModel) private var race

    @State private var revealed = false
    /// The last word found, queued for the dictionary. The overlay is the one screen every mode
    /// ends on, so putting the lookup here gives Wheel, Chain and Search the same gesture.
    @State private var defining: DefinedWord?
    @State private var burst = false

    var body: some View {
        ZStack {
            world.backgroundTop.opacity(0.9)
                .ignoresSafeArea()
            FitsOrScrolls {
                VStack(spacing: 16) {
                    Text("Puzzle complete")
                        .accessibilityIdentifier("complete.card")
                        .font(.headline.smallCaps())
                        .foregroundStyle(world.tileInk.opacity(0.6))
                    ZStack {
                        Circle()
                            .stroke(world.accent, lineWidth: 3)
                            .frame(width: 150, height: 150)
                            .scaleEffect(burst ? 1.7 : 0.55)
                            .opacity(burst ? 0 : 0.7)
                        Text(verbatim: "\(shownScore)")
                            .font(.system(size: 68, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(world.tileInk)
                            .scaleEffect(revealed ? 1 : 0.4)
                            .opacity(revealed ? 1 : 0)
                            .accessibilityLabel(Text("Final score \(shownScore)"))
                            .accessibilityIdentifier("complete.score")
                    }
                    if let parReached {
                        Text(parReached ? "Par reached!" : "Short of par")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(parReached ? world.tileInk : world.tileInk.opacity(0.7))
                            .padding(.vertical, 5)
                            .padding(.horizontal, 14)
                            .background(
                                parReached ? AnyShapeStyle(world.accent)
                                           : AnyShapeStyle(world.tileInk.opacity(0.08)),
                                in: Capsule())
                            .accessibilityIdentifier("complete.parBadge")
                    }
                    detail
                        .accessibilityIdentifier("complete.detail")
                        .font(.subheadline)
                        .foregroundStyle(world.tileInk.opacity(0.75))

                    if let race {
                        RaceStandingsList(model: race, world: world)
                    } else {
                    VStack(spacing: 8) {
                        statRow(
                            label: Text("High score"),
                            value: Text(verbatim: "\(highScore)"),
                            isNewBest: newHighScore,
                            id: "complete.highScore")
                        statRow(
                            label: Text("Time"),
                            value: Text(verbatim: timeText(solveTime)),
                            id: "complete.time")
                        if let best = bestTime {
                            statRow(
                                label: Text("Best time"),
                                value: Text(verbatim: timeText(best)),
                                isNewBest: newBestTime,
                                id: "complete.bestTime")
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 18)
                    .background(world.tileInk.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                    }

                    VStack(spacing: 10) {
                        if let onContinue {
                            Button(action: onContinue) {
                                Text(verbatim: continueTitle)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(world.tileInk)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(world.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("complete.continue")
                        }
                        if let last = session.found.last?.word {
                            Button { defining = DefinedWord(word: last) } label: {
                                Label {
                                    Text("Define \(last.uppercased())")
                                } icon: {
                                    Image(systemName: "book")
                                }
                                .font(.callout.weight(.medium))
                                .foregroundStyle(world.tileInk.opacity(0.85))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(world.tileInk.opacity(0.08), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(Text("Shows the definition of the last word you found"))
                            .accessibilityIdentifier("complete.define")
                        }
                        Button(action: race.map { r in { r.backToLobby() } } ?? onDone) {
                            (race == nil ? Text("Home") : Text("Lobby"))
                                .font(.callout.weight(.medium))
                                .foregroundStyle(world.tileInk.opacity(0.7))
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("complete.home")
                    }
                    .padding(.top, 2)
                    .opacity(revealed ? 1 : 0)
                }
                .padding(26)
                .frame(maxWidth: 340)
                .background(world.tileFace, in: RoundedRectangle(cornerRadius: 28))
                .padding(24)
            }
        }
        .accessibilityAddTraits(.isModal)
        .definitionSheet(for: $defining)
        .onAppear(perform: reveal)
    }

    /// In a race the card shows the number the scoreboard shows (scored from whole
    /// milliseconds, like every other racer's), so the two never disagree.
    private var shownScore: Int { race?.myScore ?? session.finalScore ?? 0 }

    // MARK: - Record book

    private var highScore: Int {
        Progress.shared.bestScore(mode: session.mode) ?? session.finalScore ?? 0
    }

    private var newHighScore: Bool {
        session.finalScore == highScore
    }

    private var solveTime: TimeInterval {
        session.elapsedAtFinish ?? 0
    }

    private var bestTime: TimeInterval? {
        Progress.shared.bestTime(mode: session.mode)
    }

    private var newBestTime: Bool {
        guard let bestTime else { return false }
        return abs(solveTime - bestTime) < 0.5 && session.quality >= 1
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(
            .time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    private func statRow(
        label: Text, value: Text, isNewBest: Bool = false, id: String
    ) -> some View {
        HStack(spacing: 8) {
            label
                .font(.footnote.smallCaps())
                .foregroundStyle(world.tileInk.opacity(0.6))
            Spacer()
            if isNewBest {
                Text("New best!")
                    .accessibilityIdentifier("\(id).newBest")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(world.tileFace)
                    .padding(.vertical, 2)
                    .padding(.horizontal, 8)
                    .background(world.accent, in: Capsule())
            }
            value
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(world.tileInk)
                .accessibilityIdentifier(id)
        }
    }

    private func reveal() {
        if reduceMotion {
            burst = true // Ring stays hidden; the score simply fades in.
            withAnimation(.easeOut(duration: 0.25)) { revealed = true }
        } else {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55).delay(0.1)) {
                revealed = true
            }
            withAnimation(.easeOut(duration: 0.8).delay(0.15)) { burst = true }
        }
    }
}
