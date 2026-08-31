import Foundation

/// The fairness contract: one formula, identical caps, across every mode, world,
/// and level. Nothing cosmetic may ever enter this file.
public enum Scoring {
    /// 10,000 + 1,000: a perfect, instant run scores 11,000. The ×10 scale
    /// (over the original 1,100 ceiling) exists for feel and finer speed
    /// resolution — the fairness properties are identical.
    public static let qualityMax = 10_000
    public static let speedBonusMax = 1_000

    /// Point value of a single word, shared by all modes (Boggle-lineage curve).
    public static func points(forLength length: Int) -> Int {
        switch length {
        case ..<3: return 0
        case 3, 4: return 1
        case 5: return 2
        case 6: return 3
        case 7: return 5
        default: return 11
        }
    }

    /// Par time grows with par size on the same curve everywhere: a harder board
    /// grants more time, so speed pressure is comparable across boards and modes.
    public static func parTime(forParPoints par: Int) -> TimeInterval {
        60 + Double(par) * 4
    }

    public static func score(earnedPoints: Int, parPoints: Int, elapsed: TimeInterval) -> Int {
        guard parPoints > 0 else { return 0 }
        let quality = min(1, max(0, Double(earnedPoints) / Double(parPoints)))
        let parTime = parTime(forParPoints: parPoints)
        let speed = min(1, max(0, (parTime - elapsed) / parTime))
        return Int((Double(qualityMax) * quality).rounded())
            + Int((Double(speedBonusMax) * speed * quality).rounded())
    }
}
