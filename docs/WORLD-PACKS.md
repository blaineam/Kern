# World packs, free pick and Player Won

Status: packs released in 1.2.0; free app in 1.3.0 (not yet released). The release steps at the end are owner-gated.

## Model

- A **world** is scenery plus music. It never changes a word, rule, score or the daily board, so nothing paid can help anyone win. All three modes (Wheel, Search, Chain), the daily and its leaderboard, streaks, achievements and Play with friends are free in every world.
- **Free worlds:** Ocean, Sunset, Forest (all evergreen, so every day has a free world).
- **Five packs, $1.99 each, one-time non-consumable** (`com.blainemiller.Kern.pack.<slug>`, family shareable):

| Pack | Slug | Worlds |
|---|---|---|
| Open Air | `openair` | Desert, River, Park |
| The Study | `study` | Library, Print Shop |
| Fall | `fall` | Autumn, Halloween, Harvest |
| Winter | `winter` | Snowfall, Winter, Midnight |
| Bright Days | `brightdays` | Spring, Easter, Summer, Fourth of July |

- **Every World, $5.99, one-time non-consumable** (`com.blainemiller.Kern.allworlds`; owner, 2026-12-31): all five packs and every world added later, in Kern only. It is the first card and the first tile on the plans screen. While the free pick is unused a pack stays preselected, so the free pick is in view before anything is paid; after that Every World is preselected. It is not offered to someone who already has each pack on its own, and shows "Yours" to earlier buyers and plan members. A refund locks the worlds again.
- **One free pack of the player's choice**, claimed once and never changed (`FreePackClaim`): kept in the keychain (survives reinstall) and iCloud key-value storage (follows the player). No StoreKit product behind it. If either place holds a claim, the other is filled in from it and a second claim is refused.
- **Player Won** (subscription only) unlocks every pack while subscribed, through the shared `_shared/MillerSuite` package (`SuiteAccess`, Apple-signed receipts verified against the bundled Apple Root CA G3, shared with the owner's other apps by keychain group and CloudKit). Packs bought or claimed outright stay when it lapses. Kern sells Player Won and Ultimate (`SuiteProductID.sellable(in: .game)`): `com.blainemiller.Kern.suite.<tier>.<period>`.
- **Who keeps what** (owner, 2026-12-30): Kern was $4.99 up front and is free from 1.3.0. Anyone who first downloaded it before build `WorldAccess.firstFreeBuild` (51), or on a Mac before version `firstFreeVersion` (1.3.0), gets every world. Only production app transactions count (sandbox and TestFlight report "1.0"), and a verified answer is cached for good.
- **Seasonal worlds** still follow the calendar, for owners only: shuffle and the picker offer an owned seasonal world in its window. The world of the day (`WorldID.ofDay`) is calendar-only and is not touched, so every player's daily board and par-normalised score stay identical.

## Behaviour details

- Home: a locked world shows a lock and opens the pack sheet; Shuffle never lands on a world the player cannot use; a saved world that is no longer owned (refund, lapsed subscription) shows Ocean without forgetting the choice. Settings has a World Packs row.
- A daily whose world of the day is locked keeps its words (resonance and achievements are gameplay and unchanged) but shows the player's current free scenery instead.
- **Play with friends:** only the starter is checked, and only when a fresh race is created (the random world is drawn from the host's usable worlds). A daily race uses the day's world, never gated. Guests join and see any world the host sent; there is no gate on the receiving side.
- Accessibility is never paywalled; nothing in this change touches it.
- Every paywall carries the shared optional-support note (`SuiteCopy.supportNote`), translated in all nine locales (`scripts/add_pack_strings.py`; `scripts/check_xcstrings.py` fails if the catalog loses it).

## Code

`Kern/Store/`: `PackEntitlement.swift` (seam), `WorldPack.swift` (pure rules), `FreePackClaim.swift`, `WorldPackStore.swift` (StoreKit + cache + observable state), `PlayerWonAccess.swift` (MillerSuite wiring). `Kern/UI/Store/WorldPacksSheet.swift`. Tests: `KernTests/WorldPackTests.swift`. Local StoreKit config: `Kern.storekit` (subscription prices there are placeholders for local testing only).
UI tests run hermetic and unlocked (no App Store); `-KernUITestFree 1` shows the free app.

## Release checklist (owner-gated, not done)

1. Cutoff (decided by `SuiteGrandfather` in MillerSuite: first build or purchase date, `WorldAccess.freeSince`, which is never later than the day the price goes to free): `WorldAccess.firstFreeBuild` is 51, the first build after 1.2.3 (50). Builds sold at $4.99: 18, 34, 35 (1.0.0-1.1.1), 1, 2, 3 (1.1.2-1.1.4), 46, 48, 49, 50 (1.2.0-1.2.3). If anything else ships while the app is still paid, raise the cutoff and the check in `ci_scripts/ci_pre_xcodebuild.sh`.
2. Capabilities on the App ID: iCloud (CloudKit container `iCloud.com.blainemiller.suite`, and key-value storage) and the keychain group `com.blainemiller.suite`.
3. Xcode Cloud must resolve the local packages `../_shared/MillerSuite` and `../Tether/swift/TetherKit` (they live outside this repo).
4. Done 2026-12-12 with `scripts/asc-packs.mjs` (five packs at $1.99, Player Won and Ultimate subscriptions, review screenshot, notes, localizations; the review screenshot comes from `KERN_SCENE_SET=review Tools/capture_screenshots_hank.sh`). Still to do: store copy labels paid features (guideline 2.3.2).
5. Free release (1.3.0): submit with **manual release**, check the attached build is 51 or higher, and after approval set the price to free first, then release at once. In the other order, someone paying $4.99 for 1.3.0 would not be recognised.
