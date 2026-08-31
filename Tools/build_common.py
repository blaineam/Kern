#!/usr/bin/env python3
"""Build the commonness gate: the words Kern may REQUIRE a player to know.

Acceptance stays broad (the full ENABLE-minus-exclusions DAWG — finding QAT
still scores). This list only gates what generators and assists put in front
of players: wheel crossword placements, hints, nudges. Without it,
alphabetically-sorted candidates surface Scrabble arcana (EDH, AAL, AIT) that
casual players rightly read as nonsense.

Input:  a frequency-ranked word list (hermitdave/FrequencyWords en_50k.txt,
        MIT-licensed; pass its path as argv[1])
Output: Resources/Dictionary/Common.txt AND the KernCore bundled copy —
        one word per line, MOST COMMON FIRST (rank order is meaningful:
        generators prefer earlier words).

Filters: a-z only, length 3-15, must be in ENABLE, must survive
Exclusions.txt (the family-friendly rule applies doubly to words the game
itself suggests), capped at the top RANK_CAP source rows.
"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_ENABLE = os.path.join(ROOT, "Resources/Dictionary/enable1.txt")
SRC_EXCL = os.path.join(ROOT, "Resources/Dictionary/Exclusions.txt")
OUT = os.path.join(ROOT, "Resources/Dictionary/Common.txt")
OUT_BUNDLE = os.path.join(ROOT, "KernCore/Sources/KernCore/Resources/common.txt")

RANK_CAP = 30_000
MIN_LEN, MAX_LEN = 3, 15


def main():
    freq_path = sys.argv[1]
    enable = {w.strip().lower() for w in open(SRC_ENABLE) if w.strip()}
    excluded = {w.strip().lower() for w in open(SRC_EXCL)
                if w.strip() and not w.startswith("#")}

    kept = []
    seen = set()
    for rank, line in enumerate(open(freq_path)):
        if rank >= RANK_CAP:
            break
        word = line.split()[0].strip().lower()
        if not (MIN_LEN <= len(word) <= MAX_LEN and word.isalpha() and word.isascii()):
            continue
        if word in seen or word not in enable or word in excluded:
            continue
        seen.add(word)
        kept.append(word)

    for path in (OUT, OUT_BUNDLE):
        with open(path, "w") as f:
            f.write("\n".join(kept) + "\n")
    by_len = {}
    for w in kept:
        by_len[len(w)] = by_len.get(len(w), 0) + 1
    print(f"common words: {len(kept)} (from top {RANK_CAP} ranks)")
    print("  by length:", " ".join(f"{l}:{by_len.get(l, 0)}" for l in range(3, 9)))
    for probe in ["edh", "aal", "ait", "cwm", "qat"]:
        assert probe not in seen, f"{probe} leaked into the common list"
    print("  arcana check: edh/aal/ait/cwm/qat all absent ✓")


if __name__ == "__main__":
    main()
