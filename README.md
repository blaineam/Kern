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
- `Kern/` — SwiftUI app: worlds (8 evergreen + 10 seasonal, calendar-automatic), gameplay,
  Game Center, generated music, MillerKit about/rating, and `Kern/Friends/` — cross-play
  races ("Play with friends") over TetherKit (`../Tether/swift/TetherKit`, local SPM path;
  see below).
- `KernUITests/` — XCUITest suite (scheme `KernUI`, Soren suites `ui-iphone` / `ui-ipad`). The
  app runs in a DEBUG-only `-UITestMode` (`Kern/App/UITestMode.swift`, compiled out of Release):
  wiped and seeded defaults, daily boards pinned to `-UITestDay`, Game Center stubbed, still
  scenery, and a submit field for Wheel/Chain words. The tests compute the same boards with
  KernCore, so they know every word. Each suite runs on its own simulator (`Kern UI …`, see
  `soren.config.mjs` for the one-time `simctl create`).
- `Tools/` — dictionary compiler (`build_dictionary.py`), commonness gate (`build_common.py`),
  device-dictionary audit (`dictionary_audit.swift` — decides what the game may accept at all;
  see `Resources/Dictionary/PROVENANCE.txt`), resonance validator, icon generator, screenshot
  capture (`capture_screenshots.sh` — dedicated simulators, simulator language set per locale,
  `CAP_LOCALES=big8` captures every scene in every listing language).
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

- Zero data collection, offline by default; Game Center is a mirror, never the source of
  truth. The one other network surface is **Play with friends**: it only connects when you
  host or join a lobby, through the open-source Tether relay (a free Cloudflare Worker that
  stores and logs nothing; it forwards a display name and word-count/score numbers between
  players in the room). Everything else works without it.
- Fairness is law: nothing cosmetic — worlds, seasons, reactions — may touch scoring.
- The clock only runs while you are playing. Losing focus and pausing both stop it, the pause
  screen hides the board so a stopped clock buys nothing, and no pattern of pauses can score
  what continuous play could not.
- Every word the game accepts is a word the player can look up. Rarity is fine; a word with
  no dictionary entry is not, however legal it is in Scrabble.
- The puzzles are English: every board comes from an English word list and only English words
  are accepted. The interface (`Kern/Resources/Localizable.xcstrings`) ships in nine languages,
  and the store listings say so rather than implying localized word lists.
- State never signals by color alone (colorblind-safe by construction).
- $4.99 flat. No IAP, no ads, no subscriptions.

## World packs

Three worlds free, fifteen in five optional $1.99 packs, one free pick, Player Won unlocks all; see [docs/WORLD-PACKS.md](docs/WORLD-PACKS.md).

## Play with friends (cross-play)

Host a lobby, share the link or QR, and everyone — iPhone, or any phone's browser, Android
included — races the SAME puzzle (mode + world + seed picked by the host; a fresh puzzle or
today's daily) with a live scoreboard of par-normalized scores. Free play only: a race never
touches the daily leaderboard, streaks or achievements.

- Wire format (shared with `Tether/web/public/kern/net.js`, documented in
  `Tether/swift/INTEGRATION.md`): `kn-start {round, mode, world, seed:"<u64>", daily}` from the
  host, `kn-prog {round, pts, n, done, ms}` from everyone. Each client scores
  `Scoring.score(pts, parPoints, parWords, ms/1000)` itself, so scoreboards agree.
- `Kern/Friends/`: `RaceMessage` (codec), `RaceSupport` (config, validation, standings),
  `RaceModel` (lobby + channel + session), `FriendsView` / `RaceViews` (UI). Tests:
  `KernTests/FriendsTests.swift`.
- Relay URL: Info.plist `KernTetherRelayURL` (debug builds also take `-KernRelayURL <url>`,
  e.g. a local `wrangler dev --port 8799`).
- GitHub runs lint, build, unit, qa and e2e on its Macs (`.github/pipeline.json`); by hand on a Mac: `node ../_shared/ci/pipeline/pipeline.mjs run [stage] [--full | --skip-tests]`.
- Xcode Cloud cannot resolve the `../Tether` path dependency; publish/vendor TetherKit or
  clone Tether in `ci_post_clone.sh` before cutting CI builds.

## License

Kern is free software under the [GNU AGPL, version 3 or later](LICENSE). Copyright (C) Blaine Miller.
The name, icon and artwork are not part of that license: see [TRADEMARKS.md](TRADEMARKS.md).
Third-party parts keep their own licenses: see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
Outside contributions need the [contributor agreement](CLA.md).
