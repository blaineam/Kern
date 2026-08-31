import SwiftUI

/// The hint gesture: a short rock-and-settle wiggle plus an accent ring, so
/// the cue never rides on motion alone (Reduce Motion keeps only the ring).
struct HintWiggle: ViewModifier {
    let active: Bool
    let accent: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .phaseAnimator(
                active && !reduceMotion ? [0, -6, 6, -4, 4, 0] : [0],
                trigger: active
            ) { view, angle in
                view.rotationEffect(.degrees(angle))
            } animation: { _ in
                .snappy(duration: 0.14)
            }
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(accent, lineWidth: 3)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.25), value: active)
    }
}

extension View {
    func hintWiggle(_ active: Bool, accent: Color) -> some View {
        modifier(HintWiggle(active: active, accent: accent))
    }
}
