# Security Audit

- **Last audit:** 2026-12-09 (AI-assisted, Claude, iterative loop)
- **Audited commit:** b27643d (main at audit start; invite-by-link/web race work in other sessions' uncommitted state not audited)
- **Result:** clean with accepted risks (2 passes); owner action pending
- **Method:** see AUDIT-PROMPT.md template (checklist + fix-until-clean loop). Static review only; no builds or tests run.

## Findings fixed
| # | Severity | Area | Summary | Fix commit |
|---|----------|------|---------|------------|
| 1 | Low | Multiplayer input | Peer display names unbounded and unfiltered (control/bidi characters); duplicate peer ids would trap in `Dictionary(uniqueKeysWithValues:)` | security: harden race input |
| 2 | Low | Multiplayer input | Peer progress (points/words/ms) accepted unbounded; a peer's message could overwrite our own entry | security: harden race input |
| 3 | Info | Repo hygiene | Compiled `Tools/__pycache__/*.pyc` was tracked (already in .gitignore) | security: harden race input |
| 4 | Low | Multiplayer input | Lobby roster showed raw (uncleaned) peer names with no line limit, bypassing finding 1; invisible-only names blanked a row; unbounded combining marks | security: close race rescan gaps |
| 5 | Low | Multiplayer input | Host-supplied round number accepted up to Int.max; `round + 1` traps when that guest later becomes host (remote crash) | security: close race rescan gaps |
| 6 | Info | Multiplayer input | Progress from ids not in the lobby created ghost scoreboard rows | security: close race rescan gaps |

## Accepted risks (do not re-raise)
- No backend or accounts; local defaults are not tamper-proof (own-device cheating).
- Race scores are client-reported par-normalized values between friends; a modified client can claim any score. Races are free play and do not touch leaderboards.
- `ScreenshotMode` launch flags ship in release builds; they need local launch-argument access and are side-effect free.
- `kern://` scheme is registered but has no handler (inert).
- `brew install xcodegen` unpinned in Xcode Cloud post-clone (build-time only, no secrets).

## Owner action required
- TetherKit is consumed via local path `../Tether/swift/TetherKit` and the relay is a separate repo: audit relay-side name/message size limits and rate limits there (the app assumes the relay enforces 40 msg/s).
- No secrets found in tree or history (checked key/token patterns, key file types, deleted files).

## History
| Date | Commit | Passes | Result |
|------|--------|--------|--------|
| 2026-12-09 | b27643d | 2 | clean with accepted risks |
| 2026-12-09 | (rescan) | independent rescan | findings 4-6 fixed |
