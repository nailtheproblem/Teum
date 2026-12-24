# Work Record — Breaks and time display on the mini timer

- Date 2026-12-24 15:05 KST
- Author and agent Codex
- Task type Feature and bug fix

## Summary

The mini timer now includes breaks by default. Settings also offers total desk time and time since the last break. A 50-minute stretch, ten minutes away and seven minutes back give 67:00, 57:00 and 07:00 respectively. The menu and movement reminders still use the current stretch.

## Decisions and rationale

- With the previous display, a simulated ten-minute absence after 50 minutes of activity led to 07:05 after another seven minutes and five seconds at the desk. Input every two or four minutes during the same gap yielded 67:05. A screenshot alone cannot identify the input pattern.
- Use a rolling hour so that ten minutes always cover 60 degrees. Show confirmed breaks in brown and observed shorter gaps in pale tan. The five-minute countdown retains its own progress ring. The tooltip and accessibility value explain the reading and give the durations without relying on colour.
- Reuse existing monotonic samples, even when the report or floating display is disabled. Retain up to 256 changes in memory. Running totals survive eviction and a break can be backdated to the last input. Store only the selected mode as a new preference. No new input polling or app identifiers are needed.
- Reset clears the ring and both running totals. It also clears the remaining manual countdown, which previously covered the reset clock. Normal launches start fresh. Existing upgrade handoff seconds carry over without fabricating a ring history.

## Changed files

- [TimerHistory](../../Sources/TimerHistory.swift), [FocusSession](../../Sources/FocusSession.swift) and the [Makefile](../../Makefile) cover the time projections, ring and reset behaviour.
- [TeumApp](../../Sources/TeumApp.swift), [MiniTimer](../../Sources/MiniTimer.swift) and [SettingsWindow](../../Sources/SettingsWindow.swift) connect the display, scheduling, localisation, example and saved choice.
- The [test suite](../../Tests/) covers simulated input, load, AppKit interaction, settings and synthetic images. The [README](../../README.md), [guide](../guide.md#read-the-mini-timer) and numbered documents describe the behaviour.

## Verification

- `make -j3 check` passed with 1,230 Foundation checks, both load simulations, the signed native build and the optional widget build. Ten simulated hours with 36,000 app switches left a single continuous activity arc. A separate test with 500 rapid manual breaks exercised the history limit.
- `make check-ui` passed with isolated preferences and synthetic activity. Checked mode changes, cancellation, saved selection, work totals, reminder timing, hidden display, disabled work logging and reset during a break.
- Inspected light and dark settings and mini timer images, including 67:00, 57:00, 07:00, a short-gap example, the countdown and a three-digit minute value. Checked English and Korean tooltip and VoiceOver strings through AppKit.

## Risks and next steps

- The ring reflects observed input gaps. It cannot establish posture or whether the user left the desk. Very frequent changes may evict an older arc before the hour rolls over. The running totals remain intact.
- Verified a local build. The running installation, personal activity and public release were left untouched.

## References

- [Architecture](../01-folder-architecture.md) · [Session invariants](../02-specs.md#session-invariants) · [Product plan](../03-product-plan.md)
