# Teum user guide

[Installation](../README.md#install) · [Do Not Disturb setup](focus.md) · [Development](../CONTRIBUTING.md)

## Language and work apps

Teum opens setup when there is no saved work app list. Choose **System Default**, **한국어** or **English**. Search by app name or bundle identifier, check each work app and review **Selected** before clicking **Get Started**. **Later** closes setup without saving. With no work apps selected, the timer waits.

The sidebar groups installed apps into categories such as **Development**, **Browsers** and **Social & chat**. Teum matches known bundle identifiers and app names, then uses the category supplied by the app. Unrecognized apps appear in **Other**. No category is selected for tracking automatically.

**Select All** and **Deselect All** apply only to visible matches in that category, including when a search is active. Individual checkboxes work across categories. Saved apps that are no longer available keep their names and show an initial in place of the app icon.

Open **Settings…** from the timer menu to change the language, mini timer display or work apps. The window previews the language immediately. **Save** applies the choices to Teum and **Cancel** discards the edits. An existing saved selection, including an empty list, skips setup on relaunch.

Teum scans the user, local and system Applications folders and includes running desktop apps when the picker opens. **Add Another App…** can select apps stored elsewhere. Only selected bundle identifiers and names are saved as preferences.

## Start and control the timer

Click the menu bar icon or the floating timer to open the same menu. Drag the timer to reposition it. **Move to Top Right** restores its default position. If the menu bar is hidden and **Show Mini Timer** is off, reopen Teum from Applications to bring the timer back.

Choose **Work Apps** to add or remove running apps. **Manage Work Apps…** opens the full searchable list. Input in a selected app starts the timer. **Launch at Login** is off by default.

| Setting | Behavior |
| --- | --- |
| Move Reminder | Choose 25, 30, 45, 50, 60 or 90 minutes. The default is 45. |
| Idle Threshold | Work credit stops after 30, 60, 90, 120 or 180 seconds without input. The default is 60 seconds. |
| Take a 5-Minute Break | Start a break immediately. Use End Break to return before the countdown finishes. |
| Pause Timer | Keep the current desk time until Resume Timer. |
| Reset Timer | End any break countdown and clear the current session, mini timer totals and ring. Today’s work stays in the report. |
| Preview Reminder | Try the reminder sequence without changing your session. Click **10 More Minutes** to see the next message immediately. **Take a Break** or the close button ends the preview. |

## Read the mini timer

Choose **Settings… → Mini timer** to change the digits. After 50 minutes at the desk, a 10-minute break and 7 more minutes at the desk, the three choices show the following times.

| Display | Example | Includes |
| --- | --- | --- |
| Elapsed time (default) | 67:00 | Desk time and breaks |
| Total desk time | 57:00 | All stretches at the desk, including brief gaps in input |
| Since last break | 07:00 | The current stretch used for movement reminders |

Switching displays preserves the timer and the next reminder. The first two totals start over when you reset the timer or relaunch Teum. Both exclude pauses, sleep on its own, locks over two hours and waits for a new session. Only elapsed time includes shorter screen lock breaks. A break countdown temporarily takes over the display in every mode.

At 100 minutes the mini timer widens to leave space between the ring and the digits. It returns to its compact width for shorter readings and break countdowns.

Both rings fill with mint as you approach your goal. At the default goal, the ring is full at 45:00. At 46:00, red starts covering the mint clockwise from the top. At 67:30, half the ring is red. From 90:00, it stays fully red. The red sweep takes the same time as the first lap for any goal. **10 More Minutes** reschedules the reminder without moving the ring back.

Changing the digits leaves the ring unchanged. Seven minutes after a break, both rings show 7 of 45 minutes at the default goal, even if the digits show 67:00. Hover for the current stretch, target and time over the goal. During a countdown, both rings show how much of the five-minute break has passed.

## When you keep working

The first reminder appears at your chosen goal. With the default setting, Teum starts with a gentle invitation at 45 minutes. At 55 minutes it checks back. At 65 minutes it asks more directly about getting up. From 75 minutes on, it rotates firmer suggestions every ten minutes. A coffee cup, a glass of water, a sneaker and an alarm clock mark the four stages. The banner leaves keyboard focus in your app.

For a 50-minute goal, **Preview Reminder** shows 50, 60, 70 and 80 minutes. Live reminders show the whole minutes actually spent at your desk. If you change the goal after the first reminder, the new goal applies to your next session. Follow-ups still come every ten minutes.

- **10 More Minutes** gives you ten more minutes from the click. The next message can refer to the extra time.
- **Close** or let the banner disappear to keep the next reminder ten minutes from when the banner appeared. Teum uses different wording for a closed banner and one that timed out.
- **Take a Break** starts a five-minute countdown. A manual break, a full five minutes without input or a timer reset clears the reminder sequence. Pausing keeps your place.

If a follow-up comes due while the mini timer shows a possible idle break, Teum waits. Return before five minutes and the reminder appears once, showing your actual desk time. A full break cancels it. Teum keeps the last response in memory only.

See the four stages after choosing **10 More Minutes** in [English](images/reminders-en.png) or [Korean](images/reminders-ko.png).

## How time is counted

**Desk time** continues across app switches, including time outside the selected apps. Brief gaps in input count toward the next reminder. After five minutes without input, the session ends. Following a reminder, the mini timer can show a provisional break countdown. Resuming before five minutes keeps the previous session.

**Work time** counts only selected foreground apps up to the idle threshold. When a full five-minute idle break is confirmed, Teum reclassifies the provisional work after the last input as a break. Locking the screen, sleeping or pausing closes the work interval. Work credit resumes on fresh input in a selected app. Teum does not distinguish websites within a browser.

**Screen lock breaks** count from lock to unlock, even for a trip away of less than five minutes. If you lock during a session or break for up to two hours, **Sessions** shows the whole interval. Sleep during the lock counts once, and a manual break keeps its original deadline. A longer lock adds nothing. The next movement reminder starts counting from fresh activity.

Teum needs to observe both the lock and the unlock while running. It leaves earlier gaps in the record as they were. A lock while the timer is paused or before the first session adds no break.

**Interruptions** count time spent outside work apps during a session. Visits shorter than a second are ignored. Teum separately totals KakaoTalk, other messaging apps and other apps. It cannot tell whether a message was read. Work and interruption totals need not add up to desk time because their idle rules differ.

## Read the report

Open **Work Report…** from either menu. Click the date to open the calendar. A dot marks each day with recorded activity. Use the arrows beside the month to browse months, then click a date. The arrows beside the report date or ⌘[ and ⌘] move by one day. Choose **Today** to return to the current day.

Drag an edge or corner to resize the window. Closing it saves the size. The report is a snapshot. Refresh with ⌘R or the circular arrow in the upper-right corner. Refreshing keeps the date and time range selected.

- **Activity timeline** shows the full day on the upper strip. The lower strip expands the first through last hours with recorded activity. Green marks work, orange marks breaks and grey marks untracked time. Hatching marks incomplete timing details. Hover over a segment for its times and duration.
- Click an hour to expand it. For a custom range, drag left or right across either strip. The start, end and duration appear as you drag. Release to zoom in, then drag on the lower strip to refine the range to the minute. The three figures above the timeline always cover the full day.
- Use the arrow keys, the arrows beside **Activity timeline** or a horizontal two-finger scroll to move the selection by one hour. From the full day, the right arrow starts at the first recorded hour and the left starts at the last. Esc cancels a drag. After release, press Esc or click the time range beside the tabs to clear the filter.
- **Apps** and **Tasks** rank each entry by its share of work time, excluding breaks. In the main menu, **Current Task → New Task…** starts a named task. Pick **Unassigned** to stop attributing time to it.
- **Sessions** lists individual work and break intervals. Click a segment of the lower strip to reveal its row. A screen lock has a separate **Screen lock break** label. A custom range shows the portion of a timed session within the selection. Hover over a clipped row to see its full interval. The single clock-hour view and sessions containing gaps keep their complete times.

Whole hours use the saved totals. At the edges of a selection, Teum uses the recorded intervals for work, breaks and tasks. It marks estimates with **≈** when some timestamps are missing or an interval includes gaps. App totals are stored by hour. When a selection covers only part of the work in an hour with multiple apps, Teum estimates each app’s share using that hour’s proportions.

Each day keeps its own totals and the 192 most recent intervals. Older data without reliable timestamps contributes to daily totals only. At local midnight a new day starts with no current task. The desk timer continues across midnight. A session that crosses midnight is split between the two reports.

## Focus suggestions

A suggestion can appear after four estimated notification banners in two minutes, three messaging visits in five minutes, or a previous session with at least two messaging visits or one minute in messaging apps. Suggestions appear at most once a session and at least 30 minutes apart. They stop when a movement reminder is due within two minutes or has already appeared.

Under **Interruptions**, turn off **Detect Notification Bursts** to stop window metadata checks. Turn off **Suggest Do Not Disturb** to disable all suggestions. [Configure the optional shortcut](focus.md) to enable Do Not Disturb with one click.

## Data and removal

Teum stores preferences locally under `io.github.eunhyeokjung.Teum`. It saves changed totals at five-minute intervals and on events such as a task change, sleep or a normal quit. A crash may lose recent work. The current timer and its floating position reset on relaunch.

Completed days are stored in separate files under `~/Library/Application Support/Teum/WorkHistory/`. A report contains app and task names, time totals and work and break intervals. The calendar reads the selected report on demand. Earlier versions kept a single checkpoint. Teum carries over that checkpoint, but cannot recover days that were already discarded.

- **Work Today → Clear Today’s Work** deletes the current totals, task names and intervals. Earlier days remain available.
- **Work Today → Clear Past Days…** deletes saved days after confirmation. Today’s records and the timer stay intact.
- Turning off **Track Work Time** stops collection and removes today’s records. If past days exist, Teum asks for confirmation before deleting all work reports.
- **Interruptions → Clear Interruptions** clears the current and previous interruption summaries. Turning off **Track Interruptions** also clears them. Banner detection is independent.
- To update a source install, choose **Quit Teum**, run `git pull --ff-only` and `make install` in the checkout. The installer refuses to replace a different app at the destination.
- To uninstall, clear the records you want removed, disable **Launch at Login**, quit Teum and move the app to the Trash. Settings and any shortcut you created remain separate.

## Widget prototype

The macOS 14+ WidgetKit prototype is a compile-only target. It is not included in the installed app. Distribution would require embedding and signing the extension and host with a matching App Group and `TeumAppGroup` configuration. The prototype shares timer state, dates and total work minutes, excluding task names and interruption history.
