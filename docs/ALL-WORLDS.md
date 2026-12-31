# Every World: the one-time unlock (1.3.0)

Owner, December 31, 2026: one purchase in Kern for every world, later ones included, $5.99 once. It goes in the same App Review submission as the rest of 1.3.0.

**State:** written without Xcode. The string check, the JSON files and the script's syntax pass. Nothing here has been compiled or run in a simulator yet.

## What it is

| | |
|---|---|
| Product ID | `com.blainemiller.Kern.allworlds` |
| Type | Non-consumable |
| Name | Every World |
| Price | $5.99 in the US, Apple's matching prices elsewhere |
| Sold in | The same countries as the five packs |
| Family Sharing | The same setting the five packs have in App Store Connect |
| Unlocks | All five packs and every world added later, in Kern only |

Five packs cost $9.95, or $7.96 for the four left after the free pick.

## How it behaves

- First card on the plans screen, first tile in the buy panel, above Player Won and Ultimate.
- While the free pick is unused, Winter stays selected, so "Keep Winter free" is in view before anything is paid. After that, Every World is selected.
- Opened from a locked world, that world's pack is selected and Every World sits beside it.
- Bought: everything opens, the screen closes, and the gem turns into the quiet outline. It holds offline and comes back with Restore. A refund locks the worlds again.
- Earlier buyers of the paid app and plan members see "Yours".
- Someone who already has all five packs one by one isn't offered it.

## Steps

1. Build this branch on GitHub or in the VM, never on the MacBook itself. Fix whatever the compiler finds.
2. Merge it into `paywall-wave` and raise the build number (54 doesn't have this).
3. Run the focused checks first: `WorldPackStoreTests`, `PurchaseFlowTests`, `WorldPackUITests`. Then the full run, once, on that commit.
4. Look at the plans screen on iPhone and iPad, in English and German: the new card shows all 15 panels whole, and the first tile's three lines fit.
5. Take the review screenshot: `ReviewShotUITests` now includes `review-com.blainemiller.Kern.allworlds`. The other purchases' screenshots show the old first screen without this card. Retake them from the same run.
6. App Store Connect, dry run and then for real. This touches nothing but the new product:

   ```
   node scripts/asc-packs.mjs --only allworlds
   node scripts/asc-packs.mjs --only allworlds --apply --shot <review-com.blainemiller.Kern.allworlds.png>
   ```

   It sets the name and description in nine languages, the review note, the countries, the price and the screenshot. Read the product back: $5.99, nine languages, Ready to Submit. The script creates it with Family Sharing off; if the packs have it on, turn it on here too.
7. Upload the store text again. One sentence about Every World is new in the description of all nine languages, and the review notes name it. No other store text changed.
8. TestFlight, Close group.
9. Submit once, manual release, with Every World, the five packs, Player Won, Ultimate and Ultimate Lifetime all attached. The app stays at $4.99 until Apple approves, then the price goes to free first, then it's released (docs/WORLD-PACKS.md, step 5).

## Files

- `Kern/Store/WorldPack.swift`, `WorldPackStore.swift`: the product and what it unlocks. Prices and purchases now go by product ID.
- `Kern/UI/Store/PaywallContent.swift`, `WorldPacksSheet.swift`: the card, the tile, the order.
- `Kern paywall.xcassets`: `Paywall-everyworld` and `Paywall-everyworld-wide`, made from the pack cards' own panels.
- `Localizable.xcstrings`: three new strings in eight languages, machine-written.
- `Kern.storekit`, `scripts/asc-packs.mjs`, `Tools/kern_scenes.py` (`packs-everyworld`).
- Tests: seven new in `WorldPackTests`, one in `PurchaseFlowTests`, one in `WorldPackUITests`.
