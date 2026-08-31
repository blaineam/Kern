import Foundation

extension WordDictionary {
    /// Depth-first enumeration of every word in the DAWG within a length band.
    /// One pass over ~120k nodes — cheap enough to run per generation, and the
    /// only ordering it guarantees is determinism (DAWG order), which is all
    /// the seeded reservoir samplers need.
    public func enumerateWords(minLength: Int, maxLength: Int, _ body: (String) -> Void) {
        var letters = [UInt8]()
        letters.reserveCapacity(maxLength)

        func walk(_ cursor: Cursor) {
            guard letters.count < maxLength else { return }
            for letter in UInt8(0)...25 {
                guard let next = advance(cursor, letter: letter) else { continue }
                letters.append(letter + 97)
                if next.isWord, letters.count >= minLength {
                    body(String(decoding: letters, as: UTF8.self))
                }
                walk(next)
                letters.removeLast()
            }
        }
        walk(rootCursor)
    }

    /// All words buildable from a letter multiset (wheel solving). A letter may
    /// be used at most as many times as it appears in `letters`.
    public func words(fromLetters letters: [Character], minLength: Int = 3) -> Set<String> {
        var counts = [Int](repeating: 0, count: 26)
        for ch in letters {
            guard let a = ch.asciiValue, a >= 97, a <= 122 else { continue }
            counts[Int(a - 97)] += 1
        }
        var found = Set<String>()
        var stack = [UInt8]()

        func walk(_ cursor: Cursor) {
            for letter in 0..<26 where counts[letter] > 0 {
                guard let next = advance(cursor, letter: UInt8(letter)) else { continue }
                counts[letter] -= 1
                stack.append(UInt8(letter) + 97)
                if next.isWord, stack.count >= minLength {
                    found.insert(String(decoding: stack, as: UTF8.self))
                }
                walk(next)
                stack.removeLast()
                counts[letter] += 1
            }
        }
        walk(rootCursor)
        return found
    }
}
