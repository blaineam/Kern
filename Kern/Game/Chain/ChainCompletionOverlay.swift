import SwiftUI

/// End-of-round card: the final score lands with a spring, quality tells the
/// story, Done hands control back. Celebration stays restrained — one ring,
/// one pop — and calms further under Reduce Motion.
struct ChainCompletionOverlay: View {
    let score: Int
    let quality: Double
    let wordCount: Int
    let world: World
    var continueTitle: String = ""
    var onContinue: (() -> Void)? = nil
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var revealed = false
    @State private var burst = false

    var body: some View {
        ZStack {
            world.backgroundTop.opacity(0.92)
                .ignoresSafeArea()
            VStack(spacing: 20) {
                Text("Puzzle complete")
                    .font(.headline.smallCaps())
                    .foregroundStyle(world.tileFace.opacity(0.7))
                ZStack {
                    Circle()
                        .stroke(world.accent, lineWidth: 3)
                        .frame(width: 160, height: 160)
                        .scaleEffect(burst ? 1.9 : 0.55)
                        .opacity(burst ? 0 : 0.7)
                    Text(verbatim: "\(score)")
                        .font(.system(size: 76, weight: .heavy, design: .rounded))
                        .foregroundStyle(world.tileFace)
                        .scaleEffect(revealed ? 1 : 0.4)
                        .opacity(revealed ? 1 : 0)
                        .accessibilityLabel(Text("Final score \(score)"))
                }
                Text("\(qualityPercent)% of par · \(wordCount) words")
                    .font(.subheadline)
                    .foregroundStyle(world.tileFace.opacity(0.85))
                VStack(spacing: 12) {
                    if let onContinue {
                        Button(action: onContinue) {
                            Text(verbatim: continueTitle)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(world.tileInk)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 44)
                                .background(world.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: onDone) {
                        Text("Home")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(world.tileFace.opacity(0.85))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 24)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 8)
                .opacity(revealed ? 1 : 0)
            }
            .padding(24)
        }
        .onAppear(perform: reveal)
    }

    private var qualityPercent: Int {
        Int((quality * 100).rounded())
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
