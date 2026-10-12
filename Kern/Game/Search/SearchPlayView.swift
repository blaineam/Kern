import KernCore
import SwiftUI

/// Search-mode gameplay: the day's letter grid with the world's own words
/// hidden along straight lines in all 8 directions. Touch a letter to anchor,
/// drag to sweep a straight ray toward the finger (the selection snaps cell by
/// cell), release to submit — either drag direction spells the word. Every
/// state cue pairs color with a shape or motion change (band outlines,
/// strikethroughs, checkmarks, shakes): the colorblind-safe build rule.
struct SearchPlayView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let session: GameSession
    let world: World
    var continueTitle: String = ""
    var onContinue: (() -> Void)? = nil

    init(
        session: GameSession, world: World,
        continueTitle: String = "", onContinue: (() -> Void)? = nil
    ) {
        self.session = session
        self.world = world
        self.continueTitle = continueTitle
        self.onContinue = onContinue
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var anchor: SearchCell?
    @State private var selection: [SearchCell] = []
    @State private var lastPostedLength = 0
    @State private var settlingBand: SearchBand?
    @State private var fadingBands: [FadingBand] = []
    @State private var shakePhase: CGFloat = 0
    @State private var acceptPulse = 0
    @State private var rejectPulse = 0
    @State private var hintSpot: SearchCell?
    @State private var defining: DefinedWord?

    var body: some View {
        GeometryReader { geo in
            if PlayLayout.isWide(geo.size) {
                wideLayout(in: geo.size)
            } else {
                stackedLayout
            }
        }
        .overlay { completionLayer }
        .sensoryFeedback(.impact(weight: .light), trigger: selection.count) { old, new in
            new > old
        }
        .sensoryFeedback(.success, trigger: acceptPulse)
        .sensoryFeedback(.error, trigger: rejectPulse)
        .definitionSheet(for: $defining)
        .task(id: session.hint?.seq) {
            hintSpot = nil
            guard case .searchLine(let row, let col, let dr, let dc, let length) =
                session.hint?.target else { return }
            let cells = (0..<length).map {
                SearchCell(row: row + dr * $0, col: col + dc * $0)
            }
            for _ in 0..<2 {
                for cell in cells {
                    hintSpot = cell
                    try? await Task.sleep(for: .milliseconds(170))
                    if Task.isCancelled { hintSpot = nil; return }
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
            hintSpot = nil
        }
    }

    // MARK: - Layout

    private var stackedLayout: some View {
        VStack(spacing: 18) {
            header(wide: false)
            boardArea
            wordPanel(wide: false)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: sizeClass == .regular ? 840 : 620)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Wide canvas: the progress and the hidden-word list on the left, the
    /// board — the thing you drag across — on the right at the full height the
    /// canvas allows, instead of a small square floating in the middle.
    private func wideLayout(in size: CGSize) -> some View {
        HStack(alignment: .center, spacing: 36) {
            VStack(alignment: .leading, spacing: 20) {
                header(wide: true)
                ScrollView(.vertical, showsIndicators: false) {
                    wordPanel(wide: true)
                }
            }
            .frame(width: min(size.width * 0.36, 460))
            .frame(maxHeight: .infinity, alignment: .center)
            boardArea
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Puzzle state

    /// Search mode hosts this view only with a search board (spec contract).
    private var puzzle: SearchPuzzle { session.board.search! }

    private var placementWords: [String] {
        Array(Set(puzzle.placements.map(\.word))).sorted()
    }

    private var foundWords: Set<String> {
        Set(session.found.map(\.word))
    }

    private var foundPlacements: [SearchPuzzle.Placement] {
        puzzle.placements.filter { foundWords.contains($0.word) }
    }

    private var earnedPoints: Int { session.earnedPoints }

    // MARK: - Header

    private func header(wide: Bool) -> some View {
        let found = VStack(alignment: .leading, spacing: 5) {
            Text("\(foundWords.count) of \(placementWords.count) found")
                .accessibilityIdentifier("search.foundCount")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(world.tileFace)
            progressBar(fraction: placementWords.isEmpty
                ? 0 : Double(foundWords.count) / Double(placementWords.count),
                        width: wide ? 240 : 120)
        }
        let points = VStack(alignment: wide ? .leading : .trailing, spacing: 5) {
            Text("\(earnedPoints) of \(session.board.parPoints) par points")
                .accessibilityIdentifier("search.parPoints")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(world.tileFace)
            progressBar(fraction: session.board.parPoints == 0
                ? 0 : Double(earnedPoints) / Double(session.board.parPoints),
                        width: wide ? 240 : 120)
        }
        return Group {
            if wide {
                VStack(alignment: .leading, spacing: 16) { found; points }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    found
                    Spacer(minLength: 16)
                    points
                }
            }
        }
    }

    private func progressBar(fraction: Double, width: CGFloat = 120) -> some View {
        let clamped = min(1, max(0, fraction))
        return Capsule()
            .fill(world.tileFace.opacity(0.18))
            .frame(width: width, height: 5)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(world.accent)
                    .frame(width: width * clamped)
            }
            .animation(reduceMotion ? .none : .spring(duration: 0.45), value: clamped)
    }

    // MARK: - Board

    private var boardArea: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height, sizeClass == .regular ? 780 : 560)
            board(side: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func board(side: CGFloat) -> some View {
        let size = puzzle.size
        let cellSide = side / CGFloat(size)
        return ZStack {
            tileFaces(size: size, cellSide: cellSide)
            foundBands(cellSide: cellSide)
            selectionBand(cellSide: cellSide)
            settlingLayer(cellSide: cellSide)
            fadingLayer(cellSide: cellSide)
            letterGlyphs(size: size, cellSide: cellSide)
            strikethroughs(cellSide: cellSide)
            hintRing(cellSide: cellSide)
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .gesture(dragGesture(cellSide: cellSide, size: size))
        // A container, so the label names the grid instead of being stamped
        // onto every letter (VoiceOver read "Letter grid" 64 times, never a letter).
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Letter grid"))
        .accessibilityHint(Text("Drag across letters in a straight line to select a word"))
        .accessibilityIdentifier("search.grid")
    }


    /// The hint: a spotlight ring traveling the hinted word's whole line.
    @ViewBuilder
    private func hintRing(cellSide: CGFloat) -> some View {
        if let spot = hintSpot {
            RoundedRectangle(cornerRadius: cellSide * 0.18)
                .fill(Color.clear)
                .frame(width: cellSide * 0.88, height: cellSide * 0.88)
                .hintWiggle(true, accent: world.accent)
                .position(center(of: spot, cellSide: cellSide))
                .allowsHitTesting(false)
        }
    }

    private func tileFaces(size: Int, cellSide: CGFloat) -> some View {
        ForEach(0..<(size * size), id: \.self) { index in
            RoundedRectangle(cornerRadius: cellSide * 0.18)
                .fill(world.tileFace)
                .frame(width: cellSide * 0.88, height: cellSide * 0.88)
                .position(center(of: SearchCell(row: index / size, col: index % size),
                                 cellSide: cellSide))
        }
    }

    private func letterGlyphs(size: Int, cellSide: CGFloat) -> some View {
        let selected = Set(selection)
        return ForEach(0..<(size * size), id: \.self) { index in
            let cell = SearchCell(row: index / size, col: index % size)
            Text(verbatim: String(puzzle.letters[index]).uppercased())
                .font(.system(size: cellSide * 0.42,
                              weight: selected.contains(cell) ? .heavy : .semibold,
                              design: .rounded))
                .foregroundStyle(world.tileInk)
                .position(center(of: cell, cellSide: cellSide))
        }
    }

    /// Permanent bands for every found placement: thinner than the live
    /// selection, translucent fill plus outline — the lasting shape cue.
    private func foundBands(cellSide: CGFloat) -> some View {
        ForEach(foundPlacements, id: \.word) { placement in
            let shape = bandShape(band(for: placement), cellSide: cellSide,
                                  thickness: cellSide * 0.5)
            shape.fill(world.accent.opacity(0.22))
            shape.stroke(world.accent.opacity(0.55), lineWidth: 1.5)
        }
    }

    /// Strikethrough drawn over the letters of each found word.
    private func strikethroughs(cellSide: CGFloat) -> some View {
        ForEach(foundPlacements, id: \.word) { placement in
            bandShape(band(for: placement), cellSide: cellSide,
                      thickness: max(2.5, cellSide * 0.075))
                .fill(world.tileInk.opacity(0.55))
        }
    }

    @ViewBuilder
    private func selectionBand(cellSide: CGFloat) -> some View {
        if let first = selection.first, let last = selection.last {
            let shape = bandShape(SearchBand(start: first, end: last),
                                  cellSide: cellSide, thickness: cellSide * 0.72)
            ZStack {
                shape.fill(world.accent.opacity(0.28))
                shape.stroke(world.accent, lineWidth: 2.5)
            }
            .animation(reduceMotion ? .none : .snappy(duration: 0.12), value: selection)
        }
    }

    /// Just-accepted words keep the thick selection band for a beat over the
    /// new thin found band, then fade — the band visibly settles in place.
    @ViewBuilder
    private func settlingLayer(cellSide: CGFloat) -> some View {
        if let settlingBand {
            let shape = bandShape(settlingBand, cellSide: cellSide,
                                  thickness: cellSide * 0.72)
            ZStack {
                shape.fill(world.accent.opacity(0.32))
                shape.stroke(world.accent, lineWidth: 2.5)
            }
            .transition(.opacity)
        }
    }

    /// Rejected selections flip to a dashed, ink-dimmed band (pattern cue, not
    /// color alone), shake, and dissolve.
    private func fadingLayer(cellSide: CGFloat) -> some View {
        ForEach(fadingBands) { item in
            let shape = bandShape(item.band, cellSide: cellSide,
                                  thickness: cellSide * 0.72)
            ZStack {
                shape.fill(world.tileInk.opacity(0.12))
                shape.stroke(world.tileFace.opacity(0.9),
                             style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
            }
            .modifier(ShakeEffect(travel: item.shake ? cellSide * 0.16 : 0,
                                  animatableData: shakePhase))
            .transition(.opacity)
        }
    }

    // MARK: - Word list

    private func wordPanel(wide: Bool) -> some View {
        VStack(alignment: wide ? .leading : .center, spacing: 10) {
            Text("Hidden words")
                .font(.footnote.smallCaps())
                .foregroundStyle(world.tileFace.opacity(0.6))
            // The chips have opened definitions since Search shipped, but an 8pt book glyph at 60%
            // opacity told nobody: the mode read as having no lookup at all. Say it once, and only
            // once there is something to tap.
            if !foundWords.isEmpty {
                Text("Tap a found word for its definition")
                    .accessibilityIdentifier("search.tapHint")
                    .font(.caption2)
                    .foregroundStyle(world.tileFace.opacity(0.45))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                ForEach(placementWords, id: \.self) { word in
                    chip(for: word)
                }
            }
        }
        .animation(reduceMotion ? .none : .snappy(duration: 0.3), value: foundWords)
    }

    private func chip(for word: String) -> some View {
        let isFound = foundWords.contains(word)
        return Button {
            guard isFound else { return }
            defining = DefinedWord(word: word)
        } label: {
            HStack(spacing: 5) {
                if isFound {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2)
                }
                Text(verbatim: word.uppercased())
                    .font(.caption.weight(.semibold))
                    .strikethrough(isFound)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if isFound {
                    Image(systemName: "book")
                        .font(.system(size: 11, weight: .semibold))
                        .opacity(0.9)
                }
            }
            .foregroundStyle(isFound ? world.tileInk.opacity(0.75) : world.tileInk)
            .padding(.vertical, 7)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(isFound ? world.accent.opacity(0.85) : world.tileFace, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFound ? Text("\(word), found") : Text(verbatim: word))
        .accessibilityHint(isFound ? Text("Shows the definition") : Text(verbatim: ""))
        .accessibilityIdentifier("search.word.\(word.uppercased())")
    }

    // MARK: - Completion

    private var completionLayer: some View {
        ZStack {
            if let score = session.finalScore {
                completionOverlay(score: score)
            }
        }
        .animation(.easeOut(duration: 0.35), value: session.finalScore == nil)
    }

    private func completionOverlay(score: Int) -> some View {
        PuzzleCompleteOverlay(
            session: session,
            world: world,
            detail: Text("Every word, found."),
            continueTitle: continueTitle,
            onContinue: onContinue
        ) {
            dismiss()
        }
        .transition(reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.92)))
    }

    // MARK: - Drag selection

    private func dragGesture(cellSide: CGFloat, size: Int) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard session.finalScore == nil else { return }
                updateSelection(start: value.startLocation, location: value.location,
                                cellSide: cellSide, size: size)
            }
            .onEnded { _ in
                submitSelection()
            }
    }

    private func updateSelection(start: CGPoint, location: CGPoint,
                                 cellSide: CGFloat, size: Int) {
        if anchor == nil {
            anchor = cell(at: start, cellSide: cellSide, size: size)
        }
        guard let anchor else { return }

        let origin = center(of: anchor, cellSide: cellSide)
        let dx = location.x - origin.x
        let dy = location.y - origin.y
        var cells = [anchor]
        if hypot(dx, dy) > cellSide * 0.45 {
            // Snap to the nearest of the 8 rays, then walk it cell by cell
            // toward the finger, clamped to the grid.
            let sector = Int((atan2(dy, dx) / (.pi / 4)).rounded())
            let direction = Self.rayDirections[(sector + 8) % 8]
            let unitLength = CGFloat(direction.dr * direction.dr
                + direction.dc * direction.dc).squareRoot()
            let projected = dx * CGFloat(direction.dc) / unitLength
                + dy * CGFloat(direction.dr) / unitLength
            var steps = max(0, Int((projected / (cellSide * unitLength)).rounded()))

            var maxSteps = 0
            while inBounds(row: anchor.row + direction.dr * (maxSteps + 1),
                           col: anchor.col + direction.dc * (maxSteps + 1), size: size) {
                maxSteps += 1
            }
            steps = min(steps, maxSteps)
            if steps > 0 {
                for k in 1...steps {
                    cells.append(SearchCell(row: anchor.row + direction.dr * k,
                                            col: anchor.col + direction.dc * k))
                }
            }
        }

        if cells != selection {
            selection = cells
            if cells.count != lastPostedLength {
                lastPostedLength = cells.count
                EventBus.shared.post(.selectionChanged(length: cells.count))
            }
        }
    }

    private func submitSelection() {
        defer {
            anchor = nil
            selection = []
            if lastPostedLength != 0 {
                lastPostedLength = 0
                EventBus.shared.post(.selectionChanged(length: 0))
            }
        }
        guard selection.count >= 2,
              let first = selection.first, let last = selection.last else { return }

        let puzzle = puzzle
        let forward = String(selection.map { puzzle.letters[$0.row * puzzle.size + $0.col] })
        let backward = String(forward.reversed())
        let before = foundWords

        // Players drag either direction: a .notOnBoard forward read gets a
        // second chance reversed, and whichever lands is the outcome.
        let outcome = session.submit(forward)
        if case .notOnBoard = outcome {
            _ = session.submit(backward)
        }

        let band = SearchBand(start: first, end: last)
        if foundWords.count > before.count {
            acceptPulse += 1
            settlingBand = band
            let settleDelay = reduceMotion ? 80 : 360
            Task {
                try? await Task.sleep(for: .milliseconds(settleDelay))
                withAnimation(.easeOut(duration: 0.3)) { settlingBand = nil }
            }
        } else if before.contains(forward.lowercased()) || before.contains(backward.lowercased()) {
            // Re-finding a found word: dissolve quietly, no scolding shake.
            dissolve(band, shake: false)
        } else {
            rejectPulse += 1
            dissolve(band, shake: !reduceMotion)
        }
    }

    private func dissolve(_ band: SearchBand, shake: Bool) {
        let fading = FadingBand(id: UUID(), band: band, shake: shake)
        fadingBands.append(fading)
        if shake {
            withAnimation(.linear(duration: 0.4)) { shakePhase += 1 }
        }
        Task {
            try? await Task.sleep(for: .milliseconds(420))
            withAnimation(.easeOut(duration: 0.25)) {
                fadingBands.removeAll { $0.id == fading.id }
            }
        }
    }

    // MARK: - Geometry

    /// The 8 unit rays, indexed by 45° angle sector from screen-space +x.
    private static let rayDirections: [(dr: Int, dc: Int)] = [
        (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1),
    ]

    private func inBounds(row: Int, col: Int, size: Int) -> Bool {
        row >= 0 && row < size && col >= 0 && col < size
    }

    private func cell(at point: CGPoint, cellSide: CGFloat, size: Int) -> SearchCell? {
        let col = Int(floor(point.x / cellSide))
        let row = Int(floor(point.y / cellSide))
        guard inBounds(row: row, col: col, size: size) else { return nil }
        return SearchCell(row: row, col: col)
    }

    private func center(of cell: SearchCell, cellSide: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(cell.col) + 0.5) * cellSide,
                y: (CGFloat(cell.row) + 0.5) * cellSide)
    }

    private func band(for placement: SearchPuzzle.Placement) -> SearchBand {
        SearchBand(
            start: SearchCell(row: placement.row, col: placement.col),
            end: SearchCell(row: placement.row + placement.dr * (placement.word.count - 1),
                            col: placement.col + placement.dc * (placement.word.count - 1)))
    }

    private func bandShape(_ band: SearchBand, cellSide: CGFloat,
                           thickness: CGFloat) -> BandShape {
        BandShape(start: center(of: band.start, cellSide: cellSide),
                  end: center(of: band.end, cellSide: cellSide),
                  thickness: thickness)
    }
}

// MARK: - Support types

private struct SearchCell: Hashable {
    var row: Int
    var col: Int
}

private struct SearchBand: Equatable {
    var start: SearchCell
    var end: SearchCell
}

private struct FadingBand: Identifiable, Equatable {
    let id: UUID
    var band: SearchBand
    var shake: Bool
}

/// A rounded capsule band along the segment between two cell centers — the
/// selection/found highlight of a classic word search.
private struct BandShape: Shape {
    var start: CGPoint
    var end: CGPoint
    var thickness: CGFloat

    var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
        get { AnimatablePair(start.animatableData, end.animatableData) }
        set {
            start.animatableData = newValue.first
            end.animatableData = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        _ = rect
        let angle = atan2(end.y - start.y, end.x - start.x)
        let length = hypot(end.x - start.x, end.y - start.y) + thickness
        let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let box = CGRect(x: -length / 2, y: -thickness / 2,
                         width: length, height: thickness)
        let transform = CGAffineTransform(translationX: mid.x, y: mid.y)
            .rotated(by: angle)
        return Path(roundedRect: box, cornerRadius: thickness / 2)
            .applying(transform)
    }
}

/// Horizontal shake for rejected submissions; `travel` 0 renders inert so the
/// same layer serves gentle (already-found) dissolves.
private struct ShakeEffect: GeometryEffect {
    var travel: CGFloat
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(
            translationX: travel * sin(animatableData * .pi * 6), y: 0))
    }
}

// MARK: - Preview

#Preview {
    SearchPlayPreview()
}

private struct SearchPlayPreview: View {
    var body: some View {
        ZStack {
            if let dictionary = try? WordDictionary() {
                let board = Daily.board(mode: .search, dictionary: dictionary)
                let world = WorldCatalog.world(for: board.world)
                world.backgroundGradient.ignoresSafeArea()
                SearchPlayView(
                    session: GameSession(mode: .search, board: board, dictionary: dictionary),
                    world: world)
            }
        }
    }
}
