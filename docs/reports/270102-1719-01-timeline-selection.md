# Work Record — Select a range in the activity timeline

- Date 2027-01-02 17:19 KST
- Author and agent Codex
- Task type Feature and local preview

## Summary

Drag across either strip in Work Report to select a range. The upper strip covers the full day. The lower strip enlarges the selected time and supports a second, finer selection. Apps, Tasks and Sessions follow the range. Daily totals stay visible.

## Decisions and rationale

- Hold the original scale until release. After three points of horizontal movement, show the time bounds and duration on the chart. Defer row selection and list reconstruction until release. Escape, loss of focus and resizing cancel an unfinished drag.
- Use half-open intervals, round to the nearest minute and allow the selection to end at the following midnight. Arrow keys, buttons and horizontal scrolling shift the selection by one hour within the same day.
- Keep the existing hourly aggregates and bounded session history. At a partial boundary, intersect recorded intervals and mark estimates with ≈. A partial hour containing multiple apps may need proportional attribution. The change adds no activity sampling, scheduled work or stored data.
- Two ten-minute sessions with gaps can contain eight and two minutes of credited work. Pooling those credits gave five minutes for the first session. The range calculation now preserves each complete session's own credit within the hour. Selecting half of the second session yields an estimated one minute.
- Show the intersecting portion of continuous sessions in a custom range. Preserve the full session in tooltips and accessibility help. A single clock hour keeps the previous whole-session view. Rows with unknown gap positions retain their original duration.

## Changed files

- [ActivityDay](../../Sources/ActivityDay.swift), [ActivityChart](../../Sources/ActivityChart.swift) and [WorkReport](../../Sources/WorkReport.swift) implement range projection, input handling and the bilingual report.
- [Makefile](../../Makefile), [ActivityDayTests](../../Tests/ActivityDayTests.swift), [FocusSessionTests](../../Tests/FocusSessionTests.swift) and [ReportChecks](../../Tests/ReportChecks.swift) cover the model and AppKit interactions.
- Updated the [project map](../01-folder-architecture.md), [specification](../02-specs.md), [plan](../03-product-plan.md), [guide](../guide.md), [README](../../README.md) and [contributor notes](../../CONTRIBUTING.md).

## Verification

- Passed `make check` and `make check-ui`. All 1,861 Foundation checks passed in Seoul, New York, London, Kathmandu and Lord Howe time zones. The suite also passed under Rosetta and with AddressSanitizer and leak detection disabled.
- Compared 20,000 synthetic ranges over 192 intervals with direct sums of work, breaks, task credit and session counts. Both ten-hour load simulations passed. The 36,000-switch run retained 120 periodic checkpoints.
- Checked forward and reverse drags, release outside the strip, minute boundaries, break-only selections, cancellation, hour navigation, date changes, refresh and row inspection. Inspected English and Korean snapshots at regular and compact sizes in light and dark appearances.
- Verified both architectures and the local ad hoc signature. Backed up the existing app and data, installed the preview, verified the running executable and compared preferences, the current report and saved days across the restart. The existing release archive still passes its checksum.

## Risks and next steps

This is a local preview of 1.11.0 with build number 15 applied only to the installed bundle. The repository version and published release are unchanged. Wait for the user's hands-on test and explicit approval before publication. The app cannot recover the exact order of app changes from an hourly total.

## References

[Original timeline review](270102-1631-01-activity-timeline.md) · [Release baseline](270102-1640-01-release.md) · [Report guide](../guide.md#read-the-report)
