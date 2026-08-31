import Foundation
import KernCore
import SwiftUI

/// Builds each world's scenery: 3–5 depth planes of seeded, parametric
/// silhouette geometry plus one focal landmark and a light treatment.
/// Everything derives from the world palette — band shades interpolate the
/// background colors toward `tileInk`, foreground darkest (snow inverts,
/// mixing toward `tileFace`). Composition keeps detail in the top third
/// and bottom quarter so the board's center stays calm.
enum SceneryBuilders {
    static func build(world: World, size: CGSize) -> WorldScenery {
        switch world.id {
        case .ocean: ocean(world, size)
        case .sunset: sunset(world, size)
        case .forest: forest(world, size)
        case .desert: desert(world, size)
        case .library: library(world, size)
        case .park: park(world, size)
        case .river: river(world, size)
        case .printshop: printshop(world, size)
        case .autumn: autumn(world, size)
        case .halloween: halloween(world, size)
        case .harvest: harvest(world, size)
        case .snowfall: snowfall(world, size)
        case .midnight: midnight(world, size)
        case .winter: winter(world, size)
        case .spring: spring(world, size)
        case .easter: easter(world, size)
        case .summer: summer(world, size)
        case .fourthofjuly: fourthOfJuly(world, size)
        }
    }

    // MARK: - Shared helpers

    /// Depth 0 = farthest (lightest), 1 = nearest (darkest, toward ink).
    private static func shade(_ world: World, _ depth: Double) -> Color {
        world.backgroundBottom.mix(with: world.tileInk, by: 0.30 + 0.50 * FXMath.clamp01(depth))
    }

    /// A smooth seeded ridge spanning the width (with overdraw margins so
    /// parallax never reveals an edge), closed down to the bottom.
    private static func ridgePath(seed: UInt64, width: Double, height: Double,
                                  baseY: Double, amplitude: Double, bumps: Int) -> Path {
        let x0 = -80.0
        let x1 = width + 80
        var points: [CGPoint] = []
        for i in 0...bumps {
            let tr = FXTraits(index: i, seed: seed)
            points.append(CGPoint(x: FXMath.lerp(x0, x1, Double(i) / Double(bumps)),
                                  y: baseY - amplitude * tr.a))
        }
        var path = Path()
        path.move(to: CGPoint(x: x0, y: height + 80))
        path.addLine(to: points[0])
        for i in 1..<points.count {
            let mid = CGPoint(x: (points[i - 1].x + points[i].x) / 2,
                              y: (points[i - 1].y + points[i].y) / 2)
            path.addQuadCurve(to: mid, control: points[i - 1])
        }
        path.addLine(to: points[points.count - 1])
        path.addLine(to: CGPoint(x: x1, y: height + 80))
        path.closeSubpath()
        return path
    }

    private static func pine(into path: inout Path, base: CGPoint, height: Double, width: Double) {
        path.addRect(CGRect(x: base.x - width * 0.055, y: base.y - height * 0.16,
                            width: width * 0.11, height: height * 0.17))
        for tier in 0..<3 {
            let ft = Double(tier)
            let halfWidth = width * 0.5 * (1 - 0.24 * ft)
            let tierBase = base.y - height * (0.12 + 0.26 * ft)
            path.move(to: CGPoint(x: base.x, y: base.y - height * (0.52 + 0.24 * ft)))
            path.addLine(to: CGPoint(x: base.x + halfWidth, y: tierBase))
            path.addLine(to: CGPoint(x: base.x - halfWidth, y: tierBase))
            path.closeSubpath()
        }
    }

    private static func canopyBlob(into path: inout Path, center: CGPoint, radius: Double) {
        path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius * 0.85,
                                   width: radius * 2, height: radius * 1.7))
        path.addEllipse(in: CGRect(x: center.x - radius * 1.5, y: center.y - radius * 0.4,
                                   width: radius * 1.2, height: radius))
        path.addEllipse(in: CGRect(x: center.x + radius * 0.3, y: center.y - radius * 0.45,
                                   width: radius * 1.25, height: radius * 1.05))
    }

    private static func cactus(into path: inout Path, base: CGPoint, height: Double) {
        let bodyWidth = height * 0.26
        let armWidth = bodyWidth * 0.72
        path.addRoundedRect(in: CGRect(x: base.x - bodyWidth / 2, y: base.y - height,
                                       width: bodyWidth, height: height),
                            cornerSize: CGSize(width: bodyWidth / 2, height: bodyWidth / 2))
        path.addRoundedRect(in: CGRect(x: base.x - bodyWidth / 2 - armWidth * 1.5,
                                       y: base.y - height * 0.66,
                                       width: armWidth, height: height * 0.30),
                            cornerSize: CGSize(width: armWidth / 2, height: armWidth / 2))
        path.addRect(CGRect(x: base.x - bodyWidth / 2 - armWidth * 1.1,
                            y: base.y - height * 0.44, width: armWidth * 1.2, height: armWidth * 0.8))
        path.addRoundedRect(in: CGRect(x: base.x + bodyWidth / 2 + armWidth * 0.5,
                                       y: base.y - height * 0.56,
                                       width: armWidth, height: height * 0.24),
                            cornerSize: CGSize(width: armWidth / 2, height: armWidth / 2))
        path.addRect(CGRect(x: base.x + bodyWidth / 2 - armWidth * 0.2,
                            y: base.y - height * 0.38, width: armWidth * 1.0, height: armWidth * 0.8))
    }

    private static func lightBeam(into path: inout Path, apexX: Double,
                                  baseX0: Double, baseX1: Double, baseY: Double) {
        path.move(to: CGPoint(x: apexX - 6, y: -20))
        path.addLine(to: CGPoint(x: apexX + 6, y: -20))
        path.addLine(to: CGPoint(x: baseX1, y: baseY))
        path.addLine(to: CGPoint(x: baseX0, y: baseY))
        path.closeSubpath()
    }

    private static func discPath(center: CGPoint, radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                               width: radius * 2, height: radius * 2))
    }

    // MARK: - Ocean: underwater — seafloor dunes, rock outcrop, kelp (dynamic)

    private static func ocean(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        var s = WorldScenery()
        s.far.append(.init(path: ridgePath(seed: 0x0CEA_0001, width: w, height: h,
                                           baseY: 0.885 * h, amplitude: 0.018 * h, bumps: 7),
                           color: shade(world, 0.35), alpha: 0.7, parallax: 3, phase: 0.4))
        var dune = ridgePath(seed: 0x0CEA_0002, width: w, height: h,
                             baseY: 0.945 * h, amplitude: 0.028 * h, bumps: 6)
        // Rock outcrop where the tall kelp stand roots (the focal anchor).
        dune.addEllipse(in: CGRect(x: 0.115 * w, y: 0.912 * h, width: 0.105 * w, height: 0.055 * h))
        dune.addEllipse(in: CGRect(x: 0.095 * w, y: 0.932 * h, width: 0.075 * w, height: 0.042 * h))
        s.near.append(.init(path: dune, color: shade(world, 0.85), alpha: 0.92, parallax: 6, phase: 2.1))
        return s
    }

    // MARK: - Sunset: sun on the horizon, cloud slivers, three ridges

    private static func sunset(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        let sun = CGPoint(x: 0.32 * w, y: 0.695 * h)
        s.farGlows.append(.init(center: sun, radius: 0.30 * m, color: world.accent,
                                alpha: 0.18, pulse: 0.15, rate: 0.35))
        s.far.append(.init(path: discPath(center: sun, radius: 0.052 * h),
                           color: world.accent.mix(with: world.tileFace, by: 0.45), alpha: 0.55))
        for i in 0..<3 {
            let tr = FXTraits(index: i, seed: 0x5C10_00D5)
            var cloud = Path()
            let cw = (0.26 + 0.18 * tr.b) * w
            let ch = 7.0 + 5.0 * tr.e
            cloud.addRoundedRect(in: CGRect(x: (0.06 + 0.55 * tr.a) * w,
                                            y: (0.10 + 0.07 * Double(i)) * h,
                                            width: cw, height: ch),
                                 cornerSize: CGSize(width: ch / 2, height: ch / 2))
            s.far.append(.init(path: cloud, color: world.accent.mix(with: world.tileFace, by: 0.32),
                               alpha: 0.15, parallax: 7 + 3 * Double(i), phase: tr.d * 6.28))
        }
        s.mid.append(.init(path: ridgePath(seed: 0x5C1_0001, width: w, height: h,
                                           baseY: 0.745 * h, amplitude: 0.045 * h, bumps: 6),
                           color: shade(world, 0.30), alpha: 0.75, parallax: 2.5, phase: 0.9))
        s.mid.append(.init(path: ridgePath(seed: 0x5C1_0002, width: w, height: h,
                                           baseY: 0.80 * h, amplitude: 0.040 * h, bumps: 5),
                           color: shade(world, 0.55), alpha: 0.85, parallax: 4, phase: 1.8))
        s.near.append(.init(path: ridgePath(seed: 0x5C1_0003, width: w, height: h,
                                            baseY: 0.875 * h, amplitude: 0.032 * h, bumps: 5),
                            color: shade(world, 0.90), alpha: 0.95, parallax: 6.5, phase: 3.0))
        return s
    }

    // MARK: - Forest: treeline, framing pines, light beams, corner canopies

    private static func forest(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        var s = WorldScenery()
        s.far.append(.init(path: ridgePath(seed: 0xF02E_0001, width: w, height: h,
                                           baseY: 0.70 * h, amplitude: 0.045 * h, bumps: 16),
                           color: shade(world, 0.30), alpha: 0.7, parallax: 2.5, phase: 0.7))
        var beams = Path()
        lightBeam(into: &beams, apexX: 0.26 * w, baseX0: 0.30 * w, baseX1: 0.44 * w, baseY: 0.93 * h)
        lightBeam(into: &beams, apexX: 0.60 * w, baseX0: 0.52 * w, baseX1: 0.68 * w, baseY: 0.93 * h)
        s.far.append(.init(path: beams, color: world.accent.mix(with: world.tileFace, by: 0.55), alpha: 0.05))
        var pines = Path()
        let stands: [(x: Double, height: Double)] = [
            (0.035, 0.30), (0.095, 0.36), (0.165, 0.28), (0.13, 0.44),   // 0.13 = the grand pine
            (0.84, 0.34), (0.905, 0.27), (0.965, 0.38),
        ]
        for stand in stands {
            pine(into: &pines, base: CGPoint(x: stand.x * w, y: 0.925 * h),
                 height: stand.height * h, width: stand.height * h * 0.42)
        }
        s.mid.append(.init(path: pines, color: shade(world, 0.62), alpha: 0.88, parallax: 4, phase: 1.3))
        var near = ridgePath(seed: 0xF02E_0002, width: w, height: h,
                             baseY: 0.925 * h, amplitude: 0.012 * h, bumps: 8)
        near.addRect(CGRect(x: -8, y: 0.20 * h, width: 0.030 * w + 8, height: 0.74 * h))
        near.addRect(CGRect(x: 0.972 * w, y: 0.26 * h, width: 0.030 * w + 8, height: 0.68 * h))
        near.addEllipse(in: CGRect(x: -0.11 * w, y: -0.07 * h, width: 0.31 * w, height: 0.29 * h))
        near.addEllipse(in: CGRect(x: 0.81 * w, y: -0.09 * h, width: 0.32 * w, height: 0.30 * h))
        s.near.append(.init(path: near, color: shade(world, 1.0), alpha: 0.92, parallax: 6, phase: 2.8))
        return s
    }

    // MARK: - Desert: high sun, long dune ridges, saguaros, shimmer (dynamic)

    private static func desert(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        let sun = CGPoint(x: 0.74 * w, y: 0.15 * h)
        s.farGlows.append(.init(center: sun, radius: 0.16 * m,
                                color: world.tileFace.mix(with: world.accent, by: 0.4),
                                alpha: 0.25, pulse: 0.08, rate: 0.3))
        s.far.append(.init(path: discPath(center: sun, radius: 0.030 * h),
                           color: world.tileFace.mix(with: world.accent, by: 0.25), alpha: 0.65))
        s.far.append(.init(path: ridgePath(seed: 0xDE5E_0001, width: w, height: h,
                                           baseY: 0.76 * h, amplitude: 0.035 * h, bumps: 4),
                           color: shade(world, 0.30), alpha: 0.75, parallax: 2.5, phase: 0.6))
        s.mid.append(.init(path: ridgePath(seed: 0xDE5E_0002, width: w, height: h,
                                           baseY: 0.825 * h, amplitude: 0.030 * h, bumps: 3),
                           color: shade(world, 0.55), alpha: 0.85, parallax: 4, phase: 1.6))
        var nearRidge = ridgePath(seed: 0xDE5E_0003, width: w, height: h,
                                  baseY: 0.90 * h, amplitude: 0.026 * h, bumps: 3)
        cactus(into: &nearRidge, base: CGPoint(x: 0.20 * w, y: 0.895 * h), height: 0.072 * h)
        cactus(into: &nearRidge, base: CGPoint(x: 0.68 * w, y: 0.885 * h), height: 0.105 * h)  // landmark
        cactus(into: &nearRidge, base: CGPoint(x: 0.86 * w, y: 0.90 * h), height: 0.058 * h)
        s.near.append(.init(path: nearRidge, color: shade(world, 0.90), alpha: 0.95, parallax: 6, phase: 2.7))
        return s
    }

    // MARK: - Library: flanking shelves, corner window beam, desk lamp pool

    private static func library(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        var beam = Path()
        beam.move(to: CGPoint(x: -20, y: -20))
        beam.addLine(to: CGPoint(x: 0.30 * w, y: -20))
        beam.addLine(to: CGPoint(x: 0.52 * w, y: 0.55 * h))
        beam.addLine(to: CGPoint(x: 0.14 * w, y: 0.60 * h))
        beam.closeSubpath()
        s.far.append(.init(path: beam, color: world.accent.mix(with: world.tileFace, by: 0.6), alpha: 0.05))

        var panels = Path()
        panels.addRect(CGRect(x: -20, y: -20, width: 0.155 * w + 20, height: h + 40))
        panels.addRect(CGRect(x: 0.845 * w, y: -20, width: 0.155 * w + 20, height: h + 40))
        s.mid.append(.init(path: panels, color: shade(world, 0.75), alpha: 0.88))
        var lips = Path()
        var spines = Path()
        for side in 0..<2 {
            let xStart = side == 0 ? -10.0 : 0.850 * w
            let xEnd = side == 0 ? 0.150 * w : w + 10
            for row in 0..<6 {
                let shelfY = (0.12 + 0.15 * Double(row)) * h
                lips.addRect(CGRect(x: xStart, y: shelfY, width: xEnd - xStart, height: 3.5))
                var cursor = xStart + 4
                var index = side * 700 + row * 97
                while cursor < xEnd - 8 {
                    let tr = FXTraits(index: index, seed: 0x11B2_A21)
                    let spineWidth = 4.5 + 4 * tr.a
                    let spineHeight = 15 + 13 * tr.b
                    let lean = tr.f > 0.86 ? (tr.d - 0.5) * 6 : 0
                    spines.move(to: CGPoint(x: cursor, y: shelfY))
                    spines.addLine(to: CGPoint(x: cursor + lean, y: shelfY - spineHeight))
                    spines.addLine(to: CGPoint(x: cursor + lean + spineWidth, y: shelfY - spineHeight))
                    spines.addLine(to: CGPoint(x: cursor + spineWidth, y: shelfY))
                    spines.closeSubpath()
                    cursor += spineWidth + 1.5 + 1.5 * tr.c
                    index += 1
                }
            }
        }
        s.mid.append(.init(path: lips, color: world.accent.mix(with: world.tileInk, by: 0.45), alpha: 0.5))
        s.mid.append(.init(path: spines, color: world.backgroundMid.mix(with: world.accent, by: 0.30), alpha: 0.55))

        var floor = Path()
        floor.addRect(CGRect(x: -20, y: 0.905 * h, width: w + 40, height: 0.095 * h + 20))
        s.near.append(.init(path: floor, color: shade(world, 0.95), alpha: 0.9))
        var lamp = Path()
        let lampX = 0.30 * w
        let deskY = 0.905 * h
        lamp.addEllipse(in: CGRect(x: lampX - 15, y: deskY - 4, width: 30, height: 7))
        lamp.addRect(CGRect(x: lampX - 1.5, y: deskY - 0.052 * h, width: 3, height: 0.052 * h))
        lamp.move(to: CGPoint(x: lampX - 16, y: deskY - 0.048 * h))
        lamp.addLine(to: CGPoint(x: lampX + 16, y: deskY - 0.048 * h))
        lamp.addLine(to: CGPoint(x: lampX + 9, y: deskY - 0.072 * h))
        lamp.addLine(to: CGPoint(x: lampX - 9, y: deskY - 0.072 * h))
        lamp.closeSubpath()
        s.near.append(.init(path: lamp, color: shade(world, 1.0), alpha: 0.92))
        s.nearGlows.append(.init(center: CGPoint(x: lampX, y: deskY - 0.03 * h), radius: 0.11 * m,
                                 color: world.accent.mix(with: world.tileFace, by: 0.4),
                                 alpha: 0.16, pulse: 0.06, rate: 0.8))
        return s
    }

    // MARK: - Park: corner canopy, lawn hills, gazebo, lamps along the path

    private static func park(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        var canopy = Path()
        canopy.addEllipse(in: CGRect(x: 0.74 * w, y: -0.10 * h, width: 0.34 * w, height: 0.30 * h))
        canopy.addEllipse(in: CGRect(x: 0.86 * w, y: 0.04 * h, width: 0.26 * w, height: 0.24 * h))
        canopy.addEllipse(in: CGRect(x: 0.68 * w, y: 0.01 * h, width: 0.22 * w, height: 0.18 * h))
        FXShapes.thinLimb(into: &canopy, from: CGPoint(x: w + 10, y: 0.30 * h),
                          to: CGPoint(x: 0.84 * w, y: 0.13 * h), width: 8)
        s.far.append(.init(path: canopy, color: world.backgroundTop.mix(with: world.tileInk, by: 0.25),
                           alpha: 0.82, parallax: 3, phase: 0.8))

        s.mid.append(.init(path: ridgePath(seed: 0x9A2C_0001, width: w, height: h,
                                           baseY: 0.80 * h, amplitude: 0.035 * h, bumps: 4),
                           color: shade(world, 0.35), alpha: 0.75, parallax: 3, phase: 1.7))
        var gazebo = Path()
        let gzBase = CGPoint(x: 0.26 * w, y: 0.795 * h)
        let gzHeight = 0.085 * h
        let gzHalf = gzHeight * 0.62
        gazebo.addRect(CGRect(x: gzBase.x - gzHalf, y: gzBase.y - gzHeight * 0.06,
                              width: gzHalf * 2, height: gzHeight * 0.06))
        for t in [-1.0, -0.36, 0.36, 1.0] {
            gazebo.addRect(CGRect(x: gzBase.x + t * (gzHalf - 3) - 1.5,
                                  y: gzBase.y - gzHeight * 0.52, width: 3, height: gzHeight * 0.46))
        }
        gazebo.addRect(CGRect(x: gzBase.x - gzHalf, y: gzBase.y - gzHeight * 0.30,
                              width: gzHalf * 2, height: 2.5))
        gazebo.move(to: CGPoint(x: gzBase.x - gzHalf * 1.15, y: gzBase.y - gzHeight * 0.52))
        gazebo.addLine(to: CGPoint(x: gzBase.x + gzHalf * 1.15, y: gzBase.y - gzHeight * 0.52))
        gazebo.addQuadCurve(to: CGPoint(x: gzBase.x, y: gzBase.y - gzHeight),
                            control: CGPoint(x: gzBase.x + gzHalf * 0.55, y: gzBase.y - gzHeight * 0.95))
        gazebo.addQuadCurve(to: CGPoint(x: gzBase.x - gzHalf * 1.15, y: gzBase.y - gzHeight * 0.52),
                            control: CGPoint(x: gzBase.x - gzHalf * 0.55, y: gzBase.y - gzHeight * 0.95))
        gazebo.closeSubpath()
        gazebo.addEllipse(in: CGRect(x: gzBase.x - 2, y: gzBase.y - gzHeight - 4, width: 4, height: 4))
        s.mid.append(.init(path: gazebo, color: shade(world, 0.80), alpha: 0.9, parallax: 3, phase: 1.7))

        s.near.append(.init(path: ridgePath(seed: 0x9A2C_0002, width: w, height: h,
                                            baseY: 0.885 * h, amplitude: 0.030 * h, bumps: 4),
                            color: shade(world, 0.80), alpha: 0.9, parallax: 5.5, phase: 2.6))
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: 0.02 * w, y: 0.97 * h))
        ribbon.addQuadCurve(to: CGPoint(x: 0.74 * w, y: 0.872 * h),
                            control: CGPoint(x: 0.36 * w, y: 0.895 * h))
        ribbon.addLine(to: CGPoint(x: 0.78 * w, y: 0.884 * h))
        ribbon.addQuadCurve(to: CGPoint(x: 0.06 * w, y: h + 10),
                            control: CGPoint(x: 0.38 * w, y: 0.915 * h))
        ribbon.closeSubpath()
        s.near.append(.init(path: ribbon, color: world.backgroundBottom.mix(with: world.tileFace, by: 0.18),
                            alpha: 0.35, parallax: 5.5, phase: 2.6))
        var posts = Path()
        let lampSpots: [(x: Double, y: Double)] = [(0.14, 0.932), (0.32, 0.912), (0.50, 0.895), (0.68, 0.878)]
        for spot in lampSpots {
            posts.addRect(CGRect(x: spot.x * w - 1.2, y: (spot.y - 0.034) * h, width: 2.4, height: 0.034 * h))
        }
        s.near.append(.init(path: posts, color: shade(world, 1.0), alpha: 0.9, parallax: 5.5, phase: 2.6))
        for (i, spot) in lampSpots.enumerated() {
            s.nearGlows.append(.init(center: CGPoint(x: spot.x * w, y: (spot.y - 0.036) * h),
                                     radius: 0.020 * m, color: world.accent, alpha: 0.28,
                                     pulse: 0.12, rate: 1.1, phase: Double(i) * 1.7))
        }
        return s
    }

    // MARK: - River: banks, winding water, reeds, stepping stones

    private static func river(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        var s = WorldScenery()
        s.far.append(.init(path: ridgePath(seed: 0x21E2_0001, width: w, height: h,
                                           baseY: 0.735 * h, amplitude: 0.022 * h, bumps: 6),
                           color: shade(world, 0.35), alpha: 0.75, parallax: 2.5, phase: 0.5))
        s.mid.append(.init(path: ridgePath(seed: 0x21E2_0002, width: w, height: h,
                                           baseY: 0.765 * h, amplitude: 0.012 * h, bumps: 5),
                           color: shade(world, 0.60), alpha: 0.85))
        // The winding water ribbon, widening toward the viewer.
        let samples = 9
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        for i in 0...samples {
            let t = Double(i) / Double(samples)
            let y = FXMath.lerp(0.758 * h, h + 24, t)
            let cx = 0.55 * w + 0.16 * w * sin(t * 3.4 + 0.6) * (0.3 + 0.7 * t)
            let halfWidth = FXMath.lerp(0.035 * w, 0.30 * w, pow(t, 1.25))
            left.append(CGPoint(x: cx - halfWidth, y: y))
            right.append(CGPoint(x: cx + halfWidth, y: y))
        }
        var water = Path()
        water.move(to: left[0])
        for i in 1..<left.count {
            let mid = CGPoint(x: (left[i - 1].x + left[i].x) / 2, y: (left[i - 1].y + left[i].y) / 2)
            water.addQuadCurve(to: mid, control: left[i - 1])
        }
        water.addLine(to: left[left.count - 1])
        water.addLine(to: right[right.count - 1])
        for i in stride(from: right.count - 2, through: 0, by: -1) {
            let mid = CGPoint(x: (right[i + 1].x + right[i].x) / 2, y: (right[i + 1].y + right[i].y) / 2)
            water.addQuadCurve(to: mid, control: right[i + 1])
        }
        water.addLine(to: right[0])
        water.closeSubpath()
        s.mid.append(.init(path: water, color: world.backgroundBottom.mix(with: world.tileFace, by: 0.22),
                           alpha: 0.75))
        var stones = Path()
        for i in 0..<5 {
            let tr = FXTraits(index: i, seed: 0x21E2_0003)
            let x = (0.40 + Double(i) * 0.052) * w
            let y = (0.878 + 0.014 * sin(Double(i) * 1.9)) * h
            stones.addEllipse(in: CGRect(x: x, y: y, width: 9 + 5 * tr.a, height: 5.5 + 2.5 * tr.b))
        }
        s.near.append(.init(path: stones, color: shade(world, 0.90), alpha: 0.92))
        var reeds = Path()
        let clusters: [(x: Double, y: Double, lean: Double)] = [
            (0.16, 0.862, -0.15), (0.79, 0.900, 0.2), (0.30, 0.968, -0.1),
        ]
        for (c, cluster) in clusters.enumerated() {
            for blade in 0..<6 {
                let tr = FXTraits(index: c * 31 + blade, seed: 0x2EED_2EED)
                let base = CGPoint(x: (cluster.x + (tr.a - 0.5) * 0.05) * w, y: cluster.y * h)
                let angle = -Double.pi / 2 + cluster.lean + (tr.b - 0.5) * 0.5
                let length = (0.035 + 0.030 * tr.c) * h
                let joint = CGPoint(x: base.x + cos(angle) * length, y: base.y + sin(angle) * length)
                FXShapes.thinLimb(into: &reeds, from: base, to: joint, width: 2.4)
                let tip = CGPoint(x: joint.x + cos(angle + cluster.lean * 1.6) * length * 0.7,
                                  y: joint.y + sin(angle + cluster.lean * 1.6) * length * 0.7)
                FXShapes.thinLimb(into: &reeds, from: joint, to: tip, width: 1.3)
            }
        }
        s.near.append(.init(path: reeds, color: shade(world, 0.95), alpha: 0.9, parallax: 4, phase: 2.6))
        return s
    }

    // MARK: - Print Shop: type-case wall, letterpress, hanging cage lamp

    private static func printshop(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        var wall = Path()
        wall.addRect(CGRect(x: 0.70 * w, y: 0.14 * h, width: 0.32 * w + 20, height: 0.44 * h))
        s.far.append(.init(path: wall, color: shade(world, 0.45), alpha: 0.75))
        var drawers = Path()
        for row in 0..<7 {
            for col in 0..<4 {
                drawers.addRect(CGRect(x: (0.715 + Double(col) * 0.0725) * w,
                                       y: (0.155 + Double(row) * 0.058) * h,
                                       width: 0.060 * w, height: 0.040 * h))
            }
        }
        s.far.append(.init(path: drawers, color: world.backgroundMid.mix(with: world.tileFace, by: 0.14),
                           alpha: 0.4))
        var cone = Path()
        cone.move(to: CGPoint(x: 0.396 * w, y: 0.17 * h))
        cone.addLine(to: CGPoint(x: 0.404 * w, y: 0.17 * h))
        cone.addLine(to: CGPoint(x: 0.50 * w, y: 0.60 * h))
        cone.addLine(to: CGPoint(x: 0.30 * w, y: 0.60 * h))
        cone.closeSubpath()
        s.far.append(.init(path: cone, color: world.tileFace.mix(with: world.accent, by: 0.15), alpha: 0.045))

        let wheelCenter = CGPoint(x: 0.115 * w, y: 0.665 * h)
        let wheelRadius = 0.085 * h
        var press = Path()
        press.addRect(CGRect(x: 0.03 * w, y: 0.845 * h, width: 0.27 * w, height: 0.06 * h))
        press.addRect(CGRect(x: 0.185 * w, y: 0.55 * h, width: 0.030 * w, height: 0.30 * h))
        press.addRect(CGRect(x: 0.145 * w, y: 0.545 * h, width: 0.11 * w, height: 0.022 * h))
        FXShapes.thinLimb(into: &press, from: CGPoint(x: wheelCenter.x, y: 0.578 * h),
                          to: CGPoint(x: 0.26 * w, y: 0.62 * h), width: 0.014 * h)
        FXShapes.thinLimb(into: &press, from: CGPoint(x: 0.07 * w, y: 0.84 * h),
                          to: CGPoint(x: 0.16 * w, y: 0.80 * h), width: 0.010 * h)
        press.addRect(CGRect(x: 0.225 * w, y: 0.62 * h, width: 0.055 * w, height: 0.10 * h))
        s.mid.append(.init(path: press, color: shade(world, 1.0), alpha: 0.92))
        var wheel = Path()
        wheel.addEllipse(in: CGRect(x: wheelCenter.x - wheelRadius, y: wheelCenter.y - wheelRadius,
                                    width: wheelRadius * 2, height: wheelRadius * 2))
        wheel.addEllipse(in: CGRect(x: wheelCenter.x - wheelRadius * 0.65,
                                    y: wheelCenter.y - wheelRadius * 0.65,
                                    width: wheelRadius * 1.3, height: wheelRadius * 1.3))
        s.mid.append(.init(path: wheel, color: shade(world, 1.0), alpha: 0.92, eoFill: true))
        var wheelDetail = Path()
        wheelDetail.addEllipse(in: CGRect(x: wheelCenter.x - wheelRadius * 0.16,
                                          y: wheelCenter.y - wheelRadius * 0.16,
                                          width: wheelRadius * 0.32, height: wheelRadius * 0.32))
        for spoke in 0..<4 {
            let angle = 0.4 + Double(spoke) * .pi / 2
            FXShapes.thinLimb(into: &wheelDetail,
                              from: wheelCenter,
                              to: CGPoint(x: wheelCenter.x + cos(angle) * wheelRadius * 0.62,
                                          y: wheelCenter.y + sin(angle) * wheelRadius * 0.62),
                              width: wheelRadius * 0.11)
        }
        s.mid.append(.init(path: wheelDetail, color: shade(world, 1.0), alpha: 0.92))
        var lamp = Path()
        lamp.addRect(CGRect(x: 0.399 * w, y: -20, width: 2, height: 0.135 * h + 20))
        lamp.move(to: CGPoint(x: 0.386 * w, y: 0.135 * h))
        lamp.addLine(to: CGPoint(x: 0.414 * w, y: 0.135 * h))
        lamp.addLine(to: CGPoint(x: 0.407 * w, y: 0.165 * h))
        lamp.addLine(to: CGPoint(x: 0.393 * w, y: 0.165 * h))
        lamp.closeSubpath()
        s.mid.append(.init(path: lamp, color: shade(world, 1.0), alpha: 0.9))
        var floor = Path()
        floor.addRect(CGRect(x: -20, y: 0.905 * h, width: w + 40, height: 0.095 * h + 20))
        s.near.append(.init(path: floor, color: shade(world, 0.95), alpha: 0.9))
        s.nearGlows.append(.init(center: CGPoint(x: 0.40 * w, y: 0.175 * h), radius: 0.055 * m,
                                 color: world.tileFace.mix(with: world.accent, by: 0.2),
                                 alpha: 0.30, pulse: 0.04, rate: 0.9))
        return s
    }

    // MARK: - Autumn: orchard hills, landmark maple, rail fence, leaf piles

    private static func autumn(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        var s = WorldScenery()
        s.far.append(.init(path: ridgePath(seed: 0xA070_0001, width: w, height: h,
                                           baseY: 0.78 * h, amplitude: 0.035 * h, bumps: 4),
                           color: shade(world, 0.30), alpha: 0.72, parallax: 2.5, phase: 0.6))
        var farTrees = Path()
        for (i, x) in [0.18, 0.46, 0.74].enumerated() {
            let tr = FXTraits(index: i, seed: 0xA070_0002)
            let radius = (0.028 + 0.010 * tr.a) * h
            canopyBlob(into: &farTrees, center: CGPoint(x: x * w, y: 0.775 * h - radius * 1.3),
                       radius: radius)
        }
        s.far.append(.init(path: farTrees, color: world.accent.mix(with: world.backgroundBottom, by: 0.45),
                           alpha: 0.7, parallax: 2.5, phase: 0.6))
        s.mid.append(.init(path: ridgePath(seed: 0xA070_0003, width: w, height: h,
                                           baseY: 0.85 * h, amplitude: 0.030 * h, bumps: 4),
                           color: shade(world, 0.55), alpha: 0.85, parallax: 4, phase: 1.5))
        var trunk = Path()
        trunk.addRect(CGRect(x: 0.24 * w - 2.5, y: 0.775 * h, width: 5, height: 0.072 * h))
        FXShapes.thinLimb(into: &trunk, from: CGPoint(x: 0.24 * w, y: 0.795 * h),
                          to: CGPoint(x: 0.215 * w, y: 0.765 * h), width: 3)
        FXShapes.thinLimb(into: &trunk, from: CGPoint(x: 0.24 * w, y: 0.805 * h),
                          to: CGPoint(x: 0.268 * w, y: 0.772 * h), width: 3)
        s.mid.append(.init(path: trunk, color: shade(world, 0.90), alpha: 0.9, parallax: 4, phase: 1.5))
        var crown = Path()
        canopyBlob(into: &crown, center: CGPoint(x: 0.24 * w, y: 0.755 * h), radius: 0.055 * h)
        s.mid.append(.init(path: crown, color: world.accent, alpha: 0.8, parallax: 4, phase: 1.5))
        s.near.append(.init(path: ridgePath(seed: 0xA070_0004, width: w, height: h,
                                            baseY: 0.915 * h, amplitude: 0.020 * h, bumps: 5),
                            color: shade(world, 0.85), alpha: 0.92, parallax: 6, phase: 2.9))
        var fence = Path()
        var x = 10.0
        var postIndex = 0
        while x < w - 6 {
            let tr = FXTraits(index: postIndex, seed: 0xA070_0005)
            let lean = (tr.a - 0.5) * 3
            let postHeight = 0.030 * h
            fence.move(to: CGPoint(x: x, y: 0.90 * h))
            fence.addLine(to: CGPoint(x: x + lean, y: 0.90 * h - postHeight))
            fence.addLine(to: CGPoint(x: x + lean + 3.5, y: 0.90 * h - postHeight))
            fence.addLine(to: CGPoint(x: x + 3.5, y: 0.90 * h))
            fence.closeSubpath()
            x += w * 0.085 + tr.b * 6
            postIndex += 1
        }
        fence.addRect(CGRect(x: -20, y: 0.90 * h - 0.030 * h * 0.74, width: w + 40, height: 2.5))
        fence.addRect(CGRect(x: -20, y: 0.90 * h - 0.030 * h * 0.36, width: w + 40, height: 2.5))
        s.near.append(.init(path: fence, color: shade(world, 1.0), alpha: 0.9, parallax: 6, phase: 2.9))
        var piles = Path()
        for (x, spread) in [(0.10, 0.050), (0.37, 0.040), (0.63, 0.055), (0.87, 0.045)] {
            piles.addEllipse(in: CGRect(x: (x - spread) * w, y: 0.945 * h,
                                        width: spread * 2 * w, height: 0.035 * h))
        }
        s.near.append(.init(path: piles, color: world.accent.mix(with: world.tileInk, by: 0.35),
                            alpha: 0.85, parallax: 6, phase: 2.9))
        return s
    }

    // MARK: - Halloween: low moon, gnarled tree, picket fence, lit pumpkin

    private static func halloween(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        let moon = CGPoint(x: 0.70 * w, y: 0.22 * h)
        s.farGlows.append(.init(center: moon, radius: 0.22 * m, color: world.tileFace,
                                alpha: 0.14, pulse: 0.06, rate: 0.25))
        s.far.append(.init(path: discPath(center: moon, radius: 0.085 * h),
                           color: world.tileFace.mix(with: world.accent, by: 0.12), alpha: 0.55))
        s.far.append(.init(path: ridgePath(seed: 0xBA7_0001, width: w, height: h,
                                           baseY: 0.82 * h, amplitude: 0.025 * h, bumps: 5),
                           color: shade(world, 0.35), alpha: 0.7, parallax: 2.5, phase: 0.6))
        var tree = Path()
        let limbs: [(from: (Double, Double), to: (Double, Double), width: Double)] = [
            ((-0.01, 1.02), (0.075, 0.76), 18), ((0.075, 0.76), (0.13, 0.55), 12),
            ((0.13, 0.55), (0.155, 0.40), 8),
            ((0.13, 0.55), (0.26, 0.42), 5), ((0.26, 0.42), (0.35, 0.40), 2.8),
            ((0.26, 0.42), (0.31, 0.33), 2.2),
            ((0.155, 0.40), (0.10, 0.24), 4), ((0.10, 0.24), (0.13, 0.14), 2.2),
            ((0.10, 0.24), (0.045, 0.17), 2),
            ((0.155, 0.40), (0.22, 0.28), 3), ((0.22, 0.28), (0.28, 0.22), 1.8),
            ((0.075, 0.76), (0.20, 0.68), 5), ((0.20, 0.68), (0.28, 0.635), 2.2),
        ]
        for limb in limbs {
            FXShapes.thinLimb(into: &tree,
                              from: CGPoint(x: limb.from.0 * w, y: limb.from.1 * h),
                              to: CGPoint(x: limb.to.0 * w, y: limb.to.1 * h),
                              width: limb.width)
        }
        s.mid.append(.init(path: tree, color: world.backgroundTop.mix(with: world.tileInk, by: 0.5),
                           alpha: 0.95, parallax: 3, phase: 1.2))
        s.near.append(.init(path: ridgePath(seed: 0xBA7_0002, width: w, height: h,
                                            baseY: 0.92 * h, amplitude: 0.015 * h, bumps: 5),
                            color: shade(world, 0.85), alpha: 0.92, parallax: 5, phase: 2.4))
        var fence = Path()
        var x = 6.0
        var picketIndex = 0
        let picketBase = 0.945 * h
        let picketHeight = 0.050 * h
        while x < w - 4 {
            let tr = FXTraits(index: picketIndex, seed: 0xBA7_0003)
            let lean = (tr.a - 0.5) * 2.5
            fence.move(to: CGPoint(x: x, y: picketBase))
            fence.addLine(to: CGPoint(x: x + lean, y: picketBase - picketHeight + 4))
            fence.addLine(to: CGPoint(x: x + lean + 2.6, y: picketBase - picketHeight))
            fence.addLine(to: CGPoint(x: x + lean + 5.2, y: picketBase - picketHeight + 4))
            fence.addLine(to: CGPoint(x: x + 5.2, y: picketBase))
            fence.closeSubpath()
            x += max(20, w * 0.052) + tr.b * 4
            picketIndex += 1
        }
        fence.addRect(CGRect(x: -20, y: picketBase - picketHeight * 0.68, width: w + 40, height: 2.5))
        fence.addRect(CGRect(x: -20, y: picketBase - picketHeight * 0.30, width: w + 40, height: 2.5))
        s.near.append(.init(path: fence, color: shade(world, 1.0), alpha: 0.9, parallax: 5, phase: 2.4))
        var pumpkin = Path()
        let pkCenter = CGPoint(x: 0.62 * w, y: 0.935 * h)
        let pkRadius = 0.020 * h
        pumpkin.addEllipse(in: CGRect(x: pkCenter.x - pkRadius, y: pkCenter.y - pkRadius * 1.7,
                                      width: pkRadius * 2, height: pkRadius * 1.7))
        pumpkin.addEllipse(in: CGRect(x: pkCenter.x - pkRadius * 1.35, y: pkCenter.y - pkRadius * 1.55,
                                      width: pkRadius * 1.3, height: pkRadius * 1.55))
        pumpkin.addEllipse(in: CGRect(x: pkCenter.x + pkRadius * 0.05, y: pkCenter.y - pkRadius * 1.55,
                                      width: pkRadius * 1.3, height: pkRadius * 1.55))
        s.near.append(.init(path: pumpkin, color: world.accent, alpha: 0.9, parallax: 5, phase: 2.4))
        var stem = Path()
        stem.addRect(CGRect(x: pkCenter.x - 1.3, y: pkCenter.y - pkRadius * 1.7 - 4.5, width: 2.6, height: 5.5))
        s.near.append(.init(path: stem, color: world.backgroundTop.mix(with: world.tileInk, by: 0.5),
                            alpha: 0.9, parallax: 5, phase: 2.4))
        s.nearGlows.append(.init(center: CGPoint(x: pkCenter.x, y: pkCenter.y - pkRadius * 0.8),
                                 radius: 0.045 * m, color: world.accent, alpha: 0.25,
                                 pulse: 0.25, rate: 2.3))
        return s
    }

    // MARK: - Harvest: gambrel barn, converging furrows, wheat sheaves

    private static func harvest(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        let sun = CGPoint(x: 0.80 * w, y: 0.655 * h)
        s.farGlows.append(.init(center: sun, radius: 0.14 * m, color: world.accent,
                                alpha: 0.16, pulse: 0.08, rate: 0.3))
        s.far.append(.init(path: discPath(center: sun, radius: 0.045 * h),
                           color: world.accent.mix(with: world.tileFace, by: 0.4), alpha: 0.4))
        s.far.append(.init(path: ridgePath(seed: 0x8A21_0001, width: w, height: h,
                                           baseY: 0.70 * h, amplitude: 0.008 * h, bumps: 3),
                           color: shade(world, 0.30), alpha: 0.78, parallax: 2, phase: 0.5))
        var barn = Path()
        let barnBase = CGPoint(x: 0.17 * w, y: 0.705 * h)
        let barnHeight = 0.115 * h
        let barnHalf = barnHeight * 0.75
        barn.move(to: CGPoint(x: barnBase.x - barnHalf, y: barnBase.y))
        barn.addLine(to: CGPoint(x: barnBase.x - barnHalf, y: barnBase.y - barnHeight * 0.48))
        barn.addLine(to: CGPoint(x: barnBase.x - barnHalf * 1.08, y: barnBase.y - barnHeight * 0.50))
        barn.addLine(to: CGPoint(x: barnBase.x - barnHalf * 0.62, y: barnBase.y - barnHeight * 0.82))
        barn.addLine(to: CGPoint(x: barnBase.x, y: barnBase.y - barnHeight))
        barn.addLine(to: CGPoint(x: barnBase.x + barnHalf * 0.62, y: barnBase.y - barnHeight * 0.82))
        barn.addLine(to: CGPoint(x: barnBase.x + barnHalf * 1.08, y: barnBase.y - barnHeight * 0.50))
        barn.addLine(to: CGPoint(x: barnBase.x + barnHalf, y: barnBase.y - barnHeight * 0.48))
        barn.addLine(to: CGPoint(x: barnBase.x + barnHalf, y: barnBase.y))
        barn.closeSubpath()
        s.mid.append(.init(path: barn, color: shade(world, 0.85), alpha: 0.92, parallax: 2, phase: 0.5))
        var door = Path()
        door.addRect(CGRect(x: barnBase.x - barnHeight * 0.14, y: barnBase.y - barnHeight * 0.34,
                            width: barnHeight * 0.28, height: barnHeight * 0.34))
        s.mid.append(.init(path: door, color: world.accent.mix(with: world.tileInk, by: 0.55),
                           alpha: 0.85, parallax: 2, phase: 0.5))
        var furrows = Path()
        for k in 0..<7 {
            let offset = Double(k - 3)
            FXShapes.thinLimb(into: &furrows,
                              from: CGPoint(x: 0.55 * w + offset * 0.010 * w, y: 0.72 * h),
                              to: CGPoint(x: 0.55 * w + offset * 0.17 * w, y: h + 20),
                              width: 3)
        }
        s.mid.append(.init(path: furrows, color: shade(world, 0.60), alpha: 0.5))
        s.near.append(.init(path: ridgePath(seed: 0x8A21_0002, width: w, height: h,
                                            baseY: 0.94 * h, amplitude: 0.010 * h, bumps: 4),
                            color: shade(world, 0.85), alpha: 0.9, parallax: 4.5, phase: 2.2))
        var sheaves = Path()
        for (c, cluster) in [(0.10, 0.950), (0.88, 0.935)].enumerated() {
            let base = CGPoint(x: cluster.0 * w, y: cluster.1 * h)
            for stalk in 0..<7 {
                let tr = FXTraits(index: c * 17 + stalk, seed: 0x8A21_0003)
                let angle = -Double.pi / 2 + (Double(stalk) - 3) * 0.16 + (tr.a - 0.5) * 0.08
                let length = (0.045 + 0.018 * tr.b) * h
                FXShapes.thinLimb(into: &sheaves, from: base,
                                  to: CGPoint(x: base.x + cos(angle) * length,
                                              y: base.y + sin(angle) * length),
                                  width: 2.2)
            }
            sheaves.addRect(CGRect(x: base.x - 6, y: base.y - 0.020 * h, width: 12, height: 3.5))
        }
        s.near.append(.init(path: sheaves, color: world.accent.mix(with: world.tileInk, by: 0.25),
                            alpha: 0.9, parallax: 4.5, phase: 2.2))
        return s
    }

    // MARK: - Snowfall: bright hill bands, dark pines, cabin with a lit window,
    // eave lights, and a decorated tree with a twinkling star

    private static func snowfall(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        s.far.append(.init(path: ridgePath(seed: 0x5904_0001, width: w, height: h,
                                           baseY: 0.78 * h, amplitude: 0.030 * h, bumps: 4),
                           color: world.tileFace.mix(with: world.backgroundBottom, by: 0.55),
                           alpha: 0.78, parallax: 2.5, phase: 0.4))
        var pines = Path()
        let cluster: [(x: Double, height: Double)] = [(0.06, 0.085), (0.135, 0.11), (0.21, 0.075), (0.275, 0.095)]
        for stand in cluster {
            pine(into: &pines, base: CGPoint(x: stand.x * w, y: 0.79 * h),
                 height: stand.height * h, width: stand.height * h * 0.48)
        }
        s.far.append(.init(path: pines, color: world.backgroundTop.mix(with: world.tileInk, by: 0.3),
                           alpha: 0.85, parallax: 2.5, phase: 0.4))
        s.mid.append(.init(path: ridgePath(seed: 0x5904_0002, width: w, height: h,
                                           baseY: 0.86 * h, amplitude: 0.028 * h, bumps: 4),
                           color: world.tileFace.mix(with: world.backgroundBottom, by: 0.38),
                           alpha: 0.85, parallax: 4, phase: 1.6))
        let cabinBase = CGPoint(x: 0.72 * w, y: 0.855 * h)
        let cabinHeight = 0.055 * h
        var cabin = Path()
        cabin.addRect(CGRect(x: cabinBase.x - cabinHeight * 1.1, y: cabinBase.y - cabinHeight * 0.62,
                             width: cabinHeight * 2.2, height: cabinHeight * 0.62))
        cabin.move(to: CGPoint(x: cabinBase.x - cabinHeight * 1.30, y: cabinBase.y - cabinHeight * 0.60))
        cabin.addLine(to: CGPoint(x: cabinBase.x, y: cabinBase.y - cabinHeight))
        cabin.addLine(to: CGPoint(x: cabinBase.x + cabinHeight * 1.30, y: cabinBase.y - cabinHeight * 0.60))
        cabin.closeSubpath()
        cabin.addRect(CGRect(x: cabinBase.x + cabinHeight * 0.55, y: cabinBase.y - cabinHeight * 0.95,
                             width: cabinHeight * 0.18, height: cabinHeight * 0.32))
        s.mid.append(.init(path: cabin, color: world.backgroundTop.mix(with: world.tileInk, by: 0.35),
                           alpha: 0.92, parallax: 4, phase: 1.6))
        var snowCaps = Path()
        FXShapes.thinLimb(into: &snowCaps,
                          from: CGPoint(x: cabinBase.x - cabinHeight * 1.30, y: cabinBase.y - cabinHeight * 0.62),
                          to: CGPoint(x: cabinBase.x, y: cabinBase.y - cabinHeight * 1.02), width: 3)
        FXShapes.thinLimb(into: &snowCaps,
                          from: CGPoint(x: cabinBase.x, y: cabinBase.y - cabinHeight * 1.02),
                          to: CGPoint(x: cabinBase.x + cabinHeight * 1.30, y: cabinBase.y - cabinHeight * 0.62), width: 3)
        snowCaps.addRect(CGRect(x: cabinBase.x + cabinHeight * 0.51, y: cabinBase.y - cabinHeight * 0.99,
                                width: cabinHeight * 0.26, height: 2.5))
        s.mid.append(.init(path: snowCaps, color: world.tileFace, alpha: 0.9, parallax: 4, phase: 1.6))
        var window = Path()
        window.addRect(CGRect(x: cabinBase.x - cabinHeight * 0.30, y: cabinBase.y - cabinHeight * 0.42,
                              width: cabinHeight * 0.26, height: cabinHeight * 0.22))
        s.mid.append(.init(path: window, color: world.accent.mix(with: world.tileFace, by: 0.35),
                           alpha: 0.95, parallax: 4, phase: 1.6))
        // A decorated tree beside the cabin: star on top, fairy lights on the tiers,
        // and a string of lights along both eaves.
        let treeBase = CGPoint(x: 0.585 * w, y: 0.868 * h)
        let treeHeight = 0.095 * h
        var tree = Path()
        pine(into: &tree, base: treeBase, height: treeHeight, width: treeHeight * 0.56)
        s.mid.append(.init(path: tree, color: world.backgroundTop.mix(with: world.tileInk, by: 0.3),
                           alpha: 0.9, parallax: 4, phase: 1.6))
        let bulb = max(1.1, 0.017 * treeHeight)
        var redLights = Path()
        var warmLights = Path()
        let treeSpots: [(dx: Double, dy: Double)] = [
            (-0.225, 0.12), (0.10, 0.14), (0.225, 0.12),
            (-0.17, 0.38), (0.06, 0.40), (0.17, 0.38),
            (-0.115, 0.64), (0.115, 0.64),
        ]
        for (i, spot) in treeSpots.enumerated() {
            let c = CGPoint(x: treeBase.x + spot.dx * treeHeight, y: treeBase.y - spot.dy * treeHeight)
            let dot = CGRect(x: c.x - bulb, y: c.y - bulb, width: bulb * 2, height: bulb * 2)
            if i.isMultiple(of: 2) { redLights.addEllipse(in: dot) } else { warmLights.addEllipse(in: dot) }
        }
        let eaveLeft = CGPoint(x: cabinBase.x - cabinHeight * 1.30, y: cabinBase.y - cabinHeight * 0.60)
        let eaveRight = CGPoint(x: cabinBase.x + cabinHeight * 1.30, y: cabinBase.y - cabinHeight * 0.60)
        let peak = CGPoint(x: cabinBase.x, y: cabinBase.y - cabinHeight)
        var eaveIndex = 0
        for edge in [(eaveLeft, peak), (peak, eaveRight)] {
            for t in [0.22, 0.5, 0.78] {
                let c = CGPoint(x: edge.0.x + (edge.1.x - edge.0.x) * t,
                                y: edge.0.y + (edge.1.y - edge.0.y) * t + cabinHeight * 0.07)
                let dot = CGRect(x: c.x - bulb, y: c.y - bulb, width: bulb * 2, height: bulb * 2)
                if eaveIndex.isMultiple(of: 2) { redLights.addEllipse(in: dot) } else { warmLights.addEllipse(in: dot) }
                eaveIndex += 1
            }
        }
        s.mid.append(.init(path: redLights, color: world.accent, alpha: 0.95, parallax: 4, phase: 1.6))
        s.mid.append(.init(path: warmLights, color: world.accent.mix(with: world.tileFace, by: 0.62),
                           alpha: 0.95, parallax: 4, phase: 1.6))
        let starCenter = CGPoint(x: treeBase.x, y: treeBase.y - treeHeight * 1.10)
        let starR = treeHeight * 0.085
        var star = Path()
        star.move(to: CGPoint(x: starCenter.x, y: starCenter.y - starR))
        star.addLine(to: CGPoint(x: starCenter.x + starR * 0.32, y: starCenter.y - starR * 0.32))
        star.addLine(to: CGPoint(x: starCenter.x + starR, y: starCenter.y))
        star.addLine(to: CGPoint(x: starCenter.x + starR * 0.32, y: starCenter.y + starR * 0.32))
        star.addLine(to: CGPoint(x: starCenter.x, y: starCenter.y + starR))
        star.addLine(to: CGPoint(x: starCenter.x - starR * 0.32, y: starCenter.y + starR * 0.32))
        star.addLine(to: CGPoint(x: starCenter.x - starR, y: starCenter.y))
        star.addLine(to: CGPoint(x: starCenter.x - starR * 0.32, y: starCenter.y - starR * 0.32))
        star.closeSubpath()
        s.mid.append(.init(path: star, color: world.accent.mix(with: world.tileFace, by: 0.75),
                           alpha: 0.98, parallax: 4, phase: 1.6))
        s.near.append(.init(path: ridgePath(seed: 0x5904_0003, width: w, height: h,
                                            baseY: 0.935 * h, amplitude: 0.020 * h, bumps: 5),
                            color: world.tileFace.mix(with: world.backgroundBottom, by: 0.30),
                            alpha: 0.92, parallax: 6, phase: 2.7))
        s.nearGlows.append(.init(center: CGPoint(x: cabinBase.x - cabinHeight * 0.17,
                                                 y: cabinBase.y - cabinHeight * 0.31),
                                 radius: 0.035 * m,
                                 color: world.accent.mix(with: world.tileFace, by: 0.3),
                                 alpha: 0.32, pulse: 0.10, rate: 1.3))
        s.nearGlows.append(.init(center: starCenter, radius: 0.028 * m,
                                 color: world.accent.mix(with: world.tileFace, by: 0.45),
                                 alpha: 0.34, pulse: 0.16, rate: 1.7))
        return s
    }

    // MARK: - Midnight: twin skylines with lit windows, glowing clock at 11:56

    private static func midnight(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        let clockCenter = CGPoint(x: 0.5 * w, y: 0.145 * h)
        let clockRadius = 0.055 * h
        s.farGlows.append(.init(center: clockCenter, radius: 0.11 * m, color: world.accent,
                                alpha: 0.14, pulse: 0.10, rate: 0.5))
        let farLine = skyline(seed: 0x011D_0001, size: size, topMin: 0.60, topMax: 0.68, windows: false)
        s.far.append(.init(path: farLine.buildings, color: shade(world, 0.35), alpha: 0.78,
                           parallax: 2, phase: 0.5))
        let nearLine = skyline(seed: 0x011D_0002, size: size, topMin: 0.66, topMax: 0.78, windows: true)
        s.mid.append(.init(path: nearLine.buildings, color: shade(world, 0.80), alpha: 0.92,
                           parallax: 3.5, phase: 1.4))
        s.mid.append(.init(path: nearLine.lit, color: world.accent.mix(with: world.tileFace, by: 0.35),
                           alpha: 0.5, parallax: 3.5, phase: 1.4))
        s.mid.append(.init(path: discPath(center: clockCenter, radius: clockRadius),
                           color: world.backgroundMid.mix(with: world.tileInk, by: 0.3), alpha: 0.88))
        var ring = Path()
        ring.addEllipse(in: CGRect(x: clockCenter.x - clockRadius, y: clockCenter.y - clockRadius,
                                   width: clockRadius * 2, height: clockRadius * 2))
        ring.addEllipse(in: CGRect(x: clockCenter.x - clockRadius * 0.88,
                                   y: clockCenter.y - clockRadius * 0.88,
                                   width: clockRadius * 1.76, height: clockRadius * 1.76))
        s.mid.append(.init(path: ring, color: world.accent, alpha: 0.8, eoFill: true))
        var detail = Path()
        for tick in 0..<12 {
            let angle = Double(tick) * .pi / 6
            let isQuarter = tick % 3 == 0
            FXShapes.thinLimb(into: &detail,
                              from: CGPoint(x: clockCenter.x + cos(angle) * clockRadius * (isQuarter ? 0.66 : 0.72),
                                            y: clockCenter.y + sin(angle) * clockRadius * (isQuarter ? 0.66 : 0.72)),
                              to: CGPoint(x: clockCenter.x + cos(angle) * clockRadius * 0.80,
                                          y: clockCenter.y + sin(angle) * clockRadius * 0.80),
                              width: isQuarter ? 2.4 : 1.4)
        }
        // A few minutes to twelve: minute hand at 11:56, hour hand a breath
        // from the top.
        let minuteAngle = -0.419
        FXShapes.thinLimb(into: &detail, from: clockCenter,
                          to: CGPoint(x: clockCenter.x + sin(minuteAngle) * clockRadius * 0.72,
                                      y: clockCenter.y - cos(minuteAngle) * clockRadius * 0.72),
                          width: 2.2)
        let hourAngle = -0.035
        FXShapes.thinLimb(into: &detail, from: clockCenter,
                          to: CGPoint(x: clockCenter.x + sin(hourAngle) * clockRadius * 0.46,
                                      y: clockCenter.y - cos(hourAngle) * clockRadius * 0.46),
                          width: 3)
        detail.addEllipse(in: CGRect(x: clockCenter.x - 2.5, y: clockCenter.y - 2.5, width: 5, height: 5))
        s.mid.append(.init(path: detail, color: world.accent, alpha: 0.85))
        return s
    }

    // MARK: - Winter: bare trees on snow, a frozen pond, one grand oak

    /// A small bare-branch tree: trunk plus a few seeded limbs.
    private static func bareTree(into path: inout Path, base: CGPoint, height: Double, seed: UInt64) {
        FXShapes.thinLimb(into: &path, from: base,
                          to: CGPoint(x: base.x, y: base.y - height * 0.45), width: height * 0.09)
        for limb in 0..<5 {
            let tr = FXTraits(index: limb, seed: seed)
            let angle = -Double.pi / 2 + (tr.a - 0.5) * 1.5
            let start = CGPoint(x: base.x, y: base.y - height * (0.30 + 0.15 * tr.b))
            let elbow = CGPoint(x: start.x + cos(angle) * height * 0.30,
                                y: start.y + sin(angle) * height * 0.30)
            FXShapes.thinLimb(into: &path, from: start, to: elbow, width: height * 0.045)
            let tip = CGPoint(x: elbow.x + cos(angle + (tr.c - 0.5) * 0.9) * height * 0.24,
                              y: elbow.y + sin(angle + (tr.c - 0.5) * 0.9) * height * 0.24)
            FXShapes.thinLimb(into: &path, from: elbow, to: tip, width: height * 0.022)
        }
    }

    private static func winter(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        let sun = CGPoint(x: 0.26 * w, y: 0.56 * h)
        s.farGlows.append(.init(center: sun, radius: 0.26 * m, color: world.tileFace,
                                alpha: 0.14, pulse: 0.05, rate: 0.3))
        s.far.append(.init(path: discPath(center: sun, radius: 0.038 * h),
                           color: world.tileFace.mix(with: world.accent, by: 0.15), alpha: 0.5))
        s.far.append(.init(path: ridgePath(seed: 0x3717_0001, width: w, height: h,
                                           baseY: 0.78 * h, amplitude: 0.022 * h, bumps: 4),
                           color: world.tileFace.mix(with: world.backgroundBottom, by: 0.52),
                           alpha: 0.78, parallax: 2.5, phase: 0.4))
        var farTrees = Path()
        for (i, stand) in [(0.56, 0.075), (0.69, 0.09), (0.85, 0.068)].enumerated() {
            bareTree(into: &farTrees, base: CGPoint(x: stand.0 * w, y: 0.782 * h),
                     height: stand.1 * h, seed: 0x3717_0002 &+ UInt64(i) &* 89)
        }
        s.far.append(.init(path: farTrees, color: world.backgroundTop.mix(with: world.tileInk, by: 0.3),
                           alpha: 0.8, parallax: 2.5, phase: 0.4))
        s.mid.append(.init(path: ridgePath(seed: 0x3717_0003, width: w, height: h,
                                           baseY: 0.855 * h, amplitude: 0.024 * h, bumps: 4),
                           color: world.tileFace.mix(with: world.backgroundBottom, by: 0.36),
                           alpha: 0.85, parallax: 4, phase: 1.6))
        var pond = Path()
        pond.addEllipse(in: CGRect(x: 0.38 * w, y: 0.866 * h, width: 0.40 * w, height: 0.042 * h))
        s.mid.append(.init(path: pond, color: world.accent.mix(with: world.backgroundMid, by: 0.45),
                           alpha: 0.6, parallax: 4, phase: 1.6))
        var skateLines = Path()
        for line in 0..<4 {
            let tr = FXTraits(index: line, seed: 0x3717_0004)
            let start = CGPoint(x: (0.42 + 0.28 * tr.a) * w, y: (0.872 + 0.028 * tr.b) * h)
            let elbow = CGPoint(x: start.x + (0.03 + 0.03 * tr.c) * w, y: start.y + (tr.d - 0.5) * 0.012 * h)
            FXShapes.thinLimb(into: &skateLines, from: start, to: elbow, width: 1)
            FXShapes.thinLimb(into: &skateLines, from: elbow,
                              to: CGPoint(x: elbow.x + 0.025 * w, y: elbow.y - (tr.e - 0.5) * 0.010 * h),
                              width: 1)
        }
        s.mid.append(.init(path: skateLines, color: world.tileFace, alpha: 0.5, parallax: 4, phase: 1.6))
        // The grand bare oak — heavier trunk, two tiers of reaching limbs.
        var oak = Path()
        let oakBase = CGPoint(x: 0.16 * w, y: 0.865 * h)
        let oakHeight = 0.30 * h
        FXShapes.thinLimb(into: &oak, from: oakBase,
                          to: CGPoint(x: oakBase.x + 0.01 * w, y: oakBase.y - oakHeight * 0.42),
                          width: oakHeight * 0.075)
        let oakLimbs: [(sx: Double, sy: Double, ex: Double, ey: Double, width: Double)] = [
            (0.01, 0.42, -0.045, 0.62, 0.036), (-0.045, 0.62, -0.075, 0.80, 0.018),
            (-0.045, 0.62, -0.005, 0.78, 0.015),
            (0.01, 0.42, 0.055, 0.66, 0.034), (0.055, 0.66, 0.09, 0.84, 0.017),
            (0.055, 0.66, 0.035, 0.86, 0.015),
            (0.01, 0.42, 0.005, 0.72, 0.026), (0.005, 0.72, -0.025, 0.94, 0.013),
            (0.005, 0.72, 0.03, 0.98, 0.013),
        ]
        for limb in oakLimbs {
            FXShapes.thinLimb(into: &oak,
                              from: CGPoint(x: oakBase.x + limb.sx * w, y: oakBase.y - oakHeight * limb.sy),
                              to: CGPoint(x: oakBase.x + limb.ex * w, y: oakBase.y - oakHeight * limb.ey),
                              width: oakHeight * limb.width)
        }
        s.mid.append(.init(path: oak, color: world.backgroundTop.mix(with: world.tileInk, by: 0.35),
                           alpha: 0.92, parallax: 4, phase: 1.6))
        var dusting = Path()   // snow resting on the oak's main forks
        FXShapes.thinLimb(into: &dusting,
                          from: CGPoint(x: oakBase.x - 0.045 * w, y: oakBase.y - oakHeight * 0.63),
                          to: CGPoint(x: oakBase.x - 0.070 * w, y: oakBase.y - oakHeight * 0.79), width: 2)
        FXShapes.thinLimb(into: &dusting,
                          from: CGPoint(x: oakBase.x + 0.055 * w, y: oakBase.y - oakHeight * 0.67),
                          to: CGPoint(x: oakBase.x + 0.085 * w, y: oakBase.y - oakHeight * 0.83), width: 2)
        s.mid.append(.init(path: dusting, color: world.tileFace, alpha: 0.75, parallax: 4, phase: 1.6))
        s.near.append(.init(path: ridgePath(seed: 0x3717_0005, width: w, height: h,
                                            baseY: 0.94 * h, amplitude: 0.014 * h, bumps: 5),
                            color: world.tileFace.mix(with: world.backgroundBottom, by: 0.26),
                            alpha: 0.9, parallax: 6, phase: 2.7))
        return s
    }

    // MARK: - Spring: fresh hills, the blossom tree, sprout rows

    private static func spring(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        s.farGlows.append(.init(center: CGPoint(x: 0.5 * w, y: 0.06 * h), radius: 0.50 * m,
                                color: world.tileFace, alpha: 0.10, pulse: 0.04, rate: 0.25))
        s.far.append(.init(path: ridgePath(seed: 0x59A1_0001, width: w, height: h,
                                           baseY: 0.77 * h, amplitude: 0.035 * h, bumps: 4),
                           color: shade(world, 0.30), alpha: 0.72, parallax: 2.5, phase: 0.6))
        s.mid.append(.init(path: ridgePath(seed: 0x59A1_0002, width: w, height: h,
                                           baseY: 0.845 * h, amplitude: 0.030 * h, bumps: 4),
                           color: shade(world, 0.55), alpha: 0.85, parallax: 4, phase: 1.5))
        // The blossom tree: dark trunk and limbs under a pink crown.
        var trunk = Path()
        let treeBase = CGPoint(x: 0.72 * w, y: 0.845 * h)
        FXShapes.thinLimb(into: &trunk, from: treeBase,
                          to: CGPoint(x: treeBase.x - 0.005 * w, y: treeBase.y - 0.075 * h), width: 6)
        FXShapes.thinLimb(into: &trunk, from: CGPoint(x: treeBase.x - 0.003 * w, y: treeBase.y - 0.055 * h),
                          to: CGPoint(x: treeBase.x - 0.035 * w, y: treeBase.y - 0.105 * h), width: 3.2)
        FXShapes.thinLimb(into: &trunk, from: CGPoint(x: treeBase.x - 0.004 * w, y: treeBase.y - 0.065 * h),
                          to: CGPoint(x: treeBase.x + 0.032 * w, y: treeBase.y - 0.112 * h), width: 3.2)
        s.mid.append(.init(path: trunk, color: shade(world, 0.90), alpha: 0.9, parallax: 4, phase: 1.5))
        var crown = Path()
        canopyBlob(into: &crown, center: CGPoint(x: treeBase.x, y: treeBase.y - 0.135 * h),
                   radius: 0.058 * h)
        s.mid.append(.init(path: crown, color: world.accent, alpha: 0.82, parallax: 4, phase: 1.5))
        var crownLight = Path()
        crownLight.addEllipse(in: CGRect(x: treeBase.x - 0.045 * h, y: treeBase.y - 0.20 * h,
                                         width: 0.07 * h, height: 0.045 * h))
        s.mid.append(.init(path: crownLight, color: world.accent.mix(with: world.tileFace, by: 0.45),
                           alpha: 0.55, parallax: 4, phase: 1.5))
        var fallen = Path()   // petals settled beneath the tree
        for petal in 0..<7 {
            let tr = FXTraits(index: petal, seed: 0x59A1_0003)
            fallen.addEllipse(in: CGRect(x: (0.66 + 0.12 * tr.a) * w, y: (0.85 + 0.02 * tr.b) * h,
                                         width: 3.4, height: 2.2))
        }
        s.mid.append(.init(path: fallen, color: world.accent, alpha: 0.6, parallax: 4, phase: 1.5))
        s.near.append(.init(path: ridgePath(seed: 0x59A1_0004, width: w, height: h,
                                            baseY: 0.915 * h, amplitude: 0.020 * h, bumps: 5),
                            color: shade(world, 0.85), alpha: 0.92, parallax: 6, phase: 2.8))
        var sprouts = Path()
        for row in 0..<2 {
            let rowY = (0.945 + 0.028 * Double(row)) * h
            var x = (row == 0 ? 0.05 : 0.02) * w
            var index = row * 53
            while x < w {
                let tr = FXTraits(index: index, seed: 0x59A1_0005)
                let sproutH = 6 + 4 * tr.b
                FXShapes.thinLimb(into: &sprouts, from: CGPoint(x: x, y: rowY),
                                  to: CGPoint(x: x - sproutH * 0.5, y: rowY - sproutH), width: 1.6)
                FXShapes.thinLimb(into: &sprouts, from: CGPoint(x: x, y: rowY),
                                  to: CGPoint(x: x + sproutH * 0.5, y: rowY - sproutH), width: 1.6)
                x += 0.055 * w + tr.a * 8
                index += 1
            }
        }
        s.near.append(.init(path: sprouts, color: world.backgroundBottom.mix(with: world.tileFace, by: 0.35),
                            alpha: 0.8, parallax: 6, phase: 2.8))
        return s
    }

    // MARK: - Easter: pastel meadow, hidden eggs in grass, basket, tulips

    private static func easter(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        s.farGlows.append(.init(center: CGPoint(x: 0.30 * w, y: 0.20 * h), radius: 0.30 * m,
                                color: world.accent.mix(with: world.tileFace, by: 0.5),
                                alpha: 0.13, pulse: 0.05, rate: 0.3))
        s.far.append(.init(path: ridgePath(seed: 0xEA57_0001, width: w, height: h,
                                           baseY: 0.775 * h, amplitude: 0.030 * h, bumps: 4),
                           color: shade(world, 0.30), alpha: 0.72, parallax: 2.5, phase: 0.5))
        s.mid.append(.init(path: ridgePath(seed: 0xEA57_0002, width: w, height: h,
                                           baseY: 0.845 * h, amplitude: 0.028 * h, bumps: 4),
                           color: shade(world, 0.55), alpha: 0.85, parallax: 4, phase: 1.6))
        var stems = Path()
        var heads = Path()
        for (c, clusterX) in [0.13, 0.87].enumerated() {
            for tulip in 0..<3 {
                let tr = FXTraits(index: c * 11 + tulip, seed: 0xEA57_0003)
                let base = CGPoint(x: (clusterX + (Double(tulip) - 1) * 0.026 + (tr.a - 0.5) * 0.01) * w,
                                   y: (0.845 - 0.006 * tr.b) * h)
                let top = CGPoint(x: base.x + (tr.c - 0.5) * 5, y: base.y - (0.030 + 0.012 * tr.d) * h)
                FXShapes.thinLimb(into: &stems, from: base, to: top, width: 1.8)
                let headW = 7 + 2.5 * tr.e
                heads.addEllipse(in: CGRect(x: top.x - headW / 2, y: top.y - headW * 1.15,
                                            width: headW, height: headW * 1.2))
                heads.move(to: CGPoint(x: top.x - headW / 2, y: top.y - headW * 0.95))
                heads.addLine(to: CGPoint(x: top.x - headW * 0.17, y: top.y - headW * 1.30))
                heads.addLine(to: CGPoint(x: top.x + headW * 0.17, y: top.y - headW * 0.95))
                heads.addLine(to: CGPoint(x: top.x + headW / 2, y: top.y - headW * 1.30))
                heads.addLine(to: CGPoint(x: top.x + headW / 2, y: top.y - headW * 0.85))
                heads.closeSubpath()
            }
        }
        s.mid.append(.init(path: stems, color: shade(world, 0.80), alpha: 0.85, parallax: 4, phase: 1.6))
        s.mid.append(.init(path: heads, color: world.accent.mix(with: world.tileFace, by: 0.15),
                           alpha: 0.85, parallax: 4, phase: 1.6))
        // The wicker basket, eggs peeking over its rim.
        let basket = CGPoint(x: 0.44 * w, y: 0.885 * h)
        let basketW = 0.065 * h
        var peek = Path()
        peek.addEllipse(in: CGRect(x: basket.x - basketW * 0.62, y: basket.y - basketW * 0.92,
                                   width: basketW * 0.55, height: basketW * 0.60))
        peek.addEllipse(in: CGRect(x: basket.x + 0.02 * basketW, y: basket.y - basketW * 0.98,
                                   width: basketW * 0.52, height: basketW * 0.62))
        s.mid.append(.init(path: peek, color: world.accent.mix(with: world.backgroundBottom, by: 0.35),
                           alpha: 0.9, parallax: 4, phase: 1.6))
        var basketBody = Path()
        basketBody.move(to: CGPoint(x: basket.x - basketW, y: basket.y - basketW * 0.62))
        basketBody.addLine(to: CGPoint(x: basket.x + basketW, y: basket.y - basketW * 0.62))
        basketBody.addLine(to: CGPoint(x: basket.x + basketW * 0.72, y: basket.y))
        basketBody.addLine(to: CGPoint(x: basket.x - basketW * 0.72, y: basket.y))
        basketBody.closeSubpath()
        basketBody.addArc(center: CGPoint(x: basket.x, y: basket.y - basketW * 0.62),
                          radius: basketW * 0.78, startAngle: .radians(.pi), endAngle: .radians(0),
                          clockwise: false)
        basketBody.addArc(center: CGPoint(x: basket.x, y: basket.y - basketW * 0.62),
                          radius: basketW * 0.62, startAngle: .radians(0), endAngle: .radians(.pi),
                          clockwise: true)
        basketBody.closeSubpath()
        s.mid.append(.init(path: basketBody, color: world.accent.mix(with: world.tileInk, by: 0.4),
                           alpha: 0.92, parallax: 4, phase: 1.6))
        var weave = Path()
        weave.addRect(CGRect(x: basket.x - basketW * 0.92, y: basket.y - basketW * 0.44,
                             width: basketW * 1.84, height: 2))
        weave.addRect(CGRect(x: basket.x - basketW * 0.82, y: basket.y - basketW * 0.20,
                             width: basketW * 1.64, height: 2))
        s.mid.append(.init(path: weave, color: world.accent.mix(with: world.tileFace, by: 0.35),
                           alpha: 0.55, parallax: 4, phase: 1.6))
        s.near.append(.init(path: ridgePath(seed: 0xEA57_0004, width: w, height: h,
                                            baseY: 0.915 * h, amplitude: 0.020 * h, bumps: 5),
                            color: shade(world, 0.85), alpha: 0.92, parallax: 6, phase: 2.8))
        // Scattered eggs half-hidden behind grass tufts, one band stripe each.
        let eggTints = [
            world.accent,
            world.tileFace,
            world.accent.mix(with: world.backgroundBottom, by: 0.4),
            world.tileFace.mix(with: world.accent, by: 0.5),
        ]
        var stripes = Path()
        var tufts = Path()
        for egg in 0..<5 {
            let tr = FXTraits(index: egg, seed: 0xEA57_0005)
            let eggW = 0.026 * h + 0.006 * h * tr.e
            let center = CGPoint(x: (0.08 + 0.84 * tr.a) * w, y: (0.930 + 0.02 * tr.b) * h)
            var shell = Path()
            shell.addEllipse(in: CGRect(x: center.x - eggW / 2, y: center.y - eggW * 1.3,
                                        width: eggW, height: eggW * 1.3))
            s.near.append(.init(path: shell, color: eggTints[egg % eggTints.count],
                                alpha: 0.9, parallax: 6, phase: 2.8))
            stripes.addRect(CGRect(x: center.x - eggW / 2 + 1, y: center.y - eggW * 0.78,
                                   width: eggW - 2, height: eggW * 0.16))
            for blade in 0..<4 {
                let btr = FXTraits(index: egg * 13 + blade, seed: 0xEA57_0006)
                let bladeBase = CGPoint(x: center.x + (btr.a - 0.5) * eggW * 1.3, y: center.y + 2)
                FXShapes.thinLimb(into: &tufts, from: bladeBase,
                                  to: CGPoint(x: bladeBase.x + (btr.b - 0.5) * 6,
                                              y: bladeBase.y - eggW * (0.5 + 0.4 * btr.c)),
                                  width: 1.7)
            }
        }
        s.near.append(.init(path: stripes, color: world.backgroundMid.mix(with: world.tileFace, by: 0.3),
                            alpha: 0.8, parallax: 6, phase: 2.8))
        s.near.append(.init(path: tufts, color: shade(world, 0.95), alpha: 0.9, parallax: 6, phase: 2.8))
        return s
    }

    // MARK: - Summer: lake horizon, dock, umbrella, distant sailboat

    private static func summer(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        let sun = CGPoint(x: 0.70 * w, y: 0.12 * h)
        s.farGlows.append(.init(center: sun, radius: 0.20 * m, color: world.accent,
                                alpha: 0.22, pulse: 0.06, rate: 0.35))
        s.far.append(.init(path: discPath(center: sun, radius: 0.034 * h),
                           color: world.tileFace.mix(with: world.accent, by: 0.3), alpha: 0.7))
        var water = Path()
        water.addRect(CGRect(x: -20, y: 0.72 * h, width: w + 40, height: 0.17 * h))
        s.far.append(.init(path: water, color: world.backgroundBottom.mix(with: world.tileFace, by: 0.18),
                           alpha: 0.7))
        var boat = Path()
        let boatBase = CGPoint(x: 0.62 * w, y: 0.716 * h)
        let boatH = 0.034 * h
        boat.move(to: CGPoint(x: boatBase.x - boatH * 0.75, y: boatBase.y))
        boat.addLine(to: CGPoint(x: boatBase.x + boatH * 0.75, y: boatBase.y))
        boat.addQuadCurve(to: CGPoint(x: boatBase.x - boatH * 0.75, y: boatBase.y),
                          control: CGPoint(x: boatBase.x, y: boatBase.y + boatH * 0.45))
        boat.closeSubpath()
        boat.move(to: CGPoint(x: boatBase.x - 1, y: boatBase.y - 2))
        boat.addLine(to: CGPoint(x: boatBase.x - 1, y: boatBase.y - boatH))
        boat.addLine(to: CGPoint(x: boatBase.x - boatH * 0.68, y: boatBase.y - 2))
        boat.closeSubpath()
        boat.move(to: CGPoint(x: boatBase.x + 1.5, y: boatBase.y - 2))
        boat.addLine(to: CGPoint(x: boatBase.x + 1.5, y: boatBase.y - boatH * 0.82))
        boat.addLine(to: CGPoint(x: boatBase.x + boatH * 0.55, y: boatBase.y - 2))
        boat.closeSubpath()
        s.far.append(.init(path: boat, color: world.tileFace, alpha: 0.7, parallax: 2, phase: 0.4))
        s.mid.append(.init(path: ridgePath(seed: 0x50_3E2, width: w, height: h,
                                           baseY: 0.88 * h, amplitude: 0.012 * h, bumps: 4),
                           color: world.tileFace.mix(with: world.accent, by: 0.55), alpha: 0.55))
        // The dock: a plank walkway narrowing out over the water.
        var dock = Path()
        dock.move(to: CGPoint(x: 0.14 * w, y: 0.89 * h))
        dock.addLine(to: CGPoint(x: 0.30 * w, y: 0.89 * h))
        dock.addLine(to: CGPoint(x: 0.26 * w, y: 0.755 * h))
        dock.addLine(to: CGPoint(x: 0.20 * w, y: 0.755 * h))
        dock.closeSubpath()
        for (postT, postScale) in [(0.10, 1.0), (0.48, 0.8), (0.86, 0.62)] {
            let leftX = FXMath.lerp(0.155, 0.205, postT) * w
            let rightX = FXMath.lerp(0.285, 0.255, postT) * w
            let topY = FXMath.lerp(0.885, 0.757, postT) * h
            let postLength = 0.030 * h * postScale
            dock.addRect(CGRect(x: leftX - 1.6, y: topY, width: 3.2, height: postLength))
            dock.addRect(CGRect(x: rightX - 1.6, y: topY, width: 3.2, height: postLength))
        }
        s.mid.append(.init(path: dock, color: shade(world, 0.90), alpha: 0.9))
        var planks = Path()
        for plank in 0..<4 {
            let t = 0.16 + Double(plank) * 0.22
            let y = FXMath.lerp(0.885, 0.760, t) * h
            let leftX = FXMath.lerp(0.145, 0.202, t) * w
            let rightX = FXMath.lerp(0.295, 0.258, t) * w
            planks.addRect(CGRect(x: leftX, y: y, width: rightX - leftX, height: 1.6))
        }
        s.mid.append(.init(path: planks, color: world.backgroundTop, alpha: 0.5))
        // Beach umbrella leaning over the sand.
        var pole = Path()
        let umbrella = CGPoint(x: 0.82 * w, y: 0.884 * h)
        FXShapes.thinLimb(into: &pole, from: umbrella,
                          to: CGPoint(x: umbrella.x + 0.012 * w, y: umbrella.y - 0.062 * h), width: 2.6)
        s.mid.append(.init(path: pole, color: shade(world, 1.0), alpha: 0.9, parallax: 3, phase: 1.8))
        var canopy = Path()
        let canopyCenter = CGPoint(x: umbrella.x + 0.012 * w, y: umbrella.y - 0.060 * h)
        canopy.move(to: CGPoint(x: canopyCenter.x - 0.040 * h, y: canopyCenter.y))
        canopy.addQuadCurve(to: CGPoint(x: canopyCenter.x + 0.040 * h, y: canopyCenter.y),
                            control: CGPoint(x: canopyCenter.x, y: canopyCenter.y - 0.052 * h))
        canopy.addQuadCurve(to: CGPoint(x: canopyCenter.x - 0.040 * h, y: canopyCenter.y),
                            control: CGPoint(x: canopyCenter.x, y: canopyCenter.y + 0.010 * h))
        canopy.closeSubpath()
        s.mid.append(.init(path: canopy, color: world.accent, alpha: 0.85, parallax: 3, phase: 1.8))
        var seams = Path()
        FXShapes.thinLimb(into: &seams, from: CGPoint(x: canopyCenter.x, y: canopyCenter.y - 0.050 * h),
                          to: CGPoint(x: canopyCenter.x - 0.022 * h, y: canopyCenter.y - 0.004 * h), width: 1.2)
        FXShapes.thinLimb(into: &seams, from: CGPoint(x: canopyCenter.x, y: canopyCenter.y - 0.050 * h),
                          to: CGPoint(x: canopyCenter.x + 0.022 * h, y: canopyCenter.y - 0.004 * h), width: 1.2)
        s.mid.append(.init(path: seams, color: world.tileFace, alpha: 0.5, parallax: 3, phase: 1.8))
        s.near.append(.init(path: ridgePath(seed: 0x50_3E3, width: w, height: h,
                                            baseY: 0.945 * h, amplitude: 0.010 * h, bumps: 4),
                            color: world.tileFace.mix(with: world.accent, by: 0.30),
                            alpha: 0.65, parallax: 5, phase: 2.6))
        return s
    }

    // MARK: - Fourth of July: rooftop line, bunting swags, lawn chairs

    private static func fourthOfJuly(_ world: World, _ size: CGSize) -> WorldScenery {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        var s = WorldScenery()
        s.farGlows.append(.init(center: CGPoint(x: 0.5 * w, y: 0.74 * h), radius: 0.25 * m,
                                color: world.accent.mix(with: world.tileFace, by: 0.5),
                                alpha: 0.08, pulse: 0.04, rate: 0.4))
        // Low town line: rects with occasional pitched roofs and chimneys.
        var town = Path()
        var lit = Path()
        var x = -40.0
        var index = 0
        while x < w + 40 {
            let tr = FXTraits(index: index, seed: 0x704_0001)
            let buildingWidth = 42 + 52 * tr.a
            let top = FXMath.lerp(0.735, 0.775, tr.b) * h
            town.addRect(CGRect(x: x, y: top, width: buildingWidth, height: h + 60 - top))
            if tr.e > 0.45 {   // pitched roof
                town.move(to: CGPoint(x: x - 2, y: top))
                town.addLine(to: CGPoint(x: x + buildingWidth / 2, y: top - 0.020 * h - 8 * tr.c))
                town.addLine(to: CGPoint(x: x + buildingWidth + 2, y: top))
                town.closeSubpath()
            }
            if tr.f > 0.72 {   // chimney
                town.addRect(CGRect(x: x + buildingWidth * 0.72, y: top - 0.016 * h, width: 4, height: 0.016 * h))
            }
            var windowY = top + 9
            var row = 0
            while windowY < 0.90 * h {
                let cols = max(1, Int(buildingWidth / 13))
                for col in 0..<cols {
                    let cell = FXMath.hash64(0x704_0002 &+ UInt64(index) &* 131
                                             &+ UInt64(row) &* 17 &+ UInt64(col))
                    if Double(cell & 0xFF) / 255 < 0.18 {
                        lit.addRect(CGRect(x: x + 5 + Double(col) * 13, y: windowY, width: 4, height: 5))
                    }
                }
                windowY += 13
                row += 1
            }
            x += buildingWidth - 2
            index += 1
        }
        s.far.append(.init(path: town, color: shade(world, 0.55), alpha: 0.85, parallax: 2, phase: 0.5))
        s.far.append(.init(path: lit, color: world.accent.mix(with: world.tileFace, by: 0.55),
                           alpha: 0.5, parallax: 2, phase: 0.5))
        // Telephone poles carrying bunting swags with little triangle flags.
        var poles = Path()
        let poleXs = [0.14, 0.50, 0.86]
        let poleTopY = 0.645 * h
        for poleX in poleXs {
            poles.addRect(CGRect(x: poleX * w - 1.5, y: poleTopY, width: 3, height: 0.195 * h))
            poles.addRect(CGRect(x: poleX * w - 0.020 * w, y: poleTopY + 0.010 * h,
                                 width: 0.040 * w, height: 2.4))
        }
        var flagsA = Path()
        var flagsB = Path()
        for span in 0..<2 {
            let x0 = poleXs[span] * w
            let x1 = poleXs[span + 1] * w
            var previous = CGPoint(x: x0, y: poleTopY + 0.012 * h)
            for segment in 1...6 {
                let t = Double(segment) / 6
                let sag = sin(t * .pi) * 0.032 * h
                let point = CGPoint(x: FXMath.lerp(x0, x1, t), y: poleTopY + 0.012 * h + sag)
                FXShapes.thinLimb(into: &poles, from: previous, to: point, width: 1.4)
                if segment < 6 {
                    var flag = Path()
                    flag.move(to: CGPoint(x: point.x - 4.5, y: point.y))
                    flag.addLine(to: CGPoint(x: point.x + 4.5, y: point.y))
                    flag.addLine(to: CGPoint(x: point.x, y: point.y + 9))
                    flag.closeSubpath()
                    if (span * 5 + segment) % 2 == 0 {
                        flagsA.addPath(flag)
                    } else {
                        flagsB.addPath(flag)
                    }
                }
                previous = point
            }
        }
        s.mid.append(.init(path: poles, color: shade(world, 0.90), alpha: 0.9, parallax: 3, phase: 1.4))
        s.mid.append(.init(path: flagsA, color: world.accent, alpha: 0.85, parallax: 3, phase: 1.4))
        s.mid.append(.init(path: flagsB, color: world.tileFace, alpha: 0.8, parallax: 3, phase: 1.4))
        s.near.append(.init(path: ridgePath(seed: 0x704_0003, width: w, height: h,
                                            baseY: 0.93 * h, amplitude: 0.010 * h, bumps: 4),
                            color: shade(world, 0.85), alpha: 0.92, parallax: 4, phase: 2.3))
        // A few folding lawn chairs facing the sky.
        var chairs = Path()
        for (c, chairX) in [0.24, 0.42, 0.68].enumerated() {
            let tr = FXTraits(index: c, seed: 0x704_0004)
            let base = CGPoint(x: (chairX + (tr.a - 0.5) * 0.03) * w, y: (0.945 + 0.012 * tr.b) * h)
            let chairH = 0.036 * h
            FXShapes.thinLimb(into: &chairs, from: CGPoint(x: base.x - chairH * 0.42, y: base.y),
                              to: CGPoint(x: base.x + chairH * 0.30, y: base.y - chairH * 0.52), width: 2.4)
            FXShapes.thinLimb(into: &chairs, from: CGPoint(x: base.x + chairH * 0.42, y: base.y),
                              to: CGPoint(x: base.x - chairH * 0.26, y: base.y - chairH * 0.52), width: 2.4)
            FXShapes.thinLimb(into: &chairs, from: CGPoint(x: base.x - chairH * 0.30, y: base.y - chairH * 0.50),
                              to: CGPoint(x: base.x + chairH * 0.34, y: base.y - chairH * 0.54), width: 3)
            FXShapes.thinLimb(into: &chairs, from: CGPoint(x: base.x + chairH * 0.30, y: base.y - chairH * 0.52),
                              to: CGPoint(x: base.x + chairH * 0.44, y: base.y - chairH * 1.05), width: 3)
        }
        s.near.append(.init(path: chairs, color: shade(world, 1.0), alpha: 0.9, parallax: 4, phase: 2.3))
        return s
    }

    private static func skyline(seed: UInt64, size: CGSize, topMin: Double, topMax: Double,
                                windows: Bool) -> (buildings: Path, lit: Path) {
        let w = Double(size.width)
        let h = Double(size.height)
        var buildings = Path()
        var lit = Path()
        var x = -40.0
        var index = 0
        while x < w + 40 {
            let tr = FXTraits(index: index, seed: seed)
            let buildingWidth = 26 + 46 * tr.a
            let top = FXMath.lerp(topMin, topMax, tr.b) * h
            buildings.addRect(CGRect(x: x, y: top, width: buildingWidth, height: h + 60 - top))
            if tr.f > 0.82 {
                buildings.addRect(CGRect(x: x + buildingWidth * 0.5 - 1, y: top - 10 - 8 * tr.c,
                                         width: 2, height: 10 + 8 * tr.c))
            }
            if windows {
                var windowY = top + 7
                var row = 0
                while windowY < 0.92 * h {
                    let cols = max(1, Int(buildingWidth / 10))
                    for col in 0..<cols {
                        let cell = FXMath.hash64(seed &+ UInt64(index) &* 131
                                                 &+ UInt64(row) &* 17 &+ UInt64(col))
                        if Double(cell & 0xFF) / 255 < 0.13 {
                            lit.addRect(CGRect(x: x + 4 + Double(col) * 10, y: windowY,
                                               width: 3.6, height: 5))
                        }
                    }
                    windowY += 12
                    row += 1
                }
            }
            x += buildingWidth - 2
            index += 1
        }
        return (buildings, lit)
    }
}
