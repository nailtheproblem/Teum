# Work Record — Activity timeline and screen lock breaks

- Date 2027-01-02 16:31 KST
- Author and agent Codex
- Task type Feature and bug fix

## Summary

Work Report places work and breaks at their clock times. The upper strip shows a local day. The lower strip shows the hours with activity or a selected hour in detail. A screen lock of up to two hours during work or a break now appears in the report and mini timer as rest.

## Decisions and rationale

- A lock expresses a deliberate step away, even for less than the five minutes used to confirm an idle break. Keep the start in memory and settle at unlock. Comparing the full elapsed interval before splitting by date excludes the entire lock when it exceeds two hours.
- Ignore a lock already in progress at launch, pauses, duplicate notifications and sleep on its own. Preserve the start through display or system sleep inside a lock. Keep the original manual countdown deadline, exclude overlap and start the next reminder stretch on fresh input.
- Store an optional screen lock flag on automatic breaks. Old reports still decode. Existing totals and the 192-interval limit stay in place. The ring uses its own in-memory history when work tracking is off.
- Keep the original hour totals for filtering. Preserve gaps on a single clock-time axis and hatch incomplete timing detail, including work sessions that span app switches. A whole hour with no credited work stays empty even within a merged session. No additional polling, per-switch records or views per interval are needed.

## Changed files

- [TeumApp](../../Sources/TeumApp.swift) handles nested notifications, checkpoints the completed break and refreshes an open report. [FocusSession](../../Sources/FocusSession.swift) owns timing and eligibility. [TimerHistory](../../Sources/TimerHistory.swift) and [WorkLedger](../../Sources/WorkLedger.swift) apply the same boundaries.
- [ActivityChart](../../Sources/ActivityChart.swift) draws both time scales, handles input and exposes accessible hour totals. [WorkReport](../../Sources/WorkReport.swift) connects the timeline to Apps, Tasks and Sessions.
- [ClockBoundaryTests](../../Tests/ClockBoundaryTests.swift), [AppChecks](../../Tests/AppChecks.swift) and [ReportChecks](../../Tests/ReportChecks.swift) cover the new behaviour. The [README](../../README.md), [guide](../guide.md), [light](../images/report-light.png) and [dark](../images/report-dark.png) sample reports and numbered documents reflect the changes.

## Verification

- `make check` passed 1,826 Foundation checks, two ten-hour simulations, native build and signature verification, and the widget and prototype host builds. The 36,000-switch simulation kept 120 periodic checkpoints with a peak encoded day of 6,792 bytes.
- An additional local sweep passed 5,928 simulated lock cases across Seoul and both New York daylight-saving transitions. It compared work, rest, lock seconds, hour and interval totals, both cumulative clocks and the rolling ring. Regression tests cover exactly two hours and just over, midnight, manual and idle overlap, relaunches on the same and later days, and the next reminder.
- `make check-ui` passed the app, settings and report checks. During the first run an external foreground change triggered a real workspace notification during a simulated tick. The app test now drives foreground switches with its synthetic feed and checks both displayed time and input reads. Production observers are unchanged.
- Inspected English and Korean AppKit renders in light and dark appearances, compact and wide layouts, old totals and gaps. Tested colour placement at 1× and 2× for a 14:25–14:28 lock, tooltips, hour navigation, row selection, reporting off and an open report at unlock.

## Risks and next steps

Teum needs both lock events in the same process. It cannot infer older locks from unrecorded time. The test delegate received simulated notifications without locking the Mac or changing personal records. The installed executable retained its original checksum. No public release was made.

## References

[Architecture](../01-folder-architecture.md) · [Specifications](../02-specs.md) · [Product plan](../03-product-plan.md) · [Testing](../../CONTRIBUTING.md#build-and-test)
