# Changelog

All notable changes to Kern are documented here.

## [1.3.0]

### Security
- The app ships Apple's privacy manifest.
- Refunded plans and packs are recognised, and purchases are checked more strictly.

### Added
- **Every World:** one purchase that unlocks all five packs and every world added later. No subscription.

### Changed
- The pictures on the plans screen are no longer cut off at the edges.
- The gem that opens plans and packs now shows on every screen, and the note about optional paid features is translated again.
- **Packs and plans is one tap from the main screen.** Once you own something it becomes a small quiet icon in the same place.
- **The plans screen no longer waits forever** when the App Store does not answer: after a moment it says so and offers **Try again**, Restore stays usable, and prices are asked for before anything else.
- **A new screen for packs and plans**, drawn with the game's own pictures: the packs, the free pick, and Player Won or Ultimate with the price, terms, Restore and legal links always in view. The plans are offered by themselves after the first solved board, never over a result.
- **Kern is free to download.** Everyone who bought it, on any version, has every world unlocked automatically. The packs and Player Won stay optional; new players still pick one pack free. (Builds 1.2.0 to 1.2.3 had locked packs for people who had paid for the app after 1.2.0; they get everything too.)
- A verified buyer is never locked again by an offline, failed or TestFlight answer from the App Store.

### Fixed
- Settings has a Feedback & Support row for reporting a problem, separate from the rating row.
- The App Store review request can now appear. Launches were counted but a solved board never was, and nothing asked.
- Paywall support note no longer says "in his spare time" (matches the shared wording); the sellable-product test counts the Ultimate Lifetime id.

## [1.2.0]

### Added
- Ultimate Lifetime and offer codes in the Player Won sheet: when the store returns the one-time Ultimate Lifetime product, a card offers it (one payment, no subscription, unlocks every app and game in the Miller Suite and Player Won), and a Redeem offer code button opens Apple's own sheet so a gifted code can be claimed. Nothing changes for anyone who does not use them; the lifetime card stays hidden until the product exists in the store.
- App Review screenshot of the Ultimate Lifetime purchase is captured by a Soren suite (`review-shot`) from a StoreKit configuration or the DEBUG capture scene, and attached to the product in App Store Connect.
- **A pack store that shows you the worlds.** Every pack previews each of its worlds with the game's own scenery,
  locked worlds included, on letter tiles in Kern's look. Player Won plan cards show the yearly saving worked
  out from the real App Store prices. It has an iPad layout, supports Dynamic Type and VoiceOver, and its motion
  stops under Reduce Motion.
- **World packs, optional.** Ocean, Sunset and Forest stay free forever. The other fifteen worlds come in
  five themed packs ($1.99 each, bought once, yours on every device): Open Air, The Study, Fall, Winter
  and Bright Days. Worlds are scenery and music only: every mode, every puzzle, the daily leaderboard,
  streaks, achievements and Play with friends are free in every world. Everyone also gets one pack free,
  of their choice, to keep. Anyone who bought Kern before this update keeps every world. The Player Won
  subscription unlocks every pack while you subscribe. In Play with friends only the host needs a world;
  guests join and see it free. Localized in all nine languages.

## [1.1.4] — 2026-12-09

### Security
- Play with friends: other players' names and progress are now treated as untrusted. Names are
  cleaned (control and direction-override characters removed, length capped), progress numbers are
  clamped to plausible bounds, a duplicate player id can no longer crash the scoreboard, and a
  forged or echoed message can no longer overwrite your own live score.
- Play with friends: the lobby player list now shows the cleaned names too, names made only of
  invisible characters fall back to "Player", runs of combining marks are capped, an absurd round
  number from a hostile host is rejected (it could crash the next host), and progress from someone
  who is not in the lobby is ignored.

## [1.1.3]

### Added
- **Play with friends.** Host a lobby from the menu, share the link or QR code, and race the
  same puzzle — Wheel, Search or Chain, a fresh board or today's daily — with friends on
  iPhone or in any phone's browser, Android included. Everyone sees the same board and the
  same par, with a live scoreboard of par-normalized scores and a results card at the end.
  The host can start the next puzzle; if the host leaves, the next player takes over. A lost
  connection shows a clear message and the rest of Kern stays fully offline-capable. Races
  are free play: the daily leaderboard, streaks and achievements are untouched. Built on the
  open-source Tether relay; nothing is stored. Localized in all nine languages.

## [1.1.2] — 2026-10-12

### Changed
- **Optimized for iPhone Duo.** On a wide landscape canvas — the unfolded iPhone Duo's inner display, an
  iPad held sideways, a phone on its side — every screen now splits into two columns instead
  of a tall phone column floating in empty space. The menu keeps the wordmark and Game Center
  on the left and the three games on the right, with the whole theme row along the bottom
  (it used to fall below the fold, so the themes could not be reached at all). Wheel puts the
  crossword on the left and a larger wheel on the right; Search puts the progress and hidden
  words on the left and a full-height board on the right; Chain puts the score, the word being
  spelled and every word found on the left and a full-height board on the right. Portrait
  layouts are unchanged.

## [1.1.1] — 2026-09-23

### Fixed
- **The last English on localized screens.** The Define button on the puzzle-complete card and
  the Search tip that says a found word opens its definition were added after the last
  translation pass and never reached the String Catalog, so they read in English in all eight
  other languages. Both are translated now, along with the Define button's VoiceOver hint.

### Changed
- **The store listings say which language the puzzles are in.** Kern's word lists are English,
  and the listings in eight other languages never said so — a German reader had every reason
  to expect German words. Each listing now says plainly that the puzzles use English words and
  the menus and tutorials come in nine languages, and names the three modes the way the app
  does in that language (Rad, Suche, Kette) instead of in English.
- **Store screenshots in every language.** Every listing language had been showing the English
  screenshots. Each of the nine now has its own iPhone and iPad set, captured with the app and
  the simulator both running in that language.

## [1.1.0] — 2026-09-17

### Fixed
- **Kern fits whatever window you give it on the Mac.** On a Mac, Kern is an iPad app in a
  window you can drag to any shape, including shapes no iPad has. The menu was laid out to
  fill the height it was handed: dragged short, its buttons collided and the world picker
  went off the bottom edge with no way to reach it — the same for the pause card, the
  puzzle-complete card and the tutorial. A short window now gets a smaller wordmark and
  tighter spacing so the three games stay in reach without scrolling at all, and anything
  that still doesn't fit scrolls instead of being cut off.
- **The clock kept running when you weren't playing.** Your time is half of every score —
  10,000 for reaching par, up to 1,000 more for how fast you got there — and it was measured
  from the moment the board opened to the moment you finished. Wall clock, no exceptions. A
  phone call spent it. So did a notification you stopped to read, a locked screen, a walk to
  the kitchen, a trip out to the menu and back, and the eleven hours between closing the app on
  the bus and opening it again after dinner — an unfinished daily remembered how long ago it
  had started, so the whole evening went on your time. None of that is playing, and charging
  for it was never a rule; it was a bug, and it quietly cost points to exactly the players
  least able to avoid it. Kern now counts the seconds the board was actually in front of you
  and nothing else. Leaving the app stops the clock, coming back starts it, and a puzzle you
  left half-solved picks up the time you spent on it rather than the time that has passed.

### Added
- **Pause, with a screen that actually pauses.** There is a pause button beside the hint on
  every board, and it opens a card with Resume and Back to main menu. It hides the board
  completely — that is the point, not an oversight. Time is scored, so a pause that left the
  grid on screen would just be free thinking: stop the clock, solve the puzzle at leisure,
  resume and collect. Instead the clock stops and there is nothing to look at, which makes a
  pause worth exactly what it should be worth and no more. The game also pauses itself the
  moment it stops being the thing in front of you — a call, the notification shade, the app
  switcher, the home screen — and picks up again when you come back. A pause you asked for
  survives all of that: you get the board back when you tap Resume, not when iOS decides you
  are looking.

### Changed
- **Hints are readable, and the Wheel's now point at the crossword.** Both animations stepped a
  single dot along the word at about 200ms a letter and then vanished — gone before you had
  finished spelling it. Each letter now holds, the letters already traced stay lit so the whole
  word is on screen at once, and it rests for a beat before repeating. In Wheel the hint also
  lights the crossword slot the word fills, which it never did: it spelled letters on the wheel
  and left you to guess where they belonged. And a second hint no longer walks the same few
  letters — it moves to the next unsolved slot instead of always taking the shortest word.

### Changed
- **Chain's clock ran out before anyone could beat it.** Every mode is scored the same way —
  10,000 for reaching par, up to 1,000 more for how fast you got there — but the time you were
  given was worked out from par's *points*, and points are not what a player spends time on.
  Wheel's par is seven crossword slots worth about twelve points, so the old rule handed it
  fifteen seconds a word. Chain's par is forty-nine points, which you bank by finding roughly
  forty-three short words on a board that shows no word list at all: six and a half seconds
  each, for four straight minutes. Nobody plays like that, so Chain's speed bonus never paid,
  and 96% of competent Chain runs scored exactly 10,000 — the same number for a good game and a
  great one. The clock is now counted the way it is spent: thirty seconds to read a cold board,
  then eighteen seconds for every word par actually asks you to find. Chain's par time goes from
  about four minutes to about thirteen, which is what forty-three finds is worth, and a Chain run
  is finally scored on how it went — over 720 sampled boards, not one of them still stamps 10,000
  at any pace a person plays at. It is still one formula with one pair of numbers for every mode,
  world and level, and it is now the same deal everywhere: 19 to 22 seconds per word of par in
  all three modes, where the tightest mode used to get 6.7 and the loosest 20.9. Wheel gains time
  on every board. Search, whose eight hidden words were worth anywhere from 100 to 276 seconds
  depending only on how long they happened to be, gets one honest clock for the same eight words
  — a long word in a word search is the easy one to spot, not the hard one. Nothing in your
  record book changes: same points, same 11,000 ceiling, same "100% of par". The fix only opens
  the room above 10,000 that Chain could never reach.

- **A Q tile is a Q.** Chain shipped Boggle's Qu die, where one tile quietly spent two of a
  word's letters and printed as "QU". It reads as a bug, because it is a puzzle about the game's
  rules rather than about the word. Q now behaves like every other letter: QU words need the U
  that the same die also rolls, next to it. Chain boards and their pars shift accordingly.

### Added
- **Define the last word you found, from the game-over screen.** Every mode ends on the same
  completion card, so the lookup lives there: one tap on "Define WORD" opens Apple's on-device
  dictionary, offline and private like the rest of the app.

### Changed
- **Every word Kern accepts is now a word you can look up.** The dictionary was ENABLE, the
  Scrabble tournament list — a list of legal *plays*, not of words anyone can define. Asked
  the same dictionary an iPhone answers with, 48,599 of its 167,982 entries came back with
  nothing at all: UNS, OXES, AAL, GOX, ZEK. A player who found one, tapped it, and got an
  empty sheet was right to conclude the game had made it up. Those are gone, along with the 36
  words whose only entry is a foreign coin's plural — BANI is "ban²  *(plural bani)* a
  monetary unit of Romania", which is why it looked up as just "ban". What is left is 119,383
  words, and rarity was never the test: EDH, AIT, CWM and KHAT are as obscure as anything cut
  and all four stay playable, because tapping them gives you something back. One world word
  went with them (ROSEBUSH, which no dictionary carries as one word).
- **The game stops asking you to find words that aren't words.** The list it may *require* —
  crossword slots, hints, the nudge that wiggles a tile — came from film-subtitle frequency,
  which is thick with things that only look like vocabulary. It has lost 672 of them: 121 that
  no longer exist in the dictionary at all, 211 proper nouns (PARIS, JERRY, MONSIEUR — still
  playable, just never demanded), and 340 short words from the deep tail, where the junk turns
  out to live. Among three-letter entries the nonsense rate climbs from 2% inside rank 2,000 to
  24% past rank 17,000 — MAS, MIS, RES, ORA, ARF — while a rare seven-letter word still reads
  as a word, so the cap is on length, not on rank. Three-letter grid words are now median rank
  900 where they were 1,252, and the share of any grid word deeper than rank 8,000 falls from
  30% to 24%. The on-ramp survives: 462 three-letter words remain, and no board lost its short
  words.
- **Chain's Q tile says what it is.** The classic sixteen dice pair Q with U, because Q almost
  never appears without one — but the tile printed "QU", which reads as a typo, not as a rule.
  It now prints "Qu", the way Boggle has always printed it: one capital, one small letter, one
  tile carrying two. VoiceOver says "Q U, counts as two letters", and Chain's how-to-play card
  spells out the arithmetic — QUIT is four letters and three steps. Everyone gets that card
  once more, including players who dismissed it long ago.
- **Wheel crosswords are no longer a bed of three-letter words.** The grid filled from one
  list sorted shortest-first and then most-common-first, so every board came out the same
  shape — one long anchor over six three-letter words, always the friendliest ones the
  letters allowed. Across a 1,080-board sample, 84% of grid words were exactly three
  letters, a five-letter word never appeared at all, and "are" turned up on one board in
  six. The placer now asks for a length mix (a two-word short on-ramp, then a spread that
  leans four and five) and draws each word by weight against its everyday-frequency rank
  instead of taking the top of the list. Same sample: 31% threes, 33% fours, 19% fives,
  "are" on one board in sixteen, and 1,752 distinct words shown where 683 used to be
  recycled. Word familiarity holds at every length — the shift is the mix, not the
  vocabulary. Grid shape varies too: a repeated anchor no longer rebuilds the identical
  crossword, and the box stays inside the eleven cells the old layout already reached.
  Par rises with the longer words, from about 10 points a board to 12, which buys eight
  more seconds of par time.
- **An hour of free play stops circling the same forty words.** Every "Next puzzle" now
  steers away from the words of the last four boards, in Wheel and in Search. Over a
  sitting of twenty boards, a Wheel word that could appear on nine of them now appears on
  at most three, and a Search word on at most four instead of eleven; back-to-back repeats
  are gone. Daily and shared boards never consult this history, so the day's puzzle stays
  the same puzzle for everyone, everywhere, offline — pinned boards in the test suite prove
  it survives a fresh process.
- **Word Search says how to look a word up.** Tapping a found word has always opened its
  definition, but the only hint was an eight-point book glyph at 60% opacity — the mode read as
  having no dictionary at all. The hint is now written out once a word has been found, and the
  glyph is legible.

## [1.0.0]

Kern is born: a word game about handling letters with care.

### Added
- **KernCore engine**: ENABLE-derived DAWG dictionary (168,455 words in 474 KB, round-trip
  verified), seeded deterministic daily generation (same boards worldwide, no server),
  solvers and par computation for all three modes, and the one fairness formula —
  quality-vs-par plus a capped speed bonus, identical across modes, worlds, and levels.
- **Three modes**: Wheel (letter wheel fills a mini crossword; bonus words bank), Search
  (hidden words drawn from the world's own vocabulary), Chain (build-your-own words through
  adjacent tiles, Boggle lineage, "qu" tile included).
- **Eighteen worlds**: eight evergreen (Ocean, Sunset, Forest, Desert, Library, Park, River,
  Print Shop) plus ten seasonal that appear automatically on the calendar (Winter, Spring,
  Easter, Summer, Fourth of July, Autumn, Halloween, Harvest, Snowfall, Midnight). Each carries its own palette, tile material, music identity,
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
