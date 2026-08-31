#!/usr/bin/env python3
"""Validate world resonance lists against the compiled dictionary.

Every resonance word must be playable (present in kern.dawg) — a word the world
reacts to but the player can never submit is dead content. Run after
build_dictionary.py. With --prune, unplayable entries are removed in place
(comments and rare-tier '*' markers preserved) and reported.
"""
import os, sys, glob

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_dictionary import Reader, OUT as DAWG_PATH  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORLDS = os.path.join(ROOT, "KernCore/Sources/KernCore/Resources/Worlds")
PRUNE = "--prune" in sys.argv

reader = Reader(DAWG_PATH)
total = kept = 0
problems = {}
for path in sorted(glob.glob(os.path.join(WORLDS, "*.resonance.txt"))):
    lines = open(path).read().splitlines()
    out, missing, count = [], [], 0
    seen = set()
    for line in lines:
        s = line.strip()
        if not s or s.startswith("#"):
            out.append(line)
            continue
        word = s.lstrip("*").lower()
        if word in seen:
            missing.append(word + " (duplicate)")
            continue
        seen.add(word)
        total += 1
        if reader.contains(word):
            out.append(line)
            count += 1
        else:
            missing.append(word)
    kept += count
    name = os.path.basename(path).split(".")[0]
    rare = sum(1 for line in out if line.strip().startswith("*"))
    print(f"{name:10s} {count:3d} playable ({rare} rare)" + (f" | dropped: {', '.join(missing)}" if missing else ""))
    if missing:
        problems[name] = missing
        if PRUNE:
            open(path, "w").write("\n".join(out) + "\n")

print(f"\n{kept}/{total} resonance words playable" + (" — pruned" if PRUNE and problems else ""))
sys.exit(0 if (PRUNE or not problems) else 1)
