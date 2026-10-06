import Foundation
import SwiftUI

/// The living world behind a board: the world gradient, a parametric
/// flat-silhouette scenery layer (each world reads as a *place* — seafloor
/// dunes, mountain ridges, bookshelves, a skyline), a continuous particle
/// field, and event-driven flourishes.
/// Callers place it in a `ZStack` behind content with `.ignoresSafeArea()`.
///
/// Strictly expressive by construction — it listens to `EventBus` and can
/// never influence gameplay or scoring. It also never intercepts touches
/// and hides itself from accessibility.
///
/// Performance: one `Canvas` drawn per `TimelineView` frame; the ambient
/// field is a pure function of time (deterministic per-index hashing), so
/// there is no per-frame state mutation, no per-particle views, and live
/// particles stay under a global cap shared with bursts and set pieces.
struct WorldSceneView: View {
    let world: World

    private let config: WorldFXConfig
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fx = FXState()

    init(world: World) {
        self.world = world
        config = .config(for: world.id)
    }

    private var schedule: AnimationTimelineSchedule {
        #if DEBUG
        // XCUITest: one still frame, so the app can go idle between steps.
        if UITestMode.isActive { return .animation(minimumInterval: nil, paused: true) }
        #endif
        return .animation(minimumInterval: reduceMotion ? 1.0 / 30.0 : nil)
    }

    var body: some View {
        ZStack {
            world.backgroundGradient
            TimelineView(schedule) { timeline in
                let snapshot = FXSnapshot(world: world, config: config, state: fx, now: timeline.date)
                Canvas { context, size in
                    SceneRenderer.draw(snapshot, into: context, size: size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { fx.setCalm(reduceMotion, at: .now) }
        .onChange(of: reduceMotion) { _, calm in
            fx.setCalm(calm, at: .now)
        }
        .onChange(of: EventBus.shared.posted) { _, posted in
            guard let posted else { return }
            fx.handle(posted.event, at: .now)
        }
    }
}

/// Draw-order composition for one frame. The reject dip desaturates only
/// the particle layer (a filtered copy of the context), never the world.
enum SceneRenderer {
    /// Global live-particle cap; bursts and set pieces spend from the same
    /// budget so celebration moments never stack past it.
    static let particleCap = 120

    static func draw(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        SceneryRenderer.draw(snap, into: context, size: size)
        AmbientFieldRenderer.drawBackdrop(snap, into: context, size: size)

        var field = context
        if snap.rejectDip > 0.01 {
            field.addFilter(.saturation(1 - 0.55 * snap.rejectDip))
            field.opacity = 1 - 0.12 * snap.rejectDip
        }
        let burstLoad = FlourishRenderer.burstLoad(snap.bursts, at: snap.now)
        let setPieceReserve = snap.setPieces.isEmpty ? 0 : 40
        let budget = max(8, particleCap - burstLoad - setPieceReserve)
        AmbientFieldRenderer.drawField(snap, into: field, size: size, budget: budget)
        AmbientFieldRenderer.drawDressing(snap, into: field, size: size)

        FlourishRenderer.drawCelebration(snap, into: context, size: size)
        FlourishRenderer.drawBursts(snap, into: context, size: size)
        FlourishRenderer.drawPulses(snap, into: context, size: size)
        SignatureRenderer.draw(snap, into: context, size: size)
    }
}

#Preview {
    WorldSceneView(world: WorldCatalog.ocean)
}
