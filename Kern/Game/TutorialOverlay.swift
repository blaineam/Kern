import KernCore
import SwiftUI

/// First-run coaching per mode: a card over the board with a small looping
/// gesture demo, shown once (replayable from Settings). Deliberately light —
/// the modes teach themselves; this removes the first ten seconds of doubt.
enum Tutorial {
    /// Bumped for a single mode when its card gains something players who
    /// already dismissed it still need — Chain's Qu tile. That mode's card
    /// comes back once; the others keep the flag they already have.
    private static func revision(_ mode: GameMode) -> String { mode == .chain ? ".2" : "" }

    private static func key(_ mode: GameMode) -> String {
        "kern.tutorial.seen.\(mode.rawValue)\(revision(mode))"
    }

    static func shouldShow(_ mode: GameMode) -> Bool {
        !UserDefaults.standard.bool(forKey: key(mode))
    }

    static func markSeen(_ mode: GameMode) {
        UserDefaults.standard.set(true, forKey: key(mode))
    }

    static func reset() {
        for mode in GameMode.allCases {
            UserDefaults.standard.removeObject(forKey: key(mode))
        }
    }
}

struct TutorialOverlay: View {
    let mode: GameMode
    let world: World
    @Binding var isPresented: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { dismiss() }
            VStack(spacing: 20) {
                demo
                    .frame(height: 150)
                Text(headline)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(detail)
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                quNote
                Text("Same puzzle, same par — everyone, every day.")
                    .font(.footnote.smallCaps())
                    .foregroundStyle(.secondary)
                Button {
                    dismiss()
                } label: {
                    Text("Show me")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(world.accent, in: Capsule())
                        .foregroundStyle(world.tileInk)
                }
                .buttonStyle(.plain)
            }
            .padding(26)
            .frame(maxWidth: 380)
            .background(world.tileFace, in: RoundedRectangle(cornerRadius: 24))
            .foregroundStyle(world.tileInk)
            .padding(32)
        }
        .transition(.opacity)
    }

    private func dismiss() {
        Tutorial.markSeen(mode)
        withAnimation(.easeOut(duration: 0.2)) { isPresented = false }
    }

    private var headline: String {
        switch mode {
        case .chain: String(localized: "Drag through neighbors")
        case .wheel: String(localized: "Swipe the wheel")
        case .search: String(localized: "Sweep a straight line")
        }
    }

    private var detail: String {
        switch mode {
        case .chain:
            String(localized: "Chain adjacent letters into words — any direction, each tile once. Longer words score more; reach par to finish.")
        case .wheel:
            String(localized: "Spell through the wheel's letters. Crossword words fill the grid; every other real word banks as a bonus.")
        case .search:
            String(localized: "Words hide in straight lines, any of eight directions — and every one of them belongs to this world.")
        }
    }

    /// Chain's one genuine surprise: a die that carries two letters. Q almost
    /// never appears without U, so the classic die pairs them — but a tile
    /// reading "Qu" is startling enough that the card had better say it out
    /// loud instead of letting a player decide the game is broken.
    @ViewBuilder
    private var quNote: some View {
        if mode == .chain {
            HStack(spacing: 8) {
                Text(verbatim: ChainPuzzle.printed("q"))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .frame(width: 28, height: 28)
                    .background(world.accent.opacity(0.3), in: RoundedRectangle(cornerRadius: 7))
                Text("One tile, two letters — spell QUIT in four steps.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var demo: some View {
        switch mode {
        case .chain: ChainDemo(world: world, animated: !reduceMotion)
        case .wheel: WheelDemo(world: world, animated: !reduceMotion)
        case .search: SearchDemo(world: world, animated: !reduceMotion)
        }
    }
}

// MARK: - Looping gesture demos (pure decoration, VoiceOver-hidden)

private struct ChainDemo: View {
    let world: World
    let animated: Bool
    private let letters = ["K", "E", "R", "N", "A", "L", "I", "T", "S"]
    private let path = [0, 1, 2, 3]  // K→E→R across the top, then N below

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { context in
            let phase = animated
                ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                : 0.99
            Canvas { canvas, size in
                let cell = min(size.width, size.height) / 3.4
                let origin = CGPoint(x: (size.width - cell * 3) / 2, y: (size.height - cell * 3) / 2)
                func center(_ index: Int) -> CGPoint {
                    let grid = [(0, 0), (1, 0), (2, 0), (2, 1), (0, 1), (1, 1), (0, 2), (1, 2), (2, 2)]
                    let (c, r) = grid[index]
                    return CGPoint(
                        x: origin.x + CGFloat(c) * cell + cell / 2,
                        y: origin.y + CGFloat(r) * cell + cell / 2)
                }
                let reach = Int((phase * Double(path.count)).rounded(.down))
                for (i, letter) in letters.enumerated() {
                    let inPath = path.firstIndex(of: i).map { $0 <= reach } ?? false
                    let rect = CGRect(
                        x: center(i).x - cell * 0.42, y: center(i).y - cell * 0.42,
                        width: cell * 0.84, height: cell * 0.84)
                    let shape = Path(roundedRect: rect, cornerRadius: 8)
                    canvas.fill(shape, with: .color(inPath ? world.accent : world.backgroundMid.opacity(0.18)))
                    if inPath { canvas.stroke(shape, with: .color(world.tileInk), lineWidth: 2) }
                    canvas.draw(
                        Text(verbatim: letter).font(.system(size: cell * 0.4, weight: .bold, design: .rounded))
                            .foregroundStyle(world.tileInk),
                        at: center(i))
                }
                var trace = Path()
                trace.move(to: center(path[0]))
                for step in path.dropFirst().prefix(max(0, reach)) { trace.addLine(to: center(step)) }
                canvas.stroke(trace, with: .color(world.tileInk.opacity(0.55)),
                              style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct WheelDemo: View {
    let world: World
    let animated: Bool
    private let letters = ["K", "E", "R", "N", "I", "G"]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { context in
            let phase = animated
                ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.6) / 2.6
                : 0.99
            Canvas { canvas, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) * 0.36
                canvas.stroke(
                    Path(ellipseIn: CGRect(
                        x: center.x - radius - 14, y: center.y - radius - 14,
                        width: (radius + 14) * 2, height: (radius + 14) * 2)),
                    with: .color(world.backgroundMid.opacity(0.3)), lineWidth: 1.5)
                func spot(_ index: Int) -> CGPoint {
                    let angle = Double(index) / Double(letters.count) * 2 * .pi - .pi / 2
                    return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                }
                let order = [0, 1, 2, 3]  // K-E-R-N around the wheel
                let reach = Int((phase * Double(order.count)).rounded(.down))
                var trace = Path()
                trace.move(to: spot(order[0]))
                for step in order.dropFirst().prefix(max(0, reach)) { trace.addLine(to: spot(step)) }
                canvas.stroke(trace, with: .color(world.accent.opacity(0.65)),
                              style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                for (i, letter) in letters.enumerated() {
                    let selected = order.firstIndex(of: i).map { $0 <= reach } ?? false
                    let p = spot(i)
                    let rect = CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32)
                    canvas.fill(Path(ellipseIn: rect),
                                with: .color(selected ? world.accent : world.backgroundMid.opacity(0.18)))
                    if selected { canvas.stroke(Path(ellipseIn: rect), with: .color(world.tileInk), lineWidth: 2) }
                    canvas.draw(
                        Text(verbatim: letter).font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(world.tileInk),
                        at: p)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct SearchDemo: View {
    let world: World
    let animated: Bool
    private let rows = ["TWAVE", "CORAL", "MKELP"]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { context in
            let phase = animated
                ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.2) / 2.2
                : 0.99
            Canvas { canvas, size in
                let cell = min(size.width / 5.6, size.height / 3.6)
                let origin = CGPoint(x: (size.width - cell * 5) / 2, y: (size.height - cell * 3) / 2)
                let sweep = CGFloat(min(1, phase * 1.25))
                // The highlight band sweeping across "CORAL" (middle row).
                let bandRect = CGRect(
                    x: origin.x + 2, y: origin.y + cell + 4,
                    width: (cell * 5 - 4) * sweep, height: cell - 8)
                let band = Path(roundedRect: bandRect, cornerRadius: (cell - 8) / 2)
                canvas.fill(band, with: .color(world.accent.opacity(0.35)))
                canvas.stroke(band, with: .color(world.accent), lineWidth: 2)
                for (r, row) in rows.enumerated() {
                    for (c, ch) in row.enumerated() {
                        canvas.draw(
                            Text(verbatim: String(ch))
                                .font(.system(size: cell * 0.44, weight: .semibold, design: .rounded))
                                .foregroundStyle(world.tileInk),
                            at: CGPoint(
                                x: origin.x + CGFloat(c) * cell + cell / 2,
                                y: origin.y + CGFloat(r) * cell + cell / 2))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
