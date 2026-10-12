import CoreGraphics
import Testing
@testable import Kern

/// Which canvases get the two-column layout. The sizes are real ones, so a
/// future tweak to the thresholds has to answer for the devices it moves.
@Suite struct PlayLayoutTests {
    @Test("wide landscape canvases split into two columns", arguments: [
        ("iPhone Duo inner, unfolded", CGSize(width: 951, height: 669)),
        ("iPad Pro 13 landscape", CGSize(width: 1376, height: 1032)),
        ("iPhone 17 Pro Max landscape", CGSize(width: 956, height: 440)),
        ("Mac window, wide", CGSize(width: 1100, height: 700)),
    ])
    func wide(_ name: String, _ size: CGSize) {
        #expect(PlayLayout.isWide(size), "\(name) should be two columns")
    }

    @Test("tall or squarish canvases stay stacked", arguments: [
        ("iPhone Duo cover", CGSize(width: 466, height: 678)),
        ("iPhone 17 Pro Max portrait", CGSize(width: 440, height: 956)),
        ("iPad Pro 13 portrait", CGSize(width: 1032, height: 1376)),
        ("near-square Mac window", CGSize(width: 800, height: 700)),
        ("phone landscape with a sliver of height", CGSize(width: 800, height: 360)),
        ("narrow window", CGSize(width: 560, height: 400)),
    ])
    func stacked(_ name: String, _ size: CGSize) {
        #expect(!PlayLayout.isWide(size), "\(name) should stay stacked")
    }
}
