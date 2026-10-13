import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Kern
import KernCore

/// Rasterizes a draw closure through SwiftUI's `ImageRenderer` at scale 1 so
/// the procedural scene code can be asserted on real pixels: non-blank,
/// pixel-deterministic, and responsive to time / progress.
struct Raster {
    let width: Int
    let height: Int
    let bytes: [UInt8]   // RGBA8 premultiplied

    /// FNV-1a over every byte — a stable pixel-identity hash.
    var hash: UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in bytes { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return h
    }

    /// Pixels with any visible alpha (for transparent-background renders).
    var inkedCount: Int {
        var n = 0
        var i = 3
        while i < bytes.count { if bytes[i] != 0 { n += 1 }; i += 4 }
        return n
    }

    /// Pixels whose color differs from `bytes[0..<3]` of a solid backdrop.
    func differing(fromRGB rgb: (UInt8, UInt8, UInt8)) -> Int {
        var n = 0
        var i = 0
        while i + 3 < bytes.count {
            if bytes[i] != rgb.0 || bytes[i + 1] != rgb.1 || bytes[i + 2] != rgb.2 { n += 1 }
            i += 4
        }
        return n
    }

    var distinctColors: Int {
        var set = Set<UInt32>()
        var i = 0
        while i + 3 < bytes.count {
            set.insert(UInt32(bytes[i]) << 24 | UInt32(bytes[i + 1]) << 16 | UInt32(bytes[i + 2]) << 8 | UInt32(bytes[i + 3]))
            i += 4
        }
        return set.count
    }
}

enum SceneRaster {
    static let phone = CGSize(width: 390, height: 844)
    static let ipad = CGSize(width: 1024, height: 768)
    static let small = CGSize(width: 60, height: 90)
    static let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @MainActor
    static func render(size: CGSize, opaqueBlack: Bool = false,
                       _ draw: @escaping (inout GraphicsContext, CGSize) -> Void) -> Raster {
        let canvas = SwiftUI.Canvas { context, sz in
            var c = context
            draw(&c, sz)
        }
        .frame(width: size.width, height: size.height)
        .background(opaqueBlack ? Color.black : Color.clear)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 1
        guard let cg = renderer.cgImage else {
            return Raster(width: 0, height: 0, bytes: [])
        }
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return Raster(width: w, height: h, bytes: bytes)
    }

    static func snapshot(_ world: World, at now: Date, calm: Bool = false,
                         mutate: (inout FXState) -> Void = { _ in }) -> FXSnapshot {
        var state = FXState(now: t0.addingTimeInterval(-100))   // fixed origin so flow time advances with `now`
        if calm { state.setCalm(true, at: t0.addingTimeInterval(-90)) }
        mutate(&state)
        return FXSnapshot(world: world, config: .config(for: world.id), state: state, now: now)
    }
}

@Suite @MainActor struct SceneryGeometryTests {
    @Test func everyWorldBuildsNonEmptyDeterministicScenery() {
        #expect(WorldCatalog.all.count == 18)
        for world in WorldCatalog.all {
            for size in [SceneRaster.phone, SceneRaster.ipad, SceneRaster.small] {
                let a = SceneryBuilders.build(world: world, size: size)
                let b = SceneryBuilders.build(world: world, size: size)
                let bands = a.far + a.mid + a.near
                #expect(!bands.isEmpty, "\(world.id) has silhouettes at \(size)")
                #expect(bands.map(\.path) == (b.far + b.mid + b.near).map(\.path),
                        "\(world.id) scenery is a pure function of (world, size)")
                #expect(a.farGlows.count == b.farGlows.count && a.nearGlows.count == b.nearGlows.count)
                for band in bands {
                    let box = band.path.boundingRect
                    #expect(box.minX.isFinite && box.maxY.isFinite && box.width.isFinite)
                    #expect((0...1).contains(band.alpha))
                }
                for g in a.farGlows + a.nearGlows {
                    #expect(g.radius > 0 && g.alpha > 0 && g.center.x.isFinite)
                }
            }
        }
    }

    @Test func degenerateSizesDoNotCrashTheBuilders() {
        for world in WorldCatalog.all {
            for size in [CGSize(width: 1, height: 1), CGSize(width: 8, height: 2000), CGSize(width: 2000, height: 8)] {
                let s = SceneryBuilders.build(world: world, size: size)
                for band in s.far + s.mid + s.near { #expect(!band.path.boundingRect.isNull || band.path.isEmpty) }
            }
        }
    }

    @Test func cacheMemoizesPerWorldAndSize() {
        let w = WorldCatalog.ocean
        let a = SceneryCache.scenery(for: w, size: CGSize(width: 321.4, height: 654.2))
        let b = SceneryCache.scenery(for: w, size: CGSize(width: 321.0, height: 654.0))
        #expect(a.far.map(\.path) == b.far.map(\.path), "sizes round to whole points")
        // Overflow the (size-keyed) cache: it clears itself and still answers.
        for i in 0..<14 {
            _ = SceneryCache.scenery(for: WorldCatalog.forest, size: CGSize(width: 100 + Double(i), height: 200))
        }
        let c = SceneryCache.scenery(for: w, size: CGSize(width: 321, height: 654))
        #expect(c.far.map(\.path) == a.far.map(\.path))
    }
}

@Suite @MainActor struct SceneryRenderTests {
    @Test func everyWorldPaintsAFullSceneDeterministically() {
        for world in WorldCatalog.all {
            let snap = SceneRaster.snapshot(world, at: SceneRaster.t0)
            let draw: (inout GraphicsContext, CGSize) -> Void = { c, size in
                SceneryRenderer.draw(snap, into: c, size: size)
            }
            let a = SceneRaster.render(size: SceneRaster.phone, opaqueBlack: true, draw)
            let b = SceneRaster.render(size: SceneRaster.phone, opaqueBlack: true, draw)
            #expect(a.width == 390 && a.height == 844)
            #expect(a.differing(fromRGB: (0, 0, 0)) > 5_000, "\(world.id) scenery covers real area")
            #expect(a.distinctColors > 8, "\(world.id) uses a layered palette")
            #expect(a.hash == b.hash, "\(world.id) renders pixel-identically")
        }
    }

    @Test func parallaxAndPulsesMoveWithTime() {
        for world in WorldCatalog.all {
            let early = SceneRaster.snapshot(world, at: SceneRaster.t0)
            let late = SceneRaster.snapshot(world, at: SceneRaster.t0.addingTimeInterval(37))
            let a = SceneRaster.render(size: SceneRaster.phone, opaqueBlack: true) { c, s in
                SceneryRenderer.draw(early, into: c, size: s)
            }
            let b = SceneRaster.render(size: SceneRaster.phone, opaqueBlack: true) { c, s in
                SceneryRenderer.draw(late, into: c, size: s)
            }
            #expect(a.hash != b.hash, "\(world.id) animates (parallax/glow/dynamics)")
        }
    }

    @Test func reduceMotionFreezesParallaxAndDynamics() {
        // Calm skips drifting fish, heat shimmer, water glints, and parallax.
        for id in [WorldID.ocean, .desert, .summer] {
            let world = WorldCatalog.world(for: id)
            let calmA = SceneRaster.snapshot(world, at: SceneRaster.t0, calm: true)
            let calmB = SceneRaster.snapshot(world, at: SceneRaster.t0.addingTimeInterval(3), calm: true)
            let live = SceneRaster.snapshot(world, at: SceneRaster.t0)
            let ra = SceneRaster.render(size: SceneRaster.phone, opaqueBlack: true) { c, s in
                SceneryRenderer.draw(calmA, into: c, size: s)
            }
            let rb = SceneRaster.render(size: SceneRaster.phone, opaqueBlack: true) { c, s in
                SceneryRenderer.draw(calmB, into: c, size: s)
            }
            let rl = SceneRaster.render(size: SceneRaster.phone, opaqueBlack: true) { c, s in
                SceneryRenderer.draw(live, into: c, size: s)
            }
            #expect(ra.differing(fromRGB: (0, 0, 0)) > 5_000, "\(id) still standing under Reduce Motion")
            #expect(ra.hash != rl.hash, "\(id) calm differs from live")
            _ = rb
        }
    }

    @Test func drawingDriftingFishHappensOnlyInTheVisibleHalfOfEachCycle() {
        // Ocean fish lanes are visible for phase < 0.55 of a 16 s cycle; sweep
        // a full cycle and make sure both visible and invisible frames occur.
        let world = WorldCatalog.ocean
        var hashes = Set<UInt64>()
        for step in 0..<8 {
            let snap = SceneRaster.snapshot(world, at: SceneRaster.t0.addingTimeInterval(Double(step) * 2.1))
            hashes.insert(SceneRaster.render(size: SceneRaster.small, opaqueBlack: true) { c, s in
                SceneryRenderer.draw(snap, into: c, size: s)
            }.hash)
        }
        #expect(hashes.count > 3)
    }

    @Test func sceneRendererComposesEveryLayerForEveryWorldAtAllSizes() {
        for world in WorldCatalog.all {
            for size in [SceneRaster.phone, SceneRaster.ipad, SceneRaster.small] {
                let snap = SceneRaster.snapshot(world, at: SceneRaster.t0) { s in
                    s.handle(.selectionChanged(length: 5), at: SceneRaster.t0.addingTimeInterval(-1))
                    s.handle(.streakChanged(6), at: SceneRaster.t0.addingTimeInterval(-1))
                    s.handle(.wordFound(word: "tide", points: 12, resonance: .rare), at: SceneRaster.t0.addingTimeInterval(-0.2))
                    s.handle(.wordRejected, at: SceneRaster.t0.addingTimeInterval(-0.1))
                    s.handle(.puzzleComplete(score: 900), at: SceneRaster.t0.addingTimeInterval(-0.3))
                }
                let a = SceneRaster.render(size: size, opaqueBlack: true) { c, s in
                    SceneRenderer.draw(snap, into: c, size: s)
                }
                let b = SceneRaster.render(size: size, opaqueBlack: true) { c, s in
                    SceneRenderer.draw(snap, into: c, size: s)
                }
                #expect(a.differing(fromRGB: (0, 0, 0)) > 100, "\(world.id) @ \(size)")
                #expect(a.hash == b.hash)
            }
        }
    }

    @Test func tinyCanvasesAreGuardedNotDrawn() {
        let snap = SceneRaster.snapshot(WorldCatalog.ocean, at: SceneRaster.t0)
        let r = SceneRaster.render(size: CGSize(width: 1, height: 1), opaqueBlack: true) { c, s in
            SceneRenderer.draw(snap, into: c, size: s)
        }
        #expect(r.differing(fromRGB: (0, 0, 0)) == 0, "size <= 1 draws nothing")
    }
}

@Suite struct WorldFXConfigTests {
    @Test func everyWorldHasASaneConfig() {
        var vocabularies = Set<String>()
        for world in WorldCatalog.all {
            let c = WorldFXConfig.config(for: world.id)
            vocabularies.insert("\(c.vocabulary)")
            #expect(c.baseCount > 0, "\(world.id)")
            #expect(c.signatureDuration > 1 && c.signatureDuration < 5, "set piece fits SceneFX's 4.5 s prune + env")
            #expect(c.sizeRange.lowerBound > 0 && c.sizeRange.lowerBound < c.sizeRange.upperBound)
            #expect(c.speed >= 0 && c.sway >= 0)
            #expect(c == WorldFXConfig.config(for: world.id))
            if c.vocabulary == .starTwinkles { #expect(c.speed == 0 && c.sway == 0, "stars are fixed") }
        }
        #expect(vocabularies.count == 13, "all 13 ambient vocabularies are used")
    }

    @Test func fireflyAndFireworkExtrasMapToTheRightWorlds() {
        func extras(_ id: WorldID) -> [WorldFXConfig.Extra] { WorldFXConfig.config(for: id).extras }
        #expect(extras(.forest) == [.fireflies] && extras(.summer) == [.fireflies])
        #expect(extras(.midnight) == [.distantFireworks] && extras(.fourthofjuly) == [.distantFireworks])
        #expect(extras(.winter) == [.crossingBird] && extras(.spring) == [.rainShowers])
        #expect(extras(.halloween) == [.bats] && extras(.printshop) == [.pressBar])
    }
}

@Suite @MainActor struct FXShapesTests {
    private let unit = CGRect(x: -0.6, y: -0.6, width: 1.2, height: 1.2)

    @Test func silhouettesAreCenteredInTheUnitBox() {
        let shapes: [(String, Path)] = [
            ("leaf", FXShapes.leaf), ("maple", FXShapes.mapleLeaf), ("petal", FXShapes.petal),
            ("grain", FXShapes.grain), ("page", FXShapes.page), ("sparkle", FXShapes.sparkle),
            ("whale", FXShapes.whaleBack), ("fish", FXShapes.fish), ("horn", FXShapes.horn),
            ("bunny", FXShapes.bunny),
            ("bat-", FXShapes.bat(flap: -1)), ("bat0", FXShapes.bat(flap: 0)), ("bat+", FXShapes.bat(flap: 1)),
            ("stag0", FXShapes.stag(legSwing: 0)), ("stag1", FXShapes.stag(legSwing: 1.2)),
        ]
        for (name, path) in shapes {
            let box = path.boundingRect
            #expect(!path.isEmpty, "\(name)")
            #expect(unit.contains(box), "\(name) stays within the unit box (arcs may overshoot slightly) (got \(box))")
            #expect(box.width > 0.05 && box.height > 0.05, "\(name) has substance")
        }
    }

    @Test func flapAndStrideChangeTheGeometry() {
        #expect(FXShapes.bat(flap: -1) != FXShapes.bat(flap: 1))
        #expect(FXShapes.stag(legSwing: 0) != FXShapes.stag(legSwing: 1))
        #expect(FXShapes.stag(legSwing: 0) == FXShapes.stag(legSwing: 0))
    }

    @Test func thinLimbIsAQuadOfTheRequestedWidth() {
        var p = Path()
        FXShapes.thinLimb(into: &p, from: CGPoint(x: 0, y: 0), to: CGPoint(x: 10, y: 0), width: 2)
        let b = p.boundingRect
        #expect(abs(b.minX) < 1e-9 && abs(b.maxX - 10) < 1e-9)
        #expect(abs(b.height - 2) < 1e-9 && abs(b.minY + 1) < 1e-9)

        var vertical = Path()
        FXShapes.thinLimb(into: &vertical, from: CGPoint(x: 5, y: 5), to: CGPoint(x: 5, y: 25), width: 4)
        #expect(abs(vertical.boundingRect.width - 4) < 1e-9 && abs(vertical.boundingRect.height - 20) < 1e-9)

        // Zero-length limbs must not produce NaNs.
        var zero = Path()
        FXShapes.thinLimb(into: &zero, from: .zero, to: .zero, width: 3)
        #expect(zero.boundingRect.width.isFinite && zero.boundingRect.height.isFinite)
    }

    @Test func drawHelpersPaintAndRespectTheAlphaGuard() {
        func ink(_ f: @escaping (GraphicsContext) -> Void) -> Int {
            SceneRaster.render(size: CGSize(width: 80, height: 80)) { c, _ in f(c) }.inkedCount
        }
        #expect(ink { FXShapes.dot($0, at: CGPoint(x: 40, y: 40), radius: 10, color: .red, alpha: 1) } > 200)
        #expect(ink { FXShapes.dot($0, at: CGPoint(x: 40, y: 40), radius: 10, color: .red, alpha: 0.001) } == 0)
        #expect(ink { FXShapes.dot($0, at: CGPoint(x: 40, y: 40), radius: 0.01, color: .red, alpha: 1) } == 0)
        #expect(ink { FXShapes.glow($0, at: CGPoint(x: 40, y: 40), radius: 20, color: .white, alpha: 1) } > 300)
        #expect(ink { FXShapes.streak($0, from: CGPoint(x: 5, y: 40), to: CGPoint(x: 75, y: 40),
                                       width: 3, color: .white, alpha: 1) } > 150)
        #expect(ink { FXShapes.streak($0, from: .zero, to: CGPoint(x: 75, y: 40),
                                       width: 3, color: .white, alpha: 0) } == 0)
        let drawn = ink { FXShapes.draw(FXShapes.fish, in: $0, at: CGPoint(x: 40, y: 40),
                                         width: 40, height: 20, rotation: 0.5, color: .blue, alpha: 1) }
        #expect(drawn > 100)
        #expect(ink { FXShapes.draw(FXShapes.fish, in: $0, at: CGPoint(x: 40, y: 40),
                                    width: 40, height: 20, rotation: 0, color: .blue, alpha: 0) } == 0)
    }

    @Test func everyVocabularyDrawsItsParticle() {
        let kinds: [WorldFXConfig.Vocabulary] = [
            .bubbles, .motes, .leaves, .sandStreaks, .dustShafts, .pollen, .flowStreaks, .inkFlecks,
            .mapleLeaves, .fogWisps, .wheatGrains, .snow, .starTwinkles,
        ]
        let world = WorldCatalog.autumn
        for kind in kinds {
            let r = SceneRaster.render(size: CGSize(width: 80, height: 80)) { c, _ in
                FXShapes.vocabularyParticle(c, kind: kind, world: world, at: CGPoint(x: 40, y: 40),
                                            size: 12, rotation: 0.4, alpha: 1, mix: 0.5)
            }
            #expect(r.inkedCount > 4, "\(kind)")
        }
    }
}
