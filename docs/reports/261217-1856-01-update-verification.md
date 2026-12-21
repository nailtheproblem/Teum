# Work Record — Teum 1.8.0 update and reminder timing

- **Date** 2026-12-17 18:56 KST
- **Author and agent** Codex
- **Task type** Review, bug fixes and local update

## Summary

Verified reminder timing across all six goals in Korean and English, fixed startup during screen lock and updated the local installation from 1.7.0 to 1.8.0 (build 10). Built and checked a universal archive.

## Decisions and rationale

- A 50-minute goal gives a preview sequence of 50, 60, 70 and 80 minutes. Live headings show elapsed whole desk minutes at delivery, so a delayed follow-up can show a later minute. Follow-ups remain ten minutes apart and an explicit break lasts five minutes.
- An update can start while the Mac is already locked. Sample the lock state once after registering observers to cover a missed lock event without polling.
- A legacy timer can already be past its first reminder. An explicit handoff can carry its next deadline along with elapsed seconds. The previous response is unknown, so the next message makes no assumption about a button click. The ledger never replays elapsed seconds. Ordinary launches keep their existing behavior.

## Changed files

- [FocusSession](../../Sources/FocusSession.swift), [TeumApp](../../Sources/TeumApp.swift) and [installer](../../Scripts/install.sh) handle startup, lock state and optional timer handoff. [Bundle metadata](../../Resources/Info.plist) records the new version.
- [Session tests](../../Tests/FocusSessionTests.swift), [AppKit checks](../../Tests/AppChecks.swift) and [settings checks](../../Tests/SettingsChecks.swift) exercise configured minutes, restored deadlines and synthetic lock states.
- [Specs](../02-specs.md), [product plan](../03-product-plan.md) and [guide](../guide.md) describe the timing rules.

## Verification

- `make check` passed 1,177 assertions, two ten-hour simulations, the signed native build and widget compilation.
- `make check-ui` passed the AppKit, settings and report suites. A synthetic session selected 50 minutes in the menu and reached 50 and 60 minutes in preview and live banners. Launching on a simulated locked screen kept the clock stopped and the panel hidden. Inspected the Korean reminders and report imagery. Captures matched the checked documentation images.
- `make package` passed. Verified SHA-256, arm64 and x86_64 slices, the ad-hoc signature, the license and all three PNGs in the extracted archive.
- Backed up the previous app and preferences, performed a clean quit after the full idle break, installed and verified one running instance. Compared the installed executable, metadata and artwork to the build. Checked retained preferences and daily, app and task totals.

## Risks and next steps

The live installation followed a full break. The extended-session handoff was tested with a simulated clock. The Mac was locked during the update, so the installed app’s first unlock was not observed. The universal build is locally signed and unpublished.

## References

- [Movement reminders and artwork](261217-1834-01-reminders-and-artwork.md)
- [Build and test instructions](../../CONTRIBUTING.md#build-and-test)
