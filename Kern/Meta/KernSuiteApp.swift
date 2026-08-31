import Foundation
import MillerKit

extension SuiteApp {
    /// Declared locally until the App Store record exists; then this moves
    /// into MillerKit's SuiteRegistry games block (with the real appStoreID)
    /// and the pin bumps. No supportURL on purpose: funding links belong in
    /// the free apps, not one the player already paid for (Guideline 3.1.1).
    static let kern = SuiteApp(
        name: "Kern",
        appStoreID: "6806896106",
        pageURL: URL(string: "https://wemiller.com/apps/kern/")
    )
}
