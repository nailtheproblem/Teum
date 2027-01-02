# Contributing to Teum

Issues and pull requests are welcome in Korean or English. For private security reports, use the [security policy](SECURITY.md). Keep personal app names, task labels and notification contents out of public examples.

## Build and test

Use a Mac with Xcode 16.3 or compatible tools. The app targets macOS 13. The optional WidgetKit build requires a macOS 14 or newer SDK. There are no dependencies to install with a package manager.

| Target | What it does |
| --- | --- |
| `make build` | Builds and locally signs the native app in `.build/Teum.app`. |
| `make test` | Tests timers, interrupted sessions, persistence and date boundaries using a simulated clock. |
| `make check-load` | Simulates ten hours of switching and checks bounded records and write frequency. |
| `make check-widget` | Compiles the prototype extension and a separate host without registering them. |
| `make check` | Runs the three checks above and builds the app. |
| `make check-ui` | Runs AppKit and report checks in a logged-in desktop session. Expect temporary windows. |
| `make screenshots` | Regenerates documentation images from synthetic sessions. Run only for deliberate visual updates. |
| `make package` | Builds Intel and Apple silicon slices and creates an ad-hoc signed ZIP and checksum in `dist/`. |

Run `make check` before opening a pull request. For changes to the UI, also run `make check-ui` and inspect the light and dark snapshots under `.build/`. The UI checks use an isolated preferences suite and a mock Shortcuts process. No test needs to enable Do Not Disturb.

## Where changes belong

- [FocusSession](Sources/FocusSession.swift) owns the monotonic movement clock. Leaving a work app must not postpone a movement reminder.
- [WorkLedger](Sources/WorkLedger.swift) tracks day and hour totals. A confirmed idle break rolls back provisional reading time. Use synthetic dates to test midnight and hour boundaries. Exercise [WorkHistory](Sources/WorkHistory.swift) with temporary directories. Only the shipping entry point uses the local report folder.
- [TeumApp](Sources/TeumApp.swift) integrates workspace events and schedules the next timer tick. Avoid new background loops.
- [ActivityDay](Sources/ActivityDay.swift) calculates the time range and its breakdown from a snapshot. Check boundary hours and partial records in [ActivityDayTests](Tests/ActivityDayTests.swift). [ActivityChart](Sources/ActivityChart.swift) and [WorkReport](Sources/WorkReport.swift) render the snapshot on demand.
- [FocusAdvice](Sources/FocusAdvice.swift) consumes short-lived IDs and timestamps. Do not collect notification contents, screenshots, keystrokes or browser history.

Describe the behavior change, list the tests run and include a minimal reproduction for bug fixes. Contributions are submitted under the project's [MIT license with the Commons Clause sales restriction](LICENSE).
