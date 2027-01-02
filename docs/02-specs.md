# 2. Teum implementation specs

## Runtime and scheduling

- Target macOS 13 or later with Swift in Swift 5 language mode, Foundation and AppKit. The Makefile uses `xcrun swiftc` with warnings as errors. Use Xcode 16.3 or compatible tools. There are no third-party runtime dependencies.
- `ActivitySource` supplies a continuous monotonic clock, foreground app, seconds since input, initial screen lock state and optional banner IDs. After registering for lock and unlock events, sample the lock state once before the first refresh. Use wall dates for local calendar boundaries and persisted dates.
- `TeumApp.refresh()` samples activity, advances the session, renders status, updates the ledger and Focus advice, then schedules the next check. A one-shot timer in common run loop modes also drives the visible clock. Display ticks can project time without polling input.

## Session invariants

- Fresh input in a selected app starts desk time. Switching apps keeps the clock running. Pause, lock and sleep exclude time. Five minutes without input ends the session at the last input. An explicit break clears the session and starts a five-minute countdown.
- Settings offers three mini timer readings with a localised example. Default to elapsed time including confirmed automatic and manual breaks. Allow cumulative desk time excluding those breaks, or the current stretch since the last break. Short input gaps still count as desk time. Save only the choice. Changing modes preserves elapsed time, work credit, reminder deadlines and the menu's current desk clock.
- Start cumulative time with the first tracked activity. Exclude pauses, lock, sleep and untracked waits. Retain totals beyond the visible hour until Reset Timer or an ordinary relaunch. An upgrade handoff can carry the existing desk seconds. All modes yield to the five-minute countdown. Reset Timer also ends an active countdown so the cleared clock is visible.
- Keep the mini timer at 72 × 26 points through 99:59. For longer readings, keep the same font, gap after the ring and two-digit seconds. Resize only when the minute digit count changes. Keep the default right margin or the nearer edge of a dragged timer on its screen. Restore the compact width for shorter readings and countdowns.
- The mini timer ring shows the last hour in chronological order. Mint marks desk activity, coffee brown marks confirmed idle and manual breaks, and a softer shade marks observed idle intervals that ended before five minutes. Grey marks untracked time. A countdown retains its own progress display. The menu continues to show progress towards the next reminder.
- Keep ring history in memory only, using monotonic times from the existing activity samples. A confirmed break starts at the last input and ends at the return input, even across a delayed sample. Exclude pauses, locks and sleep. Reset clears the ring. No extra polling, disk reads or app identifiers are required. Localise the time breakdown for hover and VoiceOver.
- A lock or sleep closes the preceding interval. When the screen wakes without input, an earlier input cannot earn new work credit. An idle break confirmed later can reclaim time only back to wake. Leave the pre-lock interval settled. An open automatic break needs the same return sample when activity moves to an unselected app regardless of whether work tracking is enabled.
- If the first lock or sleep event itself observes five full idle minutes, settle that break up to the event. Later blocked events and wake must never reclassify the closed interval. The one-second allowance for app activation cannot admit input from before wake. A manual countdown keeps its deadline through sleep and contributes only unlocked time.
- After the countdown, keep the visible elapsed display ticking once per second during a confirmed automatic break. Hold the desk and current-stretch readings. Keep the existing four-second input checks while waiting in a selected app.
- Goals are 25, 30, 45 (default), 50, 60 or 90 minutes. Fire once when the goal is reached. Schedule each follow-up ten desk minutes from delivery, or ten from the click for an explicit extension. A dismissal leaves the deadline intact.
- If a follow-up falls during a provisional idle break, hold it until activity resumes. A return before five minutes triggers one overdue prompt. A full break discards it. Keep the existing idle checks while the deadline is overdue.
- Advance the prompt once per real reminder. The next prompt can use the last response (extended, dismissed or unanswered). Cap emphasis at the fourth prompt and vary the wording thereafter. Count actual prompts so a longer goal still starts gently. Preserve the sequence on pause. Clear it on reset, manual break or confirmed idle break.
- Keep prompt state in memory. Render a separate preview sequence at the configured goal. Preview actions cannot change the clock, response history or ledger. A live reminder takes priority.
- Live headings use whole elapsed desk minutes at delivery. Preview starts at the selected goal. Extension and break wording use the same ten- and five-minute durations as the clock.
- A normal launch starts a new clock. For an explicit upgrade handoff, accept elapsed desk seconds once. An extended session also requires the time remaining until its next prompt. Infer the previous stage from the old schedule without assuming a button choice. Never replay previously credited work.
- Keep banners nonactivating, dismissible and clear of the mini timer. Use the current app language for both the message and controls. Respect the system language choice and check text width in English and Korean.

## Artwork and report layout

- Bundle the generated artwork with the app and universal package. Load it locally without network calls or runtime generation. Use the same images for AppKit checks.
- Fit the coastal scene into the resizable report header (608 × 182 points by default) without stretching it. Use daylight from 06:00 until 17:00 in light appearance and dusk otherwise. Keep localized headings, time, activity details and the clickable refresh control separate from the art.
- Preserve transparency and full color for the reminder illustrations. Keep the stage understandable from the message alone. Check both appearances with the synthetic reports and reminders.
- Resize the report in both directions without reloading its data or discarding the selected hour, tab, sort order or scroll position. Use keyboard arrows, hour buttons, horizontal scrolling or dragging to select hours. Esc clears the filter.
- Previous and next day buttons move by local calendar days. Mark saved dates in a month picker and offer a direct return to today. Empty dates have an explicit empty state. Changing dates clears the hour. Refresh, sorting, language changes and midnight keep a past date selected.

## Accounting and privacy

- Credit only selected foreground work up to the idle threshold (30, 60, 90, 120 or 180 seconds, default 60). On a confirmed idle break, roll back provisional credit after the last input. Keep independent hourly and daily totals and up to 192 recent intervals per day. Archive nonempty completed days on rollover and recover a previous day's checkpoint on launch. Split a crossing interval at local midnight, including a subsequently confirmed idle break. Start each day with no active task.
- Split a delayed return at the actual input and at midnight, in either order. Preserve the monotonic split for pending breaks, including a wake before midnight and repeated visits to a date during clock corrections. Keep interval dates ordered when the clock goes back.
- On launch, compare a nonempty checkpoint with any archive for its date. Keep the report covering more work and rest, preferring confirmed rest on a tie. On the same date, retain the checkpoint's current task, including an unassigned selection. Make the comparison read-only and carry any correction into the next normal checkpoint. Missing, invalid or empty same-day data cannot revive an archive.
- When the checkpoint date differs from the launch date, retain the preferred report under its own date. Load the launch date's archive if present and clear the current task.
- Store completed days as individual, atomically written files in the user’s Application Support directory. Read only the requested day's contents. Split an open break over each local day it spans, skipping days spent asleep. Keep saved history until explicitly cleared. Clearing today includes any archived copy of the same date after a clock correction and preserves other dates. Confirm before removing history or turning off tracking when earlier days exist.
- Store preferences, the current day, the previous interruption summary and the Focus cooldown in local `UserDefaults`. Checkpoint changed work at five-minute intervals and on significant events. Preserve decoding of older checkpoints.
- Interruption tracking and work tracking are optional and independent of movement reminders. Do not record input contents, notification text, screen images, window titles or URLs. Keep banner IDs transient. Never send activity off the Mac.
- Suppress Focus suggestions within two minutes of a movement reminder and after it fires. Offer at most once per session with a 30-minute cooldown. Invoke the [local shortcut](focus.md) only after a click and pass only the duration.

## Verification

Use [the build and test targets](../CONTRIBUTING.md#build-and-test). Exercise timing with injected input, desktop controls with isolated defaults and screenshots with synthetic sessions. The widget check requires a macOS 14 or later SDK. Packaging builds both arm64 and x86_64 slices and signs them locally.
