import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Kern
import KernCore

/// Signature set pieces, the ambient particle field and dressing, and the
/// event flourishes — each rendered to pixels and asserted on.
@Suite @MainActor struct SignatureRenderTests {
    private static let progresses: [Double] = [0, 0.25, 0.5, 0.75, 1]

    /// Snapshot with one set piece that is `progress` of the way through.
    private func snap(_ world: World, progress: Double, calm: Bool = false,
                      seed: UInt64 = 0xABCD_1234) -> FXSnapshot {
        let duration = WorldFXConfig.config(for: world.id).signatureDuration
        let now = SceneRaster.t0
        let start = now.addingTimeInterval(-progress * duration)
        return SceneRaster.snapshot(world, at: now, calm: calm) { state in
            if !calm { state.setPieces = [FXSetPiece(start: start, seed: seed)] }
        }
    }

    private func raster(_ s: FXSnapshot, size: CGSize = SceneRaster.phone) -> Raster {
        SceneRaster.render(size: size) { c, sz in
            SignatureRenderer.draw(s, into: c, size: sz)
        }
    }

    @Test func everyWorldsSignatureSweepsFromNothingToSomethingAndBack() {
        for world in WorldCatalog.all {
            let frames = Self.progresses.map { raster(snap(world, progress: $0)) }
            #expect(frames[2].inkedCount > 50, "\(world.id) shows something at mid-flight")
            #expect(frames[0].inkedCount < frames[2].inkedCount, "\(world.id) fades in")
            #expect(frames[4].inkedCount < frames[2].inkedCount, "\(world.id) fades out")
            #expect(Set(frames.map(\.hash)).count >= 3, "\(world.id) actually moves across progress")
            #expect(frames[1].hash != frames[3].hash)
        }
    }

    @Test func signaturesAreDeterministicPerSeedAndVaryBetweenSeeds() {
        for world in WorldCatalog.all {
            let a = raster(snap(world, progress: 0.4))
            let b = raster(snap(world, progress: 0.4))
            #expect(a.hash == b.hash, "\(world.id) is pixel-identical on re-render")
        }
        // Seeded worlds scatter differently per seed.
        for id in [WorldID.desert, .library, .park, .autumn, .halloween, .harvest, .snowfall,
                   .midnight, .winter, .spring, .easter, .summer, .fourthofjuly] {
            let world = WorldCatalog.world(for: id)
            let a = raster(snap(world, progress: 0.5, seed: 1))
            let b = raster(snap(world, progress: 0.5, seed: 0xFFFF_FFFF))
            #expect(a.hash != b.hash, "\(id) respects the piece seed")
        }
    }

    @Test func signaturesFitOtherSizesAndSweepDenseProgress() {
        for world in WorldCatalog.all {
            for size in [SceneRaster.ipad, SceneRaster.small] {
                for p in stride(from: 0.05, through: 0.95, by: 0.15) {
                    let r = raster(snap(world, progress: p), size: size)
                    #expect(r.width == Int(size.width))
                }
            }
        }
    }

    @Test func calmAndExpiredAndEmptyPiecesDrawNothing() {
        for world in WorldCatalog.all {
            // Reduce Motion: skip even if a piece sneaks in.
            let duration = WorldFXConfig.config(for: world.id).signatureDuration
            let calmWithPiece = SceneRaster.snapshot(world, at: SceneRaster.t0, calm: true) {
                $0.setPieces = [FXSetPiece(start: SceneRaster.t0.addingTimeInterval(-duration / 2), seed: 1)]
            }
            #expect(raster(calmWithPiece).inkedCount == 0, "\(world.id) calm")
            #expect(raster(snap(world, progress: 1.5)).inkedCount == 0, "\(world.id) expired")
            let future = SceneRaster.snapshot(world, at: SceneRaster.t0) {
                $0.setPieces = [FXSetPiece(start: SceneRaster.t0.addingTimeInterval(5), seed: 1)]
            }
            #expect(raster(future).inkedCount == 0, "\(world.id) not started")
            #expect(raster(SceneRaster.snapshot(world, at: SceneRaster.t0)).inkedCount == 0)
        }
    }
}

@Suite @MainActor struct AmbientFieldRenderTests {
    private func field(_ s: FXSnapshot, budget: Int = 120, size: CGSize = SceneRaster.phone) -> Raster {
        SceneRaster.render(size: size) { c, sz in
            AmbientFieldRenderer.drawField(s, into: c, size: sz, budget: budget)
        }
    }

    @Test func everyVocabularyPaintsAndIsDeterministic() {
        for world in WorldCatalog.all {
            let s = SceneRaster.snapshot(world, at: SceneRaster.t0)
            let a = field(s), b = field(s)
            #expect(a.inkedCount > 20, "\(world.id) field paints")
            #expect(a.hash == b.hash, "\(world.id) deterministic")
            let later = SceneRaster.snapshot(world, at: SceneRaster.t0.addingTimeInterval(9.7))
            if world.id == .midnight || world.id == .fourthofjuly {
                #expect(field(later).inkedCount > 10)   // stars twinkle in place
            } else {
                #expect(field(later).hash != a.hash, "\(world.id) drifts with time")
            }
        }
    }

    @Test func budgetEnergyAndCalmScaleTheDensity() {
        for world in WorldCatalog.all where world.id != .halloween {
            let rest = SceneRaster.snapshot(world, at: SceneRaster.t0)
            let charged = SceneRaster.snapshot(world, at: SceneRaster.t0) {
                $0.handle(.streakChanged(8), at: SceneRaster.t0.addingTimeInterval(-50))
                $0.handle(.selectionChanged(length: 8), at: SceneRaster.t0.addingTimeInterval(-50))
            }
            let calm = SceneRaster.snapshot(world, at: SceneRaster.t0, calm: true)
            let full = field(rest).inkedCount
            #expect(field(rest, budget: 8).inkedCount < full, "\(world.id) a tight budget thins the field")
            #expect(field(calm).inkedCount < full, "\(world.id) calm halves the field")
            #expect(field(charged).hash != field(rest).hash, "\(world.id) streak energy changes the field")
        }
    }

    @Test func zeroBudgetOrTinyCanvasDrawsNothing() {
        let s = SceneRaster.snapshot(WorldCatalog.ocean, at: SceneRaster.t0)
        #expect(field(s, budget: 0).inkedCount == 0)
        #expect(field(s, size: CGSize(width: 1, height: 1)).inkedCount == 0)
    }

    @Test func fogIsCappedAtTwelveWisps() {
        let s = SceneRaster.snapshot(WorldCatalog.halloween, at: SceneRaster.t0)
        #expect(field(s, budget: 120).hash == field(s, budget: 12).hash)
    }

    @Test func backdropEffectsPaintForOceanLibrarySunset() {
        for id in [WorldID.ocean, .library, .sunset] {
            let world = WorldCatalog.world(for: id)
            let a = SceneRaster.snapshot(world, at: SceneRaster.t0)
            let b = SceneRaster.snapshot(world, at: SceneRaster.t0.addingTimeInterval(5))
            let ra = SceneRaster.render(size: SceneRaster.phone) { c, s in
                AmbientFieldRenderer.drawBackdrop(a, into: c, size: s)
            }
            let rb = SceneRaster.render(size: SceneRaster.phone) { c, s in
                AmbientFieldRenderer.drawBackdrop(b, into: c, size: s)
            }
            #expect(ra.inkedCount > 1_000, "\(id) backdrop is visible")
            if id != .library {   // library's window shafts are static by design
                #expect(ra.hash != rb.hash, "\(id) backdrop animates")
            }
        }
        // Worlds with no backdrop extra draw nothing.
        let plain = SceneRaster.snapshot(WorldCatalog.desert, at: SceneRaster.t0)
        let r = SceneRaster.render(size: SceneRaster.phone) { c, s in
            AmbientFieldRenderer.drawBackdrop(plain, into: c, size: s)
        }
        #expect(r.inkedCount == 0)
    }

    @Test func rareDressingAppearsSomewhereAcrossAClockSweep() {
        let worlds: [WorldID] = [.forest, .summer, .printshop, .halloween, .midnight, .fourthofjuly, .winter, .spring]
        for id in worlds {
            let world = WorldCatalog.world(for: id)
            var peak = 0
            var hashes = Set<UInt64>()
            for i in 0..<60 {
                let s = SceneRaster.snapshot(world, at: SceneRaster.t0.addingTimeInterval(Double(i) * 1.37))
                let r = SceneRaster.render(size: SceneRaster.phone) { c, sz in
                    AmbientFieldRenderer.drawDressing(s, into: c, size: sz)
                }
                peak = max(peak, r.inkedCount)
                hashes.insert(r.hash)
            }
            #expect(peak > 0, "\(id) dressing shows up at least once in 80 s")
            #expect(hashes.count > 2, "\(id) dressing changes over time")
        }
    }

    @Test func calmSuppressesRhythmicDressingButNotFireflies() {
        for id in [WorldID.printshop, .halloween, .midnight, .winter, .spring] {
            let world = WorldCatalog.world(for: id)
            for i in 0..<20 {
                let s = SceneRaster.snapshot(world, at: SceneRaster.t0.addingTimeInterval(Double(i) * 2.9), calm: true)
                let r = SceneRaster.render(size: SceneRaster.phone) { c, sz in
                    AmbientFieldRenderer.drawDressing(s, into: c, size: sz)
                }
                #expect(r.inkedCount == 0, "\(id) calm @\(i)")
            }
        }
    }

    @Test func noDressingWorldsAreEmpty() {
        let s = SceneRaster.snapshot(WorldCatalog.desert, at: SceneRaster.t0)
        let r = SceneRaster.render(size: SceneRaster.phone) { c, sz in
            AmbientFieldRenderer.drawDressing(s, into: c, size: sz)
        }
        #expect(r.inkedCount == 0)
    }
}

@Suite @MainActor struct FlourishRenderTests {
    private func pulses(_ s: FXSnapshot) -> Raster {
        SceneRaster.render(size: SceneRaster.phone) { c, sz in FlourishRenderer.drawPulses(s, into: c, size: sz) }
    }
    private func bursts(_ s: FXSnapshot) -> Raster {
        SceneRaster.render(size: SceneRaster.phone) { c, sz in FlourishRenderer.drawBursts(s, into: c, size: sz) }
    }

    @Test func wordFoundPulseRingExpandsAndFades() {
        let world = WorldCatalog.ocean
        func at(_ dt: Double) -> FXSnapshot {
            SceneRaster.snapshot(world, at: SceneRaster.t0) {
                $0.handle(.wordFound(word: "reef", points: 20, resonance: nil), at: SceneRaster.t0.addingTimeInterval(-dt))
            }
        }
        let early = pulses(at(0.2)), mid = pulses(at(0.7)), late = pulses(at(1.3))
        #expect(early.inkedCount > 100 && mid.inkedCount > 100)
        #expect(early.hash != mid.hash && mid.hash != late.hash)
        #expect(pulses(at(2.0)).inkedCount == 0, "past FXPulse.duration nothing remains")
        #expect(pulses(at(0.7)).hash == mid.hash)
    }

    @Test func calmPulsesAreASoftStationaryGlow() {
        let world = WorldCatalog.library
        func at(_ dt: Double) -> FXSnapshot {
            SceneRaster.snapshot(world, at: SceneRaster.t0, calm: true) {
                $0.handle(.wordFound(word: "ink", points: 5, resonance: .rare), at: SceneRaster.t0.addingTimeInterval(-dt))
            }
        }
        #expect(pulses(at(1.0)).inkedCount > 1_000)
        #expect(pulses(at(1.0)).hash != pulses(at(0.5)).hash)
        #expect(pulses(at(2.5)).inkedCount == 0, "past FXPulse.gentleDuration")
    }

    @Test func burstsComeInSparkAndVocabularyFlavorsForEveryWorld() {
        for world in WorldCatalog.all {
            let snapCommon = SceneRaster.snapshot(world, at: SceneRaster.t0) {
                $0.handle(.wordFound(word: "tree", points: 8, resonance: .common),
                          at: SceneRaster.t0.addingTimeInterval(-0.6))
            }
            #expect(snapCommon.bursts.count == 2)
            let r = bursts(snapCommon)
            #expect(r.inkedCount > 30, "\(world.id) bursts paint")
            #expect(r.hash == bursts(snapCommon).hash)
            // Each burst expires after FXBurst.duration.
            let gone = SceneRaster.snapshot(world, at: SceneRaster.t0) {
                $0.handle(.wordFound(word: "tree", points: 8, resonance: .common),
                          at: SceneRaster.t0.addingTimeInterval(-1.6))
            }
            #expect(bursts(gone).inkedCount == 0)
        }
    }

    @Test func burstLoadCountsOnlyLiveBursts() {
        let world = WorldCatalog.park
        let s = SceneRaster.snapshot(world, at: SceneRaster.t0) {
            $0.handle(.puzzleComplete(score: 1100), at: SceneRaster.t0)
        }
        // Completion staggers volleys 0.28 s apart.
        let start = SceneRaster.t0
        let total = s.bursts.reduce(0) { $0 + $1.count }
        #expect(FlourishRenderer.burstLoad(s.bursts, at: start.addingTimeInterval(-10)) == 0)
        #expect(FlourishRenderer.burstLoad(s.bursts, at: start) > 0)
        #expect(FlourishRenderer.burstLoad(s.bursts, at: start) <= total)
        #expect(FlourishRenderer.burstLoad(s.bursts, at: start.addingTimeInterval(30)) == 0)
    }

    @Test func celebrationWashFollowsItsEnvelope() {
        let world = WorldCatalog.sunset
        func wash(_ dt: Double) -> Raster {
            let s = SceneRaster.snapshot(world, at: SceneRaster.t0) {
                $0.handle(.puzzleComplete(score: 1000), at: SceneRaster.t0.addingTimeInterval(-dt))
            }
            return SceneRaster.render(size: SceneRaster.phone) { c, sz in
                FlourishRenderer.drawCelebration(s, into: c, size: sz)
            }
        }
        #expect(wash(0.6).inkedCount > 10_000)
        #expect(wash(0.6).hash != wash(3.0).hash)
        #expect(wash(5.5).inkedCount == 0, "after the wash ends nothing is drawn")
        #expect(SceneRaster.render(size: SceneRaster.phone) { c, sz in
            FlourishRenderer.drawCelebration(SceneRaster.snapshot(world, at: SceneRaster.t0), into: c, size: sz)
        }.inkedCount == 0)
    }
}
