#!/usr/bin/env python3
"""Build the commonness gate: the words Kern may REQUIRE a player to know.

Two stages, because only one of them needs the frequency corpus:

  CORPUS STAGE (run with a frequency list as argv[1], rarely)
      hermitdave/FrequencyWords en_50k.txt -> Resources/Dictionary/CommonRaw.txt
      Top RANK_CAP source rows, a-z, length 3-15, in ENABLE, minus Exclusions.
      Rank order is the point: line number IS everyday-frequency rank.

  GATE STAGE (runs every time, from checked-in files only)
      CommonRaw.txt -> Common.txt AND the KernCore bundled copy.

CommonRaw.txt is checked in so the gate stage — the half that actually decides
what the game says — rebuilds on any machine without re-fetching the corpus.

WHAT THE GATE REMOVES, and why each rule exists:

  1. Anything the shipped dictionary no longer accepts (Undefined.txt,
     ForeignInflections.txt, Exclusions.txt). The game may not suggest a word
     it would reject.

  2. Proper nouns (ProperNouns.txt). An OpenSubtitles corpus is 60% dialogue,
     so it is thick with PARIS, JERRY and MONSIEUR. They stay playable; a
     crossword slot just never demands a surname.

  3. Short words past a rank cap (SHORT_RANK_CAP). Measured over the raw list,
     the share of three-letter entries that are junk climbs from 2.3% inside
     rank 2,000 to 24.3% past rank 17,000 — MAS, MIS, RES, ORA, NOS, LIS, SIC,
     ARF. Longer words hold up: a rare seven-letter word still reads as a word.
     So the cap is on length, not on rank overall, which is where the junk
     actually lives.

The gate governs only what the game REQUIRES or SUGGESTS — wheel crossword
placements, hints, nudges. Acceptance is the DAWG and stays broader.
"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICT = os.path.join(ROOT, "Resources/Dictionary")
SRC_ENABLE = os.path.join(DICT, "enable1.txt")
RAW = os.path.join(DICT, "CommonRaw.txt")
OUT = os.path.join(DICT, "Common.txt")
OUT_BUNDLE = os.path.join(ROOT, "KernCore/Sources/KernCore/Resources/common.txt")

RANK_CAP = 30_000
MIN_LEN, MAX_LEN = 3, 15

# Everyday-frequency rank (line number in CommonRaw.txt) past which a word of
# this length is more likely corpus noise than vocabulary. Lengths absent from
# the table are uncapped.
SHORT_RANK_CAP = {3: 12_000, 4: 18_000}


def load_list(name, comments=True):
    path = os.path.join(DICT, name)
    if not os.path.exists(path):
        return set()
    with open(path) as f:
        return {w.strip().lower() for w in f
                if w.strip() and not (comments and w.startswith("#"))}


def corpus_stage(freq_path):
    """Frequency corpus -> CommonRaw.txt. Only run when the corpus changes."""
    enable = {w.strip().lower() for w in open(SRC_ENABLE) if w.strip()}
    excluded = load_list("Exclusions.txt")
    kept, seen = [], set()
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
    with open(RAW, "w") as f:
        f.write("\n".join(kept) + "\n")
    print(f"corpus stage: {len(kept)} ranked words (from top {RANK_CAP} rows) -> CommonRaw.txt")


def gate_stage():
    """CommonRaw.txt -> Common.txt. The half that decides what the game says."""
    raw = [w.strip().lower() for w in open(RAW) if w.strip()]
    unplayable = load_list("Undefined.txt") | load_list("ForeignInflections.txt") \
        | load_list("Exclusions.txt")
    proper = load_list("ProperNouns.txt")

    kept, cut = [], {"unplayable": [], "proper noun": [], "short and rare": []}
    for rank, word in enumerate(raw):
        if word in unplayable:
            cut["unplayable"].append(word)
        elif word in proper:
            cut["proper noun"].append(word)
        elif rank >= SHORT_RANK_CAP.get(len(word), RANK_CAP):
            cut["short and rare"].append(word)
        else:
            kept.append(word)

    for path in (OUT, OUT_BUNDLE):
        with open(path, "w") as f:
            f.write("\n".join(kept) + "\n")

    dropped = sum(len(v) for v in cut.values())
    print(f"gate stage: {len(kept)} common words ({dropped} removed of {len(raw)})")
    for reason, words in cut.items():
        print(f"  {reason:14s} {len(words):5d}   e.g. {' '.join(words[:12])}")
    by_len = {}
    for w in kept:
        by_len[len(w)] = by_len.get(len(w), 0) + 1
    print("  by length:", " ".join(f"{l}:{by_len.get(l, 0)}" for l in range(3, 9)))

    # The game may never require what a player cannot look up, and must still
    # be able to require ordinary words.
    for probe in ["edh", "aal", "ait", "cwm", "qat", "uns", "oxes", "bani",
                  "mas", "res", "ora", "als", "ems", "paris"]:
        assert probe not in kept, f"{probe} leaked into the common list"
    for probe in ["rain", "ocean", "the", "banning", "oxen", "pesos", "banks"]:
        assert probe in kept, f"{probe} should still be requirable"
    print("  probes: arcana absent, everyday words present ✓")


if __name__ == "__main__":
    if len(sys.argv) > 1:
        corpus_stage(sys.argv[1])
    gate_stage()
