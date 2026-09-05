// swift-tools-version: 6.0
import PackageDescription

// Kern's engine: dictionary, seeded generation, solvers, par + scoring, worlds
// content. Pure logic — no UIKit — so it tests on macOS (`swift test`, the
// coverage ratchet) and could back an iMessage extension without changes.
let package = Package(
    name: "KernCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KernCore", targets: ["KernCore"])
    ],
    targets: [
        .target(
            name: "KernCore",
            resources: [
                .copy("Resources/kern.dawg"),
                .copy("Resources/common.txt"),
                .copy("Resources/Worlds"),
            ]
        ),
        .testTarget(name: "KernCoreTests", dependencies: ["KernCore"]),
        // Measurement tool, not shipped: reports how varied generated boards
        // are across worlds, seeds, sittings, and a run of dailies.
        // `swift run --package-path KernCore kern-variety`
        .executableTarget(name: "kern-variety", dependencies: ["KernCore"]),
        // Measurement tool, not shipped: reports what the shared scoring
        // formula actually pays out per mode — words to par, the seconds per
        // word the par clock grants, and where finished scores land.
        // `swift run --package-path KernCore kern-score`
        .executableTarget(name: "kern-score", dependencies: ["KernCore"]),
    ]
)
