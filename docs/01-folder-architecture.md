# 1. Teum folder architecture

Teum is a single macOS menu bar app. The [Makefile](../Makefile) compiles Swift files directly. Each check has its own entry point.

## Source ownership

| Area in [Sources](../Sources/) | Responsibility |
| --- | --- |
| [main.swift](../Sources/main.swift), [TeumApp.swift](../Sources/TeumApp.swift) | Launch the accessory app, observe workspace and lock events, sample activity, schedule ticks and connect menu actions to state. |
| [FocusSession.swift](../Sources/FocusSession.swift), [ReminderPrompt.swift](../Sources/ReminderPrompt.swift) | Own the desk clock, original stretch goal, follow-up deadlines, breaks, screen lock eligibility and the sequence of movement prompts. The prompt chooses localized copy from the stage and the previous response. |
| [MiniTimer.swift](../Sources/MiniTimer.swift), [Views.swift](../Sources/Views.swift) | Draw the goal and overtime on the same ring in the floating clock and menu. Present nonactivating reminders, previews and Focus suggestions. |
| [TimerReadout.swift](../Sources/TimerReadout.swift) | Project the selected digits, goal progress, overtime and break countdown between activity checks. |
| [TimerHistory.swift](../Sources/TimerHistory.swift) | Keep cumulative desk and break totals plus the open interval for the three digit modes, even with reports off. |
| [WorkLedger.swift](../Sources/WorkLedger.swift) | Attribute time to apps, tasks, hours and intervals, splitting work and breaks at local midnight. |
| [WorkHistory.swift](../Sources/WorkHistory.swift) | Save completed days locally, list dates from filenames and read individual reports on demand. |
| [ActivityDay.swift](../Sources/ActivityDay.swift) | Project a saved day onto clock time. Bound selections, intersect intervals and calculate range totals from the existing hourly and session data. |
| [WorkReport.swift](../Sources/WorkReport.swift), [ReportCalendar.swift](../Sources/ReportCalendar.swift), [ActivityChart.swift](../Sources/ActivityChart.swift), [ReportLandscape.swift](../Sources/ReportLandscape.swift) | Render the report and interactive timeline. Handle clicks, range drags and keyboard navigation. Select and fit the coastal railway artwork behind live report text. |
| [Artwork.swift](../Sources/Artwork.swift) | Load the packaged report scenes and pixel art shared by the report, menu and reminder banners. |
| [SettingsWindow.swift](../Sources/SettingsWindow.swift), [WorkApps.swift](../Sources/WorkApps.swift), [WorkAppCategory.swift](../Sources/WorkAppCategory.swift) | Onboarding, language and mini timer choice, app discovery, categories, search and saved selections. |
| [AppLanguage.swift](../Sources/AppLanguage.swift), [DurationText.swift](../Sources/DurationText.swift) | Resolve language preferences and format durations. |
| [Interruptions.swift](../Sources/Interruptions.swift), [FocusAdvice.swift](../Sources/FocusAdvice.swift) | Aggregate visits and decide when to suggest Do Not Disturb. |
| [BannerWindows.swift](../Sources/BannerWindows.swift), [FocusShortcut.swift](../Sources/FocusShortcut.swift) | Isolate Quartz window metadata and the optional Shortcuts process. |

Keep AppKit and system integration outside the Foundation model. Add new model files used by the command-line tests to `CORE` in the Makefile. The app and UI checks pick up `Sources/*.swift` automatically.

## Supporting files

- [Tests](../Tests/) contains simulated sessions and ledger load tests, plus AppKit checks for the app, settings and reports.
- [Resources](../Resources/) holds bundle metadata and [artwork](../Resources/Artwork/). [Scripts](../Scripts/) generates the app icon, installs a local build and assembles the universal package. Local output belongs in `.build/` and `dist/`.
- [Widget](../Widget/) contains the optional WidgetKit extension, its snapshot contract and a host publisher. Only the prototype host defines `TEUM_WIDGET`.
- [CI](../.github/workflows/ci.yml) runs the noninteractive checks and verifies the universal ZIP, signatures, architectures, license and checksum.
- [README](../README.md), [user guide](guide.md), [Focus setup](focus.md) and [images](images/) are public documentation. Keep their paths stable. Use [reports](reports/) for completed work and [todo](todo/00-todo-list.md) for deferred work.
- [The README cover](images/banner.png) uses a fixed illustration of five work blocks and one break block. `make screenshots` refreshes the app captures from synthetic data and leaves the cover alone.

The documentation structure uses [Austin’s Docs Architecture](https://github.com/nailtheproblem/austin-docs-architecture) under its [template license](licenses/austin-docs-architecture.txt). Teum retains its [project license](../LICENSE).
