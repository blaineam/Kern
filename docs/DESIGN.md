# Kern — design

**A word game about handling letters with care.** Three ways to play, one fair leaderboard,
living worlds that react to the words you find.

## The name

*Kerning* is the typographer's craft of adjusting space between letter pairs until a word sits
perfectly — the most obsessive, invisible detail in type. The canonical in-joke: bad kerning
turns "kerning" into "keming" (squeeze the r and n and they read as an m). A word game named
Kern promises letter-level care, and every type nerd smirks on sight.

- **Display name (device):** Kern
- **App Store name:** Kern — Word Puzzles (exact name "Kern" is taken by a non-game; the suffix
  pattern matches Blip Stats → Blip)
- **Bundle id:** com.blainemiller.Kern
- **Name safety (checked 2026-08-30, iTunes Search API):** zero games contain "kern"; nearest
  neighbors are Bakersfield radio and county apps. Every runner-up candidate had a direct genre
  collision (Spindle – A word chain puzzle, WordLoom: Word Search Puzzles, Serif – Word Battle,
  LIGATURE: Type Merge). "Keming" is entirely unclaimed — reserved here as an achievement.

## Pillars

1. **Privacy** — zero data collection, fully offline, no third-party SDKs. Nutrition label:
   Data Not Collected. Network touchpoints: Game Center (system-managed) and the opt-in
   *Play with friends* relay (see [How Kern works](HOW-IT-WORKS.md); forwards a chosen display name and scores between
   players in one lobby, stores nothing).
2. **Fairness** — one normalized score system; no theme, level, or mode choice can buy points.
3. **Immersion** — themes are *worlds*, not palettes, and the world plays back.
4. **Craft** — typography-grade polish in animation, sound, and layout. Was a flat $4.99 with no IAP; now free with optional world packs (see WORLD-PACKS.md), scenery only, nothing that buys points.

## Modes (all three at 1.0)

### Wheel
A mini crossword grid above, a letter wheel below (6–7 letters). Swipe chains through wheel
letters to spell words; valid grid words fill into the crossword; valid non-grid words bank as
**bonus words**. Puzzle complete when the grid fills. Par = grid words + solver-counted bonus pool.

### Search
Classic word search: seeded letter grid with placed words (straight lines, 8 directions);
drag to highlight. Par = placed word list; hidden **bonus finds** (unplaced valid words that
happen to appear) count toward flourishes, not score, to keep par exact.

### Chain
Boggle-style: 4×4 (later 5×5 at higher levels) letter grid; drag any path through **adjacent**
tiles (diagonals count, each tile once per word) and release to submit. No placed words — you
build your own. Par = solver enumeration of all findable words, point-weighted.

## Daily Kern + free play

- **Daily Kern**: one seeded puzzle per mode per day — seed = SHA-256 of "kern.<mode>.<yyyy-MM-dd>",
  so the whole world gets the same boards **with no server**. First completion per mode scores to
  the daily leaderboards.
- **Free play**: endless seeded puzzles, any mode/world/level. Feeds all-time totals,
  achievements, and streak flourishes — never daily boards.

## Fair scoring (the differentiator)

Every puzzle carries a solver-computed **par** at generation time.

```
quality  = earnedPoints / parPoints            // 0.0 … 1.0, mode-specific point weights
parTime  = 30 + 18 * parWords                  // warm-up + a flat allowance per find
speed    = clamp((parTime - elapsed) / parTime, 0, 1)
score    = round(10000 * quality) + round(1000 * speed * quality) // max 11,000
```

- Identical formula and caps across all three modes → cross-mode comparability.
- **Generator changes are part of the daily contract**: after launch, any change to a
  generator's output must be date-gated (old algorithm before the cutover date, new after),
  or mixed app versions would disagree about "today's board".
- **Quality is counted in points; the clock is counted in finds.** parTime derives from
  `parWords` — how many words par actually asks a player to find — not from par's point value.
  A point is not a unit of player time and it does not mean the same thing in two modes: Wheel's
  par is seven crossword slots worth ~12 points, Chain's is ~49 points banked over ~43 short
  finds. Pricing the clock in points gave Wheel 15.3 seconds a word and Chain 6.7, and Chain's
  speed bonus became unreachable — 96% of competent Chain runs scored exactly 10,000. Per-word
  the three modes now sit at 22.3 / 21.8 / 19.0 seconds. Each puzzle declares its own `parWords`:
  Wheel and Search count placements; Chain counts the finds it takes to bank par, in the order
  the hint system already treats as findable.
- **The clock only runs while the board is in front of the player.** `elapsed` is not
  `finish − start`: it is the sum of the play segments, banked by `PlayClock` (KernCore) and
  read through the one accessor — `GameSession.elapsed` — that scoring, `Progress`'s best-time
  record, the completion card and the mid-game snapshot all share. Leaving `.active` pauses,
  `.inactive` included: that phase is both the notification-shade peek and the one iOS
  snapshots for the app switcher, so hiding the board there keeps a backgrounded game from
  becoming a frozen, studyable copy of the grid. Navigating off the board pauses too; returning
  resumes. The player may also pause by hand, and only Resume clears that one — coming back
  from the app switcher does not.
- **Pausing can never buy a score.** It only ever *removes* seconds from a running total, so a
  paused run scores exactly what the same playing time scores continuously and can never reach
  higher. The other half of that promise is the pause screen's: it hides the board outright
  (opacity, hit-testing and VoiceOver all off) and stands the hint button down, so a stopped
  clock buys thinking time about nothing.
- `kern-score` (sibling of `kern-variety`) measures all of this: words to par, seconds per word,
  and where finished scores land per mode. Re-run it before touching any constant in `Scoring`.
- Worlds, levels, and cosmetics NEVER enter the formula. Reactivity is cosmetic by law.
- Daily Combined leaderboard = sum of the day's three mode scores (max 33,000).

## Worlds (themes)

Environments people want to sit in — each one a complete audiovisual place:

**Ocean, Sunset, Forest, Desert, Library, Park, River** at 1.0, plus **Print Shop** as the
type-nerd nod (letterpress tiles, ink smell implied). Five **seasonal worlds** join
automatically on the player's calendar — pure date math, so daily rotation stays identical
worldwide: **Autumn** (Sep 22 – Nov 30), **Halloween** (Oct 15 – Nov 1), **Harvest**
(Nov 15 – Nov 30), **Snowfall** (Dec 1 – 26), **Midnight** (Dec 27 – Jan 7, New Year's).
Each world defines, in one `World` spec:

- palette tokens (board, tiles, ink, accents — light + dark variants)
- tile material (glass, driftwood, paper, sandstone, leather…)
- background scene: 2–3 parallax layers + ambient motion (waves, drifting clouds, falling
  leaves, dust motes, page flutter)
- particle vocabulary (bubbles, fireflies, pollen, embers, dust, sparkles)
- generative music recipe (see Music)
- **resonance list**: ~150–400 curated words that *belong* to the world (Ocean: coral, tide,
  whale…; Library: folio, quire, index…), tiered common → rare
- flourish set: signature reactions, tiered

## The reactive world

The board is alive and responds to play — magnitude scales with the word:

- **Any valid word** → ripple through tiles + a world pulse sized by length/rarity
  (3-letter: a shimmer; 8-letter: the sky changes for a beat).
- **Streaks** → the world accumulates energy: Ocean swell rises, Forest edges toward dusk and
  fireflies wake, Sunset deepens, Print Shop presses speed up.
- **Resonant words** (word ∈ world's resonance list) → signature flourish: whale breach
  silhouette in Ocean, stag crossing in Forest, shooting star at Sunset, a stamped colophon in
  Print Shop. Rare-tier resonance = bigger set piece.
- Resonance feeds **collection achievements** (per-world tracks) and a per-world journal of
  found resonant words — never score.

## Generative music

No looping tracks — every session composes itself (AVAudioEngine, all synthesized/sampled
in-bundle, offline):

- Per-world recipe: scale/mode (Ocean: pentatonic + low pad; Desert: hijaz-ish; Library:
  muted felt piano; Print Shop: rhythmic mechanical percussion), tempo range, instrument voices.
- **Letter selection** walks up the world's scale (swipe length = melodic contour); **valid
  word** resolves a chord voiced by word length; **resonance** adds the world's signature
  instrument flourish.
- Streak energy drives texture density and tempo within the recipe's range.
- Ambient bed + SFX honor the silent switch; "mix with other audio" toggle in settings.

## Tutorial

Interactive, not a slideshow: first launch walks one scripted puzzle per mode with spotlight
masking, a guide hand tracing the first swipe, and reactive callouts ("that ripple? the world
heard you"). Skippable anytime, replayable from Settings → How to play.

## Game Center

- Leaderboards (recurring daily + classic all-time):
  - `daily.combined` (the headline board), `daily.wheel`, `daily.search`, `daily.chain`
  - `alltime.ems` — lifetime points (the internal id keeps the em joke — an em is type's
    unit of measure — but the UI says **points**: playtesting read EMS as paramedics)
- Fun presentation: custom in-app leaderboard UI (podium art, world-themed frames) reading
  GKLeaderboard data, with the system sheet one tap away. GKAccessPoint hidden (custom entry).
- Achievements (artwork = letterpress-block/ink-stamp art, uploaded as ASC metadata like Zap —
  never in-binary; see Zap generator flip gotcha):
  - **Keming** — play a word containing consecutive "rn" (the joke, canonized)
  - **First Ligature** — first daily combined completed
  - **Em Dash** — an 8+ letter word · **Full Bleed** — 100% of par in any daily
  - **Uppercase** — top-100 daily finish · **Font of Knowledge** — 1,000 lifetime words
  - Per-world resonance tracks: **Deep Current** (Ocean 50), **Old Growth** (Forest 50),
    **Golden Hour** (Sunset 50), **Dune Walker** (Desert 50), **Card Catalog** (Library 50),
    **Perennial** (Park 50), **Meander** (River 50), **Galley Proof** (Print Shop 50)
  - Streak: **Widow** (lose a 7-day streak by one day — sympathy badge) / **Leading** (30-day)

## Screenshot / demo stub mode

Launch-argument driven, deterministic, honest (real UI, curated state — house rule: PII-free
demo mode; no faked composites):

- `-kern.demoSeed <n>` — seeds generators + world energy states
- `-kern.demoScene <name>` — jumps to a staged scene: `wheel-midsolve-ocean`,
  `search-forest`, `chain-sunset`, `leaderboard`, `worlds`, `tutorial`, `achievements`
- Demo leaderboard renders local canned entries (clearly first-party names) since GC can't be
  stubbed; all worlds unlocked; time frozen for stable captures.
- Monkey-capture across iPhone 6.9" + iPad 13" via `Tools/capture_screenshots.sh` +
  `.local-screenshots.conf` + Monkr frames → ASC upload (house pipeline).
- iMessage-extension screenshots (when multiplayer lands) are manual by nature — flagged in
  the pipeline config as a hand-captured set.

## Platforms, windows, offline

- iOS + iPadOS universal, one target; all orientations including iPad landscape from day one.
- Layout adapts to Split View / Slide Over / Stage Manager: board scales, wheel re-anchors,
  panels collapse — size-class driven, tested at narrow widths.
- Wide landscape canvases (unfolded iPhone Duo, iPad sideways, phone on its side) split into two
  columns — information left, the thing you touch right — decided by `PlayLayout.isWide(size)`
  from the size the screen is given, not the size class (the Duo's inner panel, a Mac window and
  an iPad in Split View all report `.regular`). Verified on the two-simulator Duo rig,
  `Tools/capture_duo.sh`.
- 100% offline: dictionary, generation, scoring, worlds, music all local. GC syncs
  opportunistically when signed in; the game never requires it.

## Dictionary

- Base: ENABLE word list (public domain) compiled at build time into a DAWG binary
  (`Tools/build-dictionary`); acceptance = ENABLE minus a curated exclusion list (slurs);
  generation additionally avoids seeding offensive-adjacent boards.
- Per-world resonance lists curated in-repo as plain text (reviewable, diffable).
- Gameplay is English by design; UI localizes to the Big 8 via `Localizable.xcstrings` (house
  standard). One shared dictionary is also what keeps the global daily leaderboard one
  competition.

## Privacy & compliance

- Data Not Collected across the board; no analytics, no crash SDKs, no network calls in app
  code; `ITSAppUsesNonExemptEncryption = NO`; no ATT, no tracking, nothing to disclose.
- MillerKit for the About/support surface; funding row auto-hides in MAS builds (receipt
  detection); **no supportURL row** (opt-in reserved for Haven/Blip/Glint).

## Pricing & availability

- **$4.99 flat, no IAP, no subscriptions.**
- Territories per store policy: **exclude EU** (non-trader DSA posture for paid apps),
  **exclude France** (everywhere rule), **exclude China**. Encoded in
  `appstore-metadata.md → ## availability` for rocket territories.

## Accessibility rule (colorblind-safe by construction)

Game state never signals by color alone: selection, found-word, and resonance cues always pair
color with a stroke, shape, or pattern change (selected tiles gain a drawn border + lift;
found grid words gain a strikethrough band; resonance pulses ring, not just tint). A **High
Contrast Tiles** toggle in Settings strengthens all three. This is a build rule for every
gameplay surface, not a later retrofit.

## Roadmap after 1.0

1. **1.1 — Challenges**: Game Center score challenges (async "beat my 812 on today's Chain") —
   confirmed direction.
2. Ideas parking lot: Mac (Designed for iPad vs native), more seasonal windows, iMessage duels
   (**not sold on it — parked**, revisit only with evidence people want it; would need
   hand-made ASC screenshots), per-language gameplay dictionaries (**deliberately parked** —
   UI ships in the Big 8, but localized word lists are heavy and the audience case is
   unproven; global daily fairness also favors one shared dictionary).

## Tech shape (to be finalized against sibling-repo conventions)

- SwiftUI app, XcodeGen project, MillerKit remote pin, house strip-xattrs phase, warnings as
  errors, CI + cut-release/apple-store pipeline shape from the game family.
- Worlds render with SwiftUI Canvas + TimelineView (parallax layers + particles); evaluate
  SpriteKit only if Canvas can't hold 60fps on the heaviest flourish.
- Core packages (in-repo folders, single target to start): `KernKit` (dictionary DAWG, seeded
  generators, solvers, par + scoring), `Worlds` (specs + scenes + particles), `Music`
  (generative engine), `Game` (mode UIs), `Meta` (tutorial, leaderboards UI, achievements,
  settings, MillerKit about).
