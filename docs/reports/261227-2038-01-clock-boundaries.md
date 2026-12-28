# Work Record — Break accounting across locks, midnight and clock corrections

- Date 2026-12-27 20:38 KST
- Author and agent Codex
- Task type Regression testing and bug fixes
- Baseline Teum 1.10.0, `1115f41a586902fa0f78c31b9ffca0d6e987aca2`

## Summary

The 50-minute stretch, ten-minute automatic break and seven-minute return already produced the intended readings. Replaying other intervals exposed missed or duplicated seconds at lock and date boundaries. This local change settles each observed interval once and preserves the existing settings, reminder schedule, language strings and saved report format.

| Independent reference at minute 67 | Expected and observed |
| --- | --- |
| Elapsed, total desk, current stretch | 67:00, 57:00, 07:00 |
| Last hour, starting seven minutes into the session | 43 minutes at the desk, 10 minutes of rest, 7 minutes at the desk |
| Brown arc, clockwise from noon | 258° to 318°, spanning 60° |
| Default reminder deliveries | Minute 45, then minute 105 if work continues |
| Selected work, with input every 30 seconds | 57 minutes, or 55 with two active minutes in an unselected app |

In this example the unselected app reduces work credit while the reminder clock continues. A five-minute break cancels the previous follow-up. During the preliminary countdown all three modes temporarily show the remaining time.

## Decisions and rationale

- Settle a confirmed absence before closing the timer and report at the first lock. Ignore events dated before wake, including events within the app-switch grace period. Use the same wake boundary when an idle break is still pending at midnight.
- Use monotonic seconds for duration and local dates for report placement. Keep a single split between the two observations around midnight. Apply the actual return input to both halves even if the first sample arrives late. An open break can cross multiple days. Sleep and calendar jumps can skip empty days.
- Keep provisional corrections in memory only for dates touched during the pending gap. Repeated visits to a date reuse its correction. Start a new interval if a backwards clock adjustment would reverse its end date.
- Recover a checkpoint under its own date when the launch date differs. Compare recorded work plus rest if the same date also has an archive. At equal coverage prefer confirmed rest. The more complete report can have an earlier wall-clock timestamp. Clearing today explicitly also removes its archived copy if the clock has revisited a date. A removal failure leaves the current report in place and uses the existing system error presentation.

## Changed files

- [FocusSession](../../Sources/FocusSession.swift) and [TimerHistory](../../Sources/TimerHistory.swift) share the post-wake rest boundary and settle a break at lock.
- [WorkLedger](../../Sources/WorkLedger.swift), [WorkHistory](../../Sources/WorkHistory.swift) and [TeumApp](../../Sources/TeumApp.swift) handle split observations, archive recovery and clearing a revisited date.
- [ClockBoundaryTests](../../Tests/ClockBoundaryTests.swift), [FocusSessionTests](../../Tests/FocusSessionTests.swift) and the [Makefile](../../Makefile) run the new regressions in the regular Foundation suite. [Implementation specs](../02-specs.md) record the timing and retention rules.

## Verification

The original 1,237 Foundation assertions passed. Failing tests were run before their corresponding fixes. A separate non-trapping test driver collected multiple assertion failures per case while isolating the original sources. No production assertions were relaxed.

| Synthetic counterexample | Original behaviour | Checked result |
| --- | --- | --- |
| Work from 0 to 60 s, lock at 360 s, return at 390 s and work until 400 s | 130 s work, 0 s rest | 70 s work, 300 s rest. Lock at 359.75 s still settles the unconfirmed gap |
| Manual countdown expires during lock. The latest input predates wake by 0.25 s | 29 s of new work after wake without fresh input | No work until fresh input |
| Wake at 100 s with no input, midnight at 200 s, confirmation at 360 s and return at 400 s | The previous day lost 100 s of rest | 100 s before midnight and 200 s after |
| Return at 23:59:59 or 00:00:00, observed at 00:00:02 | The new day lost 2 s of work | Both seconds are present. A return at 00:00:01 also retains the first second of rest |
| Clock correction of −15 or +30 s after splitting a pending 300 s break | 285 or 320 s of rest | 20 s and 280 s across the two dates in either case |
| Rewind through midnight during a pending absence | Provisional work remained alongside confirmed rest | 60 s work and 300 s rest, split into 70 and 230 s of rest |
| Restart on the previous date with 25 s on each side | Earlier date appeared empty and later checkpoint was lost | Both dates retain 25 s |
| Relaunch with a stale 10 s checkpoint and 30 s archive | Archive shortened to 10 s | 30 s retained. A longer checkpoint ending earlier after rewind also survives |

The scripted clock specifies work and rest intervals explicitly. Each expected daily total is the sum of interval intersections with that day. Tests separately check hour totals, interval durations, ring position, digits and reminder delivery. The matrix deliberately concentrates on edge cases. Its failure count is not an estimate of real-world incidence.

- `make -j1 check` on Apple silicon, Swift 6.1 in Swift 5 mode, passed all 1,654 assertions including 417 new ones. Both ten-hour simulations, the signed native build, strict signature verification, widget and prototype host compilation passed. Repeated the Foundation executable under UTC, New York and Auckland. The suite also covers Korea's Sunday-to-Monday and year boundaries and New York's 23- and 25-hour days.
- 36,000 simulated app switches produced 120 periodic checkpoints and a peak encoded day of 6,792 bytes. The Focus simulation used 6,475 synthetic samples and produced five simulated suggestions. No new polling, disk access per tick or application identifiers were introduced.
- The separate sweep varied midnight across 82 positions for 16 traces. With the same fixtures, 286 of 1,312 comparisons failed on the baseline and none failed on the final copy. The display check combined six goals, five idle limits and three fractional start offsets. All 5,670 comparisons passed, including projections between input checks, a goal change, a ten-minute extension and a manual countdown.
- `git diff --check` passed. Compared the tested copies of the sources, tests, build files and resources with the working tree. The version remained 1.10.0.

### Reproduction

Use zsh in the repository root. Keep the source copy and all generated output in a fresh temporary directory. Run only the noninteractive checks.

```zsh
set -euo pipefail
R=$(mktemp -d "${TMPDIR%/}/teum-review.XXXXXXXX")
mkdir "$R"/{home,tmp,modules,check02}
cp -R Sources Tests Scripts Widget Resources Makefile LICENSE "$R/check02/"
export HOME="$R/home" CFFIXED_USER_HOME="$R/home" TMPDIR="$R/tmp/"
export CLANG_MODULE_CACHE_PATH="$R/modules" SWIFT_MODULECACHE_PATH="$R/modules"
cd "$R/check02"
nice -n 12 make -j1 check SWIFT="xcrun swiftc -j1 -swift-version 5 -warnings-as-errors -file-prefix-map \"$PWD\"=."
for zone in UTC America/New_York Pacific/Auckland; do
  TZ="$zone" nice -n 12 .build/test-session
done
codesign --verify --strict .build/Teum.app
```

The permanent regression cases in `Tests/ClockBoundaryTests.swift` run with `make test`. The wider sweeps used temporary fixtures during investigation.

## Follow-up — Relaunch on the checkpoint date

2026-12-27 20:49 KST · Codex · Local regression fix

The preceding restart test launched on a **different** date. Launching on the checkpoint date skipped the archive comparison. The new permanent test in [ClockBoundaryTests](../../Tests/ClockBoundaryTests.swift) starts 30 seconds before midnight, checkpoints after 10 seconds and samples again after 40 seconds. It then reopens at 23:59:50 on the original date and crosses midnight again after 12 seconds locked with no input.

| Observation | Before this follow-up | After |
| --- | ---: | ---: |
| Archived work at the first midnight | 30 s | 30 s |
| Visible work just after relaunch | 10 s | 30 s |
| Work on disk after the second midnight | 10 s | 30 s |

[WorkHistory](../../Sources/WorkHistory.swift) now exposes the existing comparison as a read-only lookup. [WorkLedger](../../Sources/WorkLedger.swift) uses it for a nonempty same-day checkpoint. It keeps the more complete report as a whole, including hours and task totals, and retains the checkpoint's current task or explicit unassignment. When the selected report differs, the next normal checkpoint carries the correction. A different launch date still starts unassigned. Missing, malformed and empty same-day checkpoints bypass the lookup. The [specification](../02-specs.md#accounting-and-privacy) and [contributor instructions](../../AGENTS.md) cover both launch paths.

- The supplied `SameDayRelaunch.swift` and `Clock.swift` were copied into temporary storage and verified unchanged by SHA-256. The reproducer exited 1 before the fix and 0 afterwards. Four of the 442 boundary assertions failed before the production change. All 442 passed afterwards.
- A fresh, isolated `make -j1 check` using the command above passed **1,679 Foundation assertions** including 25 added in this follow-up. Both load simulations, native signature verification, widget and prototype host builds passed. The Foundation executable passed under UTC, Seoul, New York, London and Auckland. The shipping version remains 1.10.0.
- A separate 100-case matrix passed 1,800 assertions. It crossed five calendar fixtures, ten pairs of work and rest totals, and two task selections. It checked both directions of a confirmed-rest tie, the longer checkpoint, repeated relaunches, missing or invalid data, clearing today's work and a second rollover. The archive bytes, file number and directory contents stayed unchanged during selection.
- The follow-up used the same isolation and exclusions as the initial review. Disabled tracking was modelled with the absent checkpoint passed by the app. No live preferences, activity, notifications or app processes were used.

The same-day relaunch regression is included in `make test`.

## Risks and next steps

- Tests used synthetic monotonic times, local calendar dates, temporary report directories and disposable preferences. No system clock, sleep, lock, Focus, keyboard, screen, real notifications, Shortcuts or user data were exercised. No app was launched, stopped, installed or replaced. No UI changes to the clock, labels or reminder messages were requested.
- `make check-ui` requires desktop windows and was excluded. The native app was built and signed. The widget and prototype host were compiled. Live delivery timing, actual display rendering and the system error dialogue were not exercised. There is no new power or memory measurement. The encoded size above measures one report.
- Clock corrections can make wall labels overlap. The observer cannot recover the exact instant of a clock adjustment between samples. It preserves measured durations and previously settled boundaries. Provisional state is still memory-only. A crash may lose work since the last checkpoint. The existing ring and report history limits remain unchanged.
- Local source and tests only. No package, installation, distribution output, commit, push, pull request or release was made.

## References

[Architecture](../01-folder-architecture.md) · [Timing and accounting](../02-specs.md) · [Product plan](../03-product-plan.md) · [Mini timer review](261224-1505-01-mini-timer-ring.md) · [Verification targets](../../CONTRIBUTING.md#build-and-test)
