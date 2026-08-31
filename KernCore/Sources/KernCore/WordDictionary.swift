import Foundation

/// Reader for `kern.dawg` — the minimized DAWG compiled by Tools/build_dictionary.py.
///
/// Binary layout (little-endian):
///   "KDWG" | UInt32 version | UInt32 nodeCount | UInt32 rootIndex | nodes…
/// Node word: bits 0..4 letter (a=0), bit 5 isWordEnd, bit 6 isLastSibling,
/// bits 7..31 firstChildIndex (0 = leaf). Children are contiguous sibling runs.
public final class WordDictionary: Sendable {
    private let nodes: [UInt32]
    private let root: UInt32
    /// Everyday-frequency rank (0 = most common); absence marks Scrabble
    /// arcana the game may ACCEPT but must never REQUIRE or suggest.
    /// Immutable after init — the class stays honestly Sendable.
    private let commonRanks: [String: Int]

    public enum LoadError: Error { case missingResource, badFormat }

    /// Loads the compiled dictionary shipped inside KernCore's resource bundle.
    public convenience init() throws {
        guard let url = Bundle.module.url(forResource: "kern", withExtension: "dawg"),
              let commonURL = Bundle.module.url(forResource: "common", withExtension: "txt")
        else {
            throw LoadError.missingResource
        }
        try self.init(contentsOf: url, commonListURL: commonURL)
    }

    public func isCommon(_ word: String) -> Bool { commonRanks[word] != nil }

    public func commonRank(of word: String) -> Int? { commonRanks[word] }

    /// The commonness gate (see Tools/build_common.py): one word per line,
    /// most common first — line order IS the rank.
    private static func loadCommonList(from url: URL?) -> [String: Int] {
        guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else {
            return [:]
        }
        var ranks = [String: Int]()
        var rank = 0
        for line in text.split(separator: "\n") {
            let word = line.trimmingCharacters(in: .whitespaces)
            guard !word.isEmpty else { continue }
            ranks[word] = rank
            rank += 1
        }
        return ranks
    }

    public init(contentsOf url: URL, commonListURL: URL? = nil) throws {
        self.commonRanks = Self.loadCommonList(from: commonListURL)
        let data = try Data(contentsOf: url)
        guard data.count >= 16, data.prefix(4).elementsEqual("KDWG".utf8) else {
            throw LoadError.badFormat
        }
        let count = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 8, as: UInt32.self) }
        let rootIndex = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 12, as: UInt32.self) }
        guard data.count == 16 + Int(count) * 4, rootIndex < count else { throw LoadError.badFormat }
        var buffer = [UInt32](repeating: 0, count: Int(count))
        _ = buffer.withUnsafeMutableBytes { dest in
            data.copyBytes(to: dest, from: 16..<data.count)
        }
        self.nodes = buffer.map(UInt32.init(littleEndian:))
        self.root = rootIndex
    }

    // MARK: - Membership

    /// Whole-word lookup. Accepts lowercase a–z; anything else is not a word.
    public func contains(_ word: some StringProtocol) -> Bool {
        var run = root
        let scalars = Array(word.unicodeScalars)
        for (i, scalar) in scalars.enumerated() {
            guard scalar.value >= 97, scalar.value <= 122, run != 0 else { return false }
            let target = UInt32(scalar.value - 97)
            var index = run
            while true {
                let node = nodes[Int(index)]
                if node & 0x1F == target {
                    if i == scalars.count - 1 { return node & 0x20 != 0 }
                    run = node >> 7
                    break
                }
                if node & 0x40 != 0 { return false }
                index += 1
            }
        }
        return false
    }

    // MARK: - Prefix walking (solvers)

    /// Opaque cursor into the DAWG for incremental prefix walks. `root` starts at the top;
    /// `advance` returns nil when no word continues through that letter.
    public struct Cursor: Sendable, Equatable {
        let run: UInt32
        public let isWord: Bool
    }

    public var rootCursor: Cursor { Cursor(run: root, isWord: false) }

    /// Step the cursor by one letter (0 = 'a' … 25 = 'z').
    public func advance(_ cursor: Cursor, letter: UInt8) -> Cursor? {
        var index = cursor.run
        guard index != 0 else { return nil }
        while true {
            let node = nodes[Int(index)]
            if node & 0x1F == UInt32(letter) {
                return Cursor(run: node >> 7, isWord: node & 0x20 != 0)
            }
            if node & 0x40 != 0 { return nil }
            index += 1
        }
    }
}
