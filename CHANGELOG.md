# Changelog

All notable changes to Kern are documented here.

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
  and a curated resonance vocabulary — 894 words, every one validated playable.
- **App shell**: world-of-the-day home, world picker (seasonals surface in season),
  screenshot-route launch argument (`-KernLaunchRoute`), Game Center auth (mirror-only),
  MillerKit rating/about, generated app icon.
