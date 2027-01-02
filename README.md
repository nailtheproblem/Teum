<h1 align="center"><img src="docs/images/banner.png" width="100%" alt="Teum — A break timer for macOS. Five green bars represent 50 minutes of work and one coffee-brown bar represents a 10-minute break."></h1>
<p align="center">Teum is a macOS menu bar timer that starts when you work and reminds you to move.</p>
<p align="center">
  <a href="https://github.com/nailtheproblem/Teum/releases/latest">Download</a> ·
  <a href="docs/guide.md">User guide</a> ·
  <a href="docs/focus.md">Focus setup</a> ·
  <a href="CONTRIBUTING.md">Contributing</a> ·
  <a href="LICENSE">License</a>
</p>

<p align="center"><img src="docs/images/reminder.png" width="324" alt="A 45-minute timer and a movement reminder with buttons for ten more minutes or a break"></p>

A quick chat still counts as time at your desk. Spend 20 minutes in an editor, 5 in a messenger and another 20 in a browser, and Teum reminds you to move at **45 minutes**. If only the editor and browser are work apps, the report shows **40 minutes of work**.

Teum runs on macOS 13 or later. It uses Swift and AppKit, has no third-party dependencies and keeps activity on your Mac.

## Install

### Build from source

Use Xcode 16.3 or compatible macOS developer tools. Run these commands in Terminal to install and launch `~/Applications/Teum.app`. No administrator privileges are needed.

```sh
git clone https://github.com/nailtheproblem/Teum.git
cd Teum
make install
```

### Download the app

[Get the universal ZIP](https://github.com/nailtheproblem/Teum/releases/latest) for Apple silicon and Intel Macs. Unzip the archive and move Teum to your Applications folder.

The downloadable app is ad-hoc signed and has no Apple notarization. If macOS blocks the download, use the source build above. Each release includes a SHA-256 checksum.

## First session

1. On first launch, choose **System Default**, **한국어** or **English**. Browse installed apps by category or search by name. Select individual apps or use **Select All** in a category, then click **Get Started**.
2. Start using a selected app. The clock starts automatically. In **Preview Reminder**, click **10 More Minutes** to try each [reminder stage](docs/guide.md#when-you-keep-working) without changing the timer.
3. Click the small timer or menu bar icon and open **Settings…** to change the language, [mini timer display](docs/guide.md#read-the-mini-timer) or work apps. Click **Save** to apply changes without restarting.
4. Use **Current Task → New Task…** to group work across apps. Task names are optional.

Both timer rings show the current stretch, even when the digits include earlier breaks. With the default goal, the ring fills with mint at 45:00. At 46:00, red starts to cover it clockwise from the top. The ring stays red from 90:00 until the next break or reset.

| Action | What happens |
| --- | --- |
| **10 More Minutes** | The next reminder comes ten minutes after the click. Follow-ups get more direct and use different wording if you close or miss a banner. |
| **Take a Break** | A five-minute countdown begins. Select **End Break** to return early. |
| Leave the Mac idle for five minutes | Teum counts the break from your last input. Work resumes in a new session. |
| Lock the screen during work | When you unlock within two hours, Teum records the whole interval as a break. Longer locks and sleep on its own stay out of the totals. |

## Work report

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/report-dark.png">
    <img src="docs/images/report-light.png" width="510" alt="A horizontal timeline of work and breaks above a breakdown by app, shown with sample data">
  </picture>
</p>

Open **Work Report…** and click the date to pick a day. Dots mark days with recorded activity. The arrows beside the date move one day at a time. **Today** brings you back.

The **Activity timeline** shows the whole day above a closer view of the hours you worked. Click an hour or drag across either strip to select a range. Drag again in the lower strip to narrow it down to the minute. **Apps**, **Tasks** and **Sessions** follow the selection. The **≈** symbol marks estimates where the saved data lacks detail.

Use the arrow keys or scroll sideways to move the range by an hour. Press Esc to cancel a drag or clear the selection. Press ⌘R to refresh. The report remembers its size when you close it. The screenshots use sample data.

## Privacy and limitations

- Teum reads the foreground app and time since the last input. It does not record keystrokes, screen images, messages, window titles or URLs. It cannot detect posture. Reading without input for five minutes can count as a break.
- Settings, daily totals, up to 192 work and break intervals per day and interruption summaries stay on your Mac. Completed days are kept until you clear them. There is no analytics SDK, account or network service.
- Optional **Do Not Disturb** suggestions use messaging app switches and estimates of notification bursts. The banner heuristic uses visible Notification Center window metadata. It can miss brief, grouped or silent notifications.
- Enabling Do Not Disturb from a suggestion requires a [local shortcut](docs/focus.md). Teum runs it only after you click the button. All core timer and report features work without the shortcut.

See the [user guide](docs/guide.md) for controls, data removal, updates and known limitations.

## Development

```sh
make build       # Build the native app in .build/
make check       # Test the timer and ledger, run load checks and compile the widget prototype
make check-ui    # Exercise the AppKit views in a logged-in desktop session
make package     # Build a universal ZIP and SHA-256 checksum
```

The WidgetKit prototype is separate from the shipping app. See [Contributing](CONTRIBUTING.md) for the source layout and test workflow.

## License

**[MIT with Commons Clause 1.0](LICENSE)** applies as a single license. Personal and internal use, modification and free redistribution with the required notices are permitted. The license excludes selling Teum and charging for products or services whose value comes entirely or substantially from its functionality.

Teum is source-available with a sales restriction. See the [full terms](LICENSE) and [Commons Clause FAQ](https://commonsclause.com/).
