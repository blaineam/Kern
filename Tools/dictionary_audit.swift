#!/usr/bin/env swift
// Audit every ENABLE word against the dictionary that ships on the player's
// device, and write the two exclusion lists the build tools consume.
//
//   swift Tools/dictionary_audit.swift
//
// Why this exists: Kern promised "real words" and delivered a Scrabble tile
// bag. ENABLE is a tournament word list — it is a list of legal PLAYS, not a
// list of words anyone can look up. A player who finds UNS or OXES taps the
// chip, gets nothing, and reasonably concludes the game made the word up.
//
// The only honest test of "can the player look this up" is to ask the same
// dictionary the player would ask. On macOS and iOS that is the New Oxford
// American Dictionary, reached through DCSCopyTextDefinition. Apple's
// dictionary text is NOT redistributed here: this tool only asks yes/no
// questions about it, and the files it writes are a subset of the
// public-domain ENABLE list.
//
// Outputs (both checked in, so the shipped dictionary rebuilds on any machine
// even without the dictionary asset — see Resources/Dictionary/PROVENANCE.txt):
//
//   Resources/Dictionary/Undefined.txt
//       ENABLE words the device dictionary has no entry for at all.
//
//   Resources/Dictionary/ForeignInflections.txt
//       ENABLE words whose ONLY entry is a foreign-currency or letter-name
//       inflection they cannot be derived from by English morphology — BANI
//       is "ban 2 … (plural bani) a monetary unit of Romania". Real in a
//       dictionary, useless in an English word game. The morphology test is
//       what keeps PESOS and BANNING, which are ordinary inflections of an
//       English headword.
//
//   Resources/Dictionary/ProperNouns.txt
//       Words whose only entry is a capitalized headword (PARIS, JERRY,
//       MONSIEUR) with no lowercase route. Gates suggestions only — these
//       stay playable, the game just never demands them.

import CoreServices
import Foundation

@_silgen_name("DCSCopyTextDefinition")
func DCSCopyTextDefinition(
    _ dictionary: AnyObject?, _ string: CFString, _ range: CFRange
) -> Unmanaged<CFString>?

/// The device dictionary's entry for `word`, or nil when it has none.
/// Inflections resolve to their headword ("banning" -> the "ban" entry), so a
/// nil here really does mean "nothing to show the player".
func definition(of word: String) -> String? {
    guard let result = DCSCopyTextDefinition(
        nil, word as CFString, CFRangeMake(0, word.utf16.count))
    else { return nil }
    return (result.takeRetainedValue() as String)
        .replacingOccurrences(of: "\n", with: " ")
}

/// The headword an entry opens with — the leading run of word characters,
/// minus the syllable dots NOAD prints ("o·cean").
func headword(of definition: String) -> String {
    var out = ""
    for character in definition {
        if character == "\u{00B7}" { continue }
        guard character.isLetter || character == "-" || character == "'" else { break }
        out.append(character)
    }
    return out
}

/// Can `word` be reached from `base` by ordinary English inflection or
/// derivation? Deliberately generous: this decides whether a dictionary entry
/// filed under another headword still explains the player's word, and a false
/// "yes" only means a word stays playable.
func derivable(_ word: String, from base: String) -> Bool {
    if word == base { return true }
    guard !base.isEmpty, !base.hasPrefix("-"), !base.hasSuffix("-") else { return false }
    var forms = Set<String>()
    for suffix in ["s", "es", "ed", "d", "ing", "er", "est", "r", "st",
                   "ly", "n", "en", "ren", "ness", "less", "ful", "able",
                   "ible", "ment", "ish", "ist", "ism", "al", "ies"] {
        forms.insert(base + suffix)
    }
    let stem = String(base.dropLast())
    if base.hasSuffix("e") {
        for suffix in ["ing", "ed", "er", "est", "y", "ion", "ation"] { forms.insert(stem + suffix) }
    }
    if base.hasSuffix("y") {
        for suffix in ["ies", "ied", "ier", "iest", "ily", "iness"] { forms.insert(stem + suffix) }
    }
    // Consonant doubling: ban -> banning, big -> bigger.
    let letters = Array(base)
    if letters.count >= 3, let last = letters.last,
       !"aeiouwxy".contains(last), "aeiou".contains(letters[letters.count - 2]),
       !"aeiou".contains(letters[letters.count - 3]) {
        for suffix in ["ed", "ing", "er", "est", "y"] { forms.insert(base + String(last) + suffix) }
    }
    if base.hasSuffix("man") { forms.insert(String(base.dropLast(3)) + "men") }
    if base.hasSuffix("fe") { forms.insert(String(base.dropLast(2)) + "ves") }
    else if base.hasSuffix("f") { forms.insert(stem + "ves") }
    return forms.contains(word)
}

/// The base forms `word` could plausibly be an inflection of — the inverse of
/// `derivable`, so a lowercase route can be found by lookup instead of by
/// scanning fifty thousand headwords per candidate.
func plausibleBases(of word: String) -> [String] {
    var bases = Set<String>()
    for suffix in ["s", "es", "ed", "d", "ing", "er", "est", "r", "st", "ly",
                   "n", "en", "ren", "ness", "less", "ful", "able", "ible",
                   "ment", "ish", "ist", "ism", "al", "ies", "ves", "men"]
    where word.count > suffix.count && word.hasSuffix(suffix) {
        let stem = String(word.dropLast(suffix.count))
        bases.insert(stem)
        bases.insert(stem + "e")
        bases.insert(stem + "y")
        if let last = stem.last, stem.dropLast().last == last { bases.insert(String(stem.dropLast())) }
        if suffix == "ies" || suffix == "ied" { bases.insert(stem + "y") }
        if suffix == "ves" { bases.insert(stem + "f"); bases.insert(stem + "fe") }
        if suffix == "men" { bases.insert(stem + "man") }
    }
    // Two-letter bases carry real weight here: GOD and GOES both reach their
    // lowercase route through GO, and NOAD answers both with a proper noun.
    return bases.filter { $0.count >= 2 }
}

/// Entries that gloss a foreign coin or an alphabet letter rather than an
/// English word. Matched against the dictionary's own wording, so this stays a
/// rule about a lexicographic class — not a hand-picked list of words.
let foreignGloss = try! NSRegularExpression(
    pattern: "(basic )?monetary unit of|letter of the ([A-Z][a-z]+ )?alphabet")

func hasForeignGloss(_ definition: String) -> Bool {
    // ORIGIN sections are etymology, not sense: LITRE traces back to a Sicilian
    // monetary unit and is still a perfectly ordinary word.
    let sense = definition.components(separatedBy: "ORIGIN").first ?? definition
    return foreignGloss.firstMatch(
        in: sense, range: NSRange(sense.startIndex..., in: sense)) != nil
}

// MARK: - Run

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let dictionary = root.appending(path: "Resources/Dictionary")
let words = try String(contentsOf: dictionary.appending(path: "enable1.txt"), encoding: .utf8)
    .split(separator: "\n")
    .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    .filter { !$0.isEmpty }

var undefined = [String]()
var foreign = [String]()
var properNouns = [String]()
var ownHeadword = Set<String>()
var pending = [(word: String, head: String)]()

for word in words {
    guard let entry = definition(of: word) else {
        undefined.append(word)
        continue
    }
    let head = headword(of: entry)
    if head == word {
        ownHeadword.insert(word)
        continue
    }
    if head.lowercased() != word, !derivable(word, from: head.lowercased()),
       hasForeignGloss(entry) {
        foreign.append(word)
        continue
    }
    pending.append((word, head))
}

// A capitalized headword is only proof of a proper noun once the word has no
// lowercase route: BANKS matches "Banks, Ernie" but is plainly the plural of
// bank, and HIGHER matches the Scottish exam but is plainly the comparative of
// high. Resolved in a second pass so every own-headword word is known.
for (word, head) in pending where head.lowercased() == word && head != word {
    let hasLowercaseRoute = plausibleBases(of: word)
        .contains { ownHeadword.contains($0) && derivable(word, from: $0) }
    if !hasLowercaseRoute { properNouns.append(word) }
}

for (name, list) in [("Undefined.txt", undefined),
                     ("ForeignInflections.txt", foreign),
                     ("ProperNouns.txt", properNouns)] {
    let header = """
        # Generated by Tools/dictionary_audit.swift — do not hand-edit.
        # \(list.count) words.

        """
    try (header + list.sorted().joined(separator: "\n") + "\n")
        .write(to: dictionary.appending(path: name), atomically: true, encoding: .utf8)
}

print("""
    audited \(words.count) ENABLE words against the device dictionary
      no entry at all      \(undefined.count)  -> Undefined.txt
      foreign inflection   \(foreign.count)  -> ForeignInflections.txt
      proper noun only     \(properNouns.count)  -> ProperNouns.txt
      own headword         \(ownHeadword.count)
    """)
