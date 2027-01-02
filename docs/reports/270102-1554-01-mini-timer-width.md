# Work Record — Room for longer mini timer readings

- Date 2027-01-02 15:54 KST
- Author and agent Codex
- Task type Bug fix

## Summary

At 106:04 the first digit crowded the dial. The floating timer now keeps the original 72 × 26 point frame through 99:59 and grows with the minute digits. A countdown or reset restores the compact frame. Timekeeping, work credit, saved reports and preferences are unchanged.

## Decisions and rationale

- The fixed frame centred longer readings too close to the dial. The 1.9.0 view reproduced the reported crowding at 1× and drew four-digit minutes over the dial. The later view reduced the font as minutes grew, leaving a smaller gap than at 99:59.
- Keep the 12.5 point monospaced digits and the original text origin. Measure the extra width only when the formatted length changes. Resize the panel and renew its tooltip on those transitions using the existing display ticks.
- Keep the default right margin. After a drag, hold the edge nearer the side of the display and constrain the frame to that screen. Adjust the grab point if the panel moves during a drag.

## Changed files

- [MiniTimer.swift](../../Sources/MiniTimer.swift) handles text measurement, drawing and panel placement.
- [ReportChecks.swift](../../Tests/ReportChecks.swift) exercises the shipping panel with synthetic inputs and checks pixel spacing on each connected display.
- [Specs](../02-specs.md) and [product plan](../03-product-plan.md) describe the display behaviour.

## Verification

- The new 100:00 width check failed on the original code. With the fix, `make check` passed 1,679 session checks, two ten-hour simulations, the signed app build and the widget builds. `make check-ui` passed the app, settings and report suites.
- Inspected AppKit renders at 1× and 2×. This Mac measured 72, 81 and 89 points wide for 99:59, 106:04 and 1000:00. The 00:00, 67:05 and 99:59 PNGs matched the pre-change renders byte for byte at both scales.
- Checked light and dark snapshots, English and Korean accessibility values, the temporary 04:00 countdown, return to 107:05 and a manual 05:00 break. Both screen edges retained the timer across 99:59, 100:00, 106:04, 888:58, 999:59, 1000:00 and reset.
- A separate synthetic pointer check covered resizing during a drag, 20 resize cycles on each side of both displays, click and accessibility activation, and reset to the top right. The installed executable retained its original checksum.

## Risks and next steps

Measured widths depend on the system font. The tests check rendered margins instead of requiring a particular advance per digit. Verification used a local build only. The running app and public release were left untouched.

## References

- [Source ownership](../01-folder-architecture.md#source-ownership) · [Build and test](../../CONTRIBUTING.md#build-and-test) · [Timer modes and history](261224-1505-01-mini-timer-ring.md)
