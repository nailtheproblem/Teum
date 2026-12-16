# Teum user guide

[Installation](../README.md#install) · [Do Not Disturb setup](focus.md) · [Development](../CONTRIBUTING.md)

## Start and control the timer

Click the menu bar icon or the floating timer to open the same menu. Drag the timer to reposition it. **Move to Top Right** restores its default position. If the menu bar is hidden and **Show Mini Timer** is off, reopen Teum from Applications to bring the timer back.

Choose **Work Apps** to add or remove running apps. **Add Another App…** also lists installed apps that are closed. Input in a selected app starts the timer. **Launch at Login** is off by default.

| Setting | Behavior |
| --- | --- |
| Move Reminder | Choose 25, 30, 45, 50, 60 or 90 minutes. The default is 45. |
| Idle Threshold | Work credit stops after 30, 60, 90, 120 or 180 seconds without input. The default is 60 seconds. |
| Take a 5-Minute Break | Start a break immediately. Use End Break to return before the countdown finishes. |
| Pause Timer | Keep the current desk time until Resume Timer. |
| Reset Timer | End the current session without deleting today’s work. |
| Preview Reminder | See the break buttons without changing your session. |

## How time is counted

**Desk time** continues across app switches, including time outside the selected apps. Brief gaps in input count toward the next reminder. After five minutes without input, the session ends. Following a reminder, the mini timer can show a provisional break countdown. Resuming before five minutes keeps the previous session.

**Work time** counts only selected foreground apps up to the idle threshold. When a full five-minute idle break is confirmed, Teum reclassifies the provisional work after the last input as a break. Sleep, lock and manual pauses are excluded. Teum does not distinguish websites within a browser.

**Interruptions** count time spent outside work apps during a session. Visits shorter than a second are ignored. Teum separately totals KakaoTalk, other messaging apps and other apps. It cannot tell whether a message was read. Work and interruption totals need not add up to desk time because their idle rules differ.

## Read the report

Open **Work Report…** from either menu. The report is a snapshot. Refresh with ⌘R or the arrow in the upper-right corner.

- **Hourly activity** shows work in green and breaks in orange. Hover for durations. Click an hour to inspect it, use the arrow keys to move, and click the same hour or press Esc to return to the full day.
- **Apps** and **Tasks** rank each entry by its share of work time, excluding breaks. In the main menu, **Current Task → New Task…** starts a named task. Pick **Unassigned** to stop attributing time to it.
- **Timeline** shows individual work and break intervals. Click a segment of the strip to reveal its row. When filtering an hour, overlapping intervals retain their complete start and end times. A work interval can span app switches, so its credited time can be shorter than its wall-clock duration.

Daily and hourly totals are independent of the 192 most recent intervals. Older data without reliable timestamps contributes to daily totals only. Named tasks, hourly totals and intervals reset at the next local day boundary when the app processes activity.

## Focus suggestions

A suggestion can appear after four estimated notification banners in two minutes, three messaging visits in five minutes, or a previous session with at least two messaging visits or one minute in messaging apps. Suggestions appear at most once a session and at least 30 minutes apart. They stop when a movement reminder is due within two minutes or has already appeared.

Under **Interruptions**, turn off **Detect Notification Bursts** to stop window metadata checks. Turn off **Suggest Do Not Disturb** to disable all suggestions. [Configure the optional shortcut](focus.md) to enable Do Not Disturb with one click.

## Data and removal

Teum stores preferences locally under `io.github.eunhyeokjung.Teum`. It saves changed totals at five-minute intervals and on events such as a task change, sleep or a normal quit. A crash may lose recent work. The current timer and its floating position reset on relaunch.

- **Work Today → Clear Today’s Work** deletes the current totals, task names and intervals. Turning off **Track Work Time** clears those records and stops collection.
- **Interruptions → Clear Interruptions** clears the current and previous interruption summaries. Turning off **Track Interruptions** also clears them. Banner detection is independent.
- To update a source install, choose **Quit Teum**, run `git pull --ff-only` and `make install` in the checkout. The installer refuses to replace a different app at the destination.
- To uninstall, clear the records you want removed, disable **Launch at Login**, quit Teum and move the app to the Trash. Settings and any shortcut you created remain separate.

## Widget prototype

The macOS 14+ WidgetKit prototype is a compile-only target. It is not included in the installed app. Distribution would require embedding and signing the extension and host with a matching App Group and `TeumAppGroup` configuration. The prototype shares timer state, dates and total work minutes, excluding task names and interruption history.
