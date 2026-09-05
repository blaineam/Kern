# Changelog

All notable changes to Kern are documented here.

## [Next] — Unreleased

### Added
- **Define the last word you found, from the game-over screen.** Every mode ends on the same
  completion card, so the lookup lives there: one tap on "Define WORD" opens Apple's on-device
  dictionary, offline and private like the rest of the app.

### Changed
- **Word Search says how to look a word up.** Tapping a found word has always opened its
  definition, but the only hint was an eight-point book glyph at 60% opacity — the mode read as
  having no dictionary at all. The hint is now written out once a word has been found, and the
  glyph is legible.

## [1.0.0] — Unreleased

Kern is born: a word game about handling letters with care.

### Added
- **KernCore engine**: ENABLE-derived DAWG dictionary (168,455 words in 474 KB, round-trip
  verified), seeded deterministic daily generation (same boards worldwide, no server),
  solvers and par computation for all three modes, and the one fairness formula —
  quality-vs-par plus a capped speed bonus, identical across modes, worlds, and levels.
- **Three modes**: Wheel (letter wheel fills a mini crossword; bonus words bank), Search
  (hidden words drawn from the world's own vocabulary), Chain (build-your-own words through
  adjacent tiles, Boggle lineage, "qu" tile included).
- **Thirteen worlds**: eight evergreen (Ocean, Sunset, Forest, Desert, Library, Park, River,
  Print Shop) plus five seasonal that appear automatically on the calendar (Autumn, Halloween,
  Harvest, Snowfall, Midnight). Each carries its own palette, tile material, music identity,
  and a curated resonance vocabulary — 894 words, every one validated playable. Snowfall
  dresses for the season: a decorated tree with a twinkling star beside the cabin, and
  string lights along the eaves. Under Shuffle, every "Next puzzle" in free play moves on
  to a fresh world (a deliberately picked world still keeps its scene); wheel boards split
  their anchors between the world's vocabulary and the general pool, so a small seasonal
  list can't repeat the same few anchor words board after board; and Summer's vocabulary
  grew from 53 to 89 playable words.
- **App shell**: world-of-the-day home, world picker (seasonals surface in season),
  screenshot-route launch argument (`-KernLaunchRoute`), Game Center auth (mirror-only),
  MillerKit rating/about, generated app icon.
- **Scenery**: every world is a drawn place, not a gradient — parametric silhouette
  landscapes (ocean god rays + kelp + fish, a letterpress in the Print Shop, Midnight's
  11:56 clock over lit skylines…), cached paths, 60fps, calm behind the board.
- **Hints**: three per puzzle, no score penalty — the easiest unfound word's first
  tile/letter/cell wiggles with an accent ring (never motion alone).
- **Free play**: endless boards in any world, always available beside the daily; free
  scores feed lifetime Ems only, never the daily leaderboards.
- **Mid-game persistence**: sessions survive navigation, and dailies survive app
  relaunch — snapshotted on every found word and restored with each word re-verified.
- **Wheel on-ramp**: crosswords open with a bed of 3–4 letter words under one long
  anchor; par eases accordingly (five-seed regression test).
- **Separate audio dials**: music (ambient bed) and sound effects (word plucks, chords,
  shimmers) toggle independently.
- **Store presence**: hand-authored listings in English + the Big 8, framed App Store
  screenshots for iPhone and iPad captured by the in-repo pipeline and uploaded to ASC,
  19 Game Center items with letterpress artwork staged for release.
