import KernCore
import SwiftUI

/// The trophy shelf: every accepted word, longest first, with its points.
/// Resonant words carry an accent dot and glow — marker plus color, never
/// color alone.
struct ChainFoundTray: View {
    let found: [GameSession.Found]
    let world: World
    /// The shelf is a short strip under a stacked board; beside a wide board
    /// it is a whole column and should use the height it is given.
    var maxHeight: CGFloat = 150
    /// Tapping a chip looks the word up — the game teaches what it accepts.
    var onDefine: ((String) -> Void)? = nil

    var body: some View {
        ScrollView {
            if found.isEmpty {
                Text("Words you find gather here.")
                    .font(.footnote)
                    .foregroundStyle(world.tileFace.opacity(0.45))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            } else {
                ChainFlowLayout(spacing: 6) {
                    ForEach(sorted) { entry in
                        wordChip(entry)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: maxHeight)
    }

    /// Length descending, then alphabetical — the biggest finds headline.
    private var sorted: [GameSession.Found] {
        found.sorted { a, b in
            if a.word.count != b.word.count { return a.word.count > b.word.count }
            return a.word < b.word
        }
    }

    private func wordChip(_ entry: GameSession.Found) -> some View {
        let resonant = entry.resonance != nil
        return Button {
            onDefine?(entry.word)
        } label: {
            HStack(spacing: 5) {
                if resonant {
                    Circle()
                        .fill(world.accent)
                        .frame(width: 5, height: 5)
                }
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
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(world.tileFace.opacity(0.92), in: Capsule())
            .shadow(color: world.accent.opacity(resonant ? 0.65 : 0), radius: resonant ? 5 : 0)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(entry))
        .accessibilityHint(Text("Shows the definition"))
        .accessibilityIdentifier("chain.tray.\(entry.word)")
    }

    private func accessibilityLabel(_ entry: GameSession.Found) -> Text {
        entry.resonance != nil
            ? Text("\(entry.word), \(entry.points) points, resonant")
            : Text("\(entry.word), \(entry.points) points")
    }
}

/// Minimal leading-aligned flow: rows wrap like text. Enough for word chips,
/// not a general-purpose layout.
struct ChainFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            maxX = max(maxX, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width == .infinity ? maxX : width, height: y + rowHeight)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > bounds.width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                anchor: .topLeading,
                proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
