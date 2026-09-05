# Kern

**A word game about handling letters with care.** Three modes — Wheel, Search, Chain — share
one par-normalized daily leaderboard, inside living worlds that react to the words you find.

*Kerning* is the typographer's craft of tightening the space between letter pairs until a word
sits right; done badly, "kerning" reads as "keming". This game is the joke, taken seriously.

## Shape

- `KernCore/` — pure-Swift engine (SPM): DAWG dictionary (119k words, 362 KB — every one of
  them defined by the dictionary on the player's device), seeded daily generation, per-mode
  solvers, par + fairness scoring, the play clock, worlds & resonance content. `swift test`
  runs 61 tests on macOS; `scripts/coverage-check.sh` ratchets ≥85% line coverage. The
  `kern-variety` target measures how repetitive generated boards are — length mix, most-repeated
  words, and what a twenty-board sitting feels like (`swift run --package-path KernCore
  kern-variety`; `--pin` reprints the boards the determinism test pins).
- `Kern/` — SwiftUI app: worlds (8 evergreen + 5 seasonal, calendar-automatic), gameplay,
  Game Center, generated music, MillerKit about/rating.
- `Tools/` — dictionary compiler (`build_dictionary.py`), commonness gate (`build_common.py`),
  device-dictionary audit (`dictionary_audit.swift` — decides what the game may accept at all;
  see `Resources/Dictionary/PROVENANCE.txt`), resonance validator, icon generator, screenshot
  capture.
- Design: [docs/DESIGN.md](docs/DESIGN.md).

## Build

```
brew install xcodegen
xcodegen generate
open Kern.xcodeproj
```

Building inside iCloud-synced Documents? Keep DerivedData outside the tree (the strip-xattrs
build phase handles the rest).

## Rules of the house

- Zero data collection, fully offline; Game Center is the only network surface and is a
  mirror, never the source of truth.
- Fairness is law: nothing cosmetic — worlds, seasons, reactions — may touch scoring.
- The clock only runs while you are playing. Losing focus and pausing both stop it, the pause
  screen hides the board so a stopped clock buys nothing, and no pattern of pauses can score
  what continuous play could not.
- Every word the game accepts is a word the player can look up. Rarity is fine; a word with
  no dictionary entry is not, however legal it is in Scrabble.
- State never signals by color alone (colorblind-safe by construction).
- $4.99 flat. No IAP, no ads, no subscriptions.
