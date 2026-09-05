import Foundation
import SwiftUI

/// The letter wheel. Six or seven letters sit on distinct nodes (duplicates
/// included) around a ring; a drag chains node to node to build a word — each
/// node once per word, backtracking onto the previous node retracts a step —
/// and releasing submits. Selection never signals by color alone: chosen
/// nodes gain a drawn border and a lift alongside the line threading through.
struct LetterWheelView: View {
    let letters: [Character]
    let arrangement: [Int]
    let world: World
    let isEnabled: Bool
    let hintNodes: [Int]?
    @State private var hintSpot: Int?
    /// Every node the current hint has already spelled — the word stays readable.
    @State private var hintTrail: [Int] = []
    let onWordChanged: @MainActor (String) -> Void
    let onSubmit: @MainActor (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selection: [Int] = []
    @State private var dragPoint: CGPoint?

    var body: some View {
        wheelBody
            .task(id: hintNodes) {
                hintSpot = nil
                hintTrail = []
                guard let nodes = hintNodes, !nodes.isEmpty else { return }
                // Paced to be read, not glimpsed: 200ms a letter with a single dot
                // moving meant the word was gone before you had spelled it. Each
                // letter now holds, the ones already visited stay lit, and the whole
                // word sits complete for a beat before it repeats.
                for pass in 0..<2 {
                    hintTrail = []
                    for node in nodes {
                        hintSpot = node
                        hintTrail.append(node)
                        try? await Task.sleep(for: .milliseconds(pass == 0 ? 420 : 320))
                        if Task.isCancelled { hintSpot = nil; hintTrail = []; return }
                    }
                    hintSpot = nil
                    try? await Task.sleep(for: .milliseconds(1_100))
                    if Task.isCancelled { hintTrail = []; return }
                }
                hintSpot = nil
                hintTrail = []
            }
    }

    private var wheelBody: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = side * 0.36
            let nodeSize = min(max(side * 0.19, 34), 64)
            let positions = nodePositions(center: center, radius: radius)
            ZStack {
                Circle()
                    .stroke(world.tileFace.opacity(0.3), lineWidth: 1.5)
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)
                selectionLine(positions: positions, width: max(5, nodeSize * 0.12))
                ForEach(letters.indices, id: \.self) { index in
                    node(index, size: nodeSize)
                        .position(positions[index])
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(dragGesture(positions: positions, hitRadius: nodeSize * 0.55))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Letter wheel"))
    }

    private func node(_ index: Int, size: CGFloat) -> some View {
        let selected = selection.contains(index)
        let hinted = hintSpot == index
        let trailed = hintTrail.contains(index)
        return Text(verbatim: String(letters[index]).uppercased())
            .font(.system(size: size * 0.44, weight: .semibold, design: .rounded))
            .foregroundStyle(world.tileInk)
            .frame(width: size, height: size)
            .background(Circle().fill(trailed ? world.accent.opacity(0.35) : world.tileFace))
            .overlay(
                Circle().strokeBorder(world.accent,
                                      lineWidth: selected || hinted ? 3 : (trailed ? 2 : 0)))
            .hintWiggle(hinted, accent: world.accent)
            .shadow(
                color: world.backgroundTop.opacity(selected ? 0.45 : 0),
                radius: selected ? 6 : 0, x: 0, y: selected ? 4 : 0)
            .scaleEffect(selected && !reduceMotion ? 1.12 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selected)
            .animation(reduceMotion ? .none : .easeOut(duration: 0.2), value: trailed)
            .accessibilityLabel(Text(verbatim: String(letters[index]).uppercased()))
    }

    private func selectionLine(positions: [CGPoint], width: CGFloat) -> some View {
        Path { path in
            guard let first = selection.first else { return }
            path.move(to: positions[first])
            for index in selection.dropFirst() {
                path.addLine(to: positions[index])
            }
            if let dragPoint {
                path.addLine(to: dragPoint)
            }
        }
        .stroke(
            world.accent.opacity(0.85),
            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func dragGesture(positions: [CGPoint], hitRadius: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard isEnabled else { return }
                dragPoint = value.location
                guard let hit = nodeIndex(at: value.location, positions: positions, hitRadius: hitRadius) else {
                    return
                }
                if let last = selection.last {
                    if hit == last { return }
                    if selection.count >= 2, hit == selection[selection.count - 2] {
                        selection.removeLast()
                        onWordChanged(word)
                    } else if !selection.contains(hit) {
                        selection.append(hit)
                        onWordChanged(word)
                    }
                } else {
                    selection.append(hit)
                    onWordChanged(word)
                }
            }
            .onEnded { _ in
                let submitted = word
                selection.removeAll()
                dragPoint = nil
                guard !submitted.isEmpty else { return }
                onWordChanged("")
                guard isEnabled else { return }
                onSubmit(submitted)
            }
    }

    private var word: String {
        String(selection.map { letters[$0] })
    }

    private func nodeIndex(at point: CGPoint, positions: [CGPoint], hitRadius: CGFloat) -> Int? {
        var best: (index: Int, distance: CGFloat)?
        for (index, position) in positions.enumerated() {
            let distance = hypot(point.x - position.x, point.y - position.y)
            if distance <= hitRadius, distance < (best?.distance ?? .infinity) {
                best = (index, distance)
            }
        }
        return best?.index
    }

    private func nodePositions(center: CGPoint, radius: CGFloat) -> [CGPoint] {
        let count = max(letters.count, 1)
        return letters.indices.map { index in
            let slot = arrangement.indices.contains(index) ? arrangement[index] : index
            let angle = Double(slot) / Double(count) * 2 * .pi - .pi / 2
            return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }
    }
}
