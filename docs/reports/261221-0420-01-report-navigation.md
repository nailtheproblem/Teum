# Work Record — Calendar, hourly navigation and resizable work reports

- Date 2026-12-21 04:20 KST
- Author and agent Codex
- Task type Feature and bug fix

## Summary

The work report previously discarded the prior day on rollover, opened at a fixed size and required a click in the plot before the arrow keys could move between hours. Teum 1.9.0 adds a month picker, local per-day history, independent controls for dates and hours, and a resizable window.

## Decisions and rationale

- Keep the existing current-day checkpoint and scheduling. Save each completed nonempty day to its own file. On launch, recover an older checkpoint before starting a new day. Read the selected report on demand and check only the visible month for markers. No additional periodic checks or external services are needed.
- Split elapsed work and breaks at local midnight. Preserve a pending idle correction across that boundary until input resumes or a full break is confirmed. Current tasks reset at midnight. The desk clock is independent of the selected report.
- Mark saved days, disable future dates and let people inspect gaps. Date selection resets the hour. Refreshing preserves a past date and its filter. A horizontal scroll changes hours without momentum. Resizing repositions existing views, including the timeline hit areas.
- Keep completed reports locally until cleared. Provide separate controls for clearing today and earlier days, with confirmation before deleting history. Older releases did not archive days. The app does not scan old installation backups.

## Changed files

- [WorkHistory](../../Sources/WorkHistory.swift), [WorkLedger](../../Sources/WorkLedger.swift), [TeumApp](../../Sources/TeumApp.swift) and [entry point](../../Sources/main.swift) handle persistence, rollover, window size and removal.
- [ReportCalendar](../../Sources/ReportCalendar.swift), [WorkReport](../../Sources/WorkReport.swift) and [ActivityChart](../../Sources/ActivityChart.swift) provide the English and Korean controls and layout.
- [Model](../../Tests/FocusSessionTests.swift), [app](../../Tests/AppChecks.swift) and [report](../../Tests/ReportChecks.swift) checks cover storage, interaction and resizing. The Makefile includes the new Foundation source. Bundle version is 1.9.0, build 11.
- Updated the three numbered documents, README, contribution notes, guide and two synthetic report screenshots.

## Verification

- `make check` passed 1,196 assertions, both ten-hour simulations, app signing and widget compilation. History tests covered the 25-hour day, restoring a previous checkpoint, clearing, corruption, and manual and automatic breaks across midnight.
- `make check-ui` passed with isolated defaults and sample reports. Exercised navigation before clicking, clicks, drag and horizontal scroll events, month changes, empty dates, refresh, switching language, future-date exclusion, resizing and reopening. Inspected the calendar, past date, 560 × 520, default and 960 × 850 captures in light and dark appearances.
- `make package` passed. Verified the archive checksum, arm64 and x86_64 slices, signature, metadata and license.
- Backed up the prior app and settings. Installed the signed native build with the elapsed timer handoff. Verified that one instance launched from the intended location, the timer continued and saved preferences and app and task totals were preserved.

## Risks and next steps

Historical coverage starts with the available checkpoints. The last 192 intervals per day are kept in addition to hourly totals. History storage grows with the number of nonempty days. Midnight and gestures were tested with simulated timestamps and AppKit events.

## References

- [Report controls and removal](../guide.md#read-the-report)
- [Accounting and privacy](../02-specs.md#accounting-and-privacy)
