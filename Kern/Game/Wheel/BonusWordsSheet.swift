import SwiftUI

/// Every extra word the player built that isn't part of the crossword — the
/// bonus bank, itemized. Each chip opens the system dictionary, so the bank
/// doubles as a vocabulary shelf.
struct BonusWordsSheet: View {
    let found: [GameSession.Found]
    let world: World

    @Environment(\.dismiss) private var dismiss
    @State private var defining: DefinedWord?

    var body: some View {
        ZStack {
            world.backgroundTop.ignoresSafeArea()
            VStack(spacing: 14) {
                Capsule()
                    .fill(world.tileFace.opacity(0.35))
                    .frame(width: 38, height: 5)
                    .padding(.top, 10)
                Text("Bonus words")
                    .accessibilityIdentifier("bonus.sheet")
                    .font(.headline.smallCaps())
                    .foregroundStyle(world.tileFace.opacity(0.8))
                if sorted.isEmpty {
                    Spacer()
                    Text("Words beyond the grid bank here.")
                        .accessibilityIdentifier("bonus.empty")
                        .font(.footnote)
                        .foregroundStyle(world.tileFace.opacity(0.5))
                    Spacer()
                } else {
                    ScrollView {
                        ChainFlowLayout(spacing: 7) {
                            ForEach(sorted) { entry in
                                chip(entry)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .definitionSheet(for: $defining)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    /// Longest first, then alphabetical — same shelf order as Chain's tray.
    private var sorted: [GameSession.Found] {
        found.sorted { a, b in
            if a.word.count != b.word.count { return a.word.count > b.word.count }
            return a.word < b.word
        }
    }

    private func chip(_ entry: GameSession.Found) -> some View {
        Button {
            defining = DefinedWord(word: entry.word)
        } label: {
            HStack(spacing: 5) {
                Text(verbatim: entry.word.uppercased())
                    .font(.caption.weight(.semibold))
                Text(verbatim: "\(entry.points)")
                    .font(.caption2.weight(.medium))
                    .opacity(0.55)
                Image(systemName: "book")
                    .font(.system(size: 8, weight: .semibold))
                    .opacity(0.45)
            }
            .foregroundStyle(world.tileInk)
            .padding(.vertical, 7)
            .padding(.horizontal, 11)
            .background(world.tileFace.opacity(0.92), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(entry.word), \(entry.points) points"))
        .accessibilityHint(Text("Shows the definition"))
        .accessibilityIdentifier("bonus.word.\(entry.word)")
    }
}
