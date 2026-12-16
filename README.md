<p align="center"><img src="docs/images/icon.png" width="96" alt=""></p>
<h1 align="center">Teum</h1>
<p align="center">A macOS menu bar timer that starts when you work and reminds you to move.</p>
<p align="center">
  <a href="https://github.com/EunHyeokJung/Teum/releases/latest">Download</a> ·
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
git clone https://github.com/EunHyeokJung/Teum.git
cd Teum
make install
```

### Download the app

[Get the universal ZIP](https://github.com/EunHyeokJung/Teum/releases/latest) for Apple silicon and Intel Macs. Unzip the archive and move Teum to your Applications folder.

The downloadable app is ad-hoc signed and has no Apple notarization. If macOS blocks the download, use the source build above. Each release includes a SHA-256 checksum.

## First session

1. Click the small timer in the top-right corner or the menu bar icon.
2. Open **Work Apps** and select the apps that count as work. The defaults are T3 Code, Google Chrome and Zen. Use **Add Another App…** for other installed apps.
3. Start using a selected app. The clock starts automatically. **Preview Reminder** shows the break controls without changing the timer.
4. Use **Current Task → New Task…** to group work across apps. Task names are optional.

| Action | What happens |
| --- | --- |
| **10 More Minutes** | The next reminder comes after another ten minutes at your desk. Ignoring a reminder also schedules a follow-up. |
| **Take a Break** | A five-minute countdown begins. Select **End Break** to return early. |
| Leave the Mac idle for five minutes | Teum counts the break from your last input. Work resumes in a new session. |
| Lock the screen or put the Mac to sleep | The timer pauses. Sleep time is excluded from work. |

## Work report

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/report-dark.png">
    <img src="docs/images/report-light.png" width="510" alt="Hourly work in green, breaks in orange and time by app, shown with sample data">
  </picture>
</p>

Open **Work Report…** to see the day by app, task or session. Hover over an hour for exact durations. Click a bar to filter the breakdown, move with the arrow keys and press Esc to return to the full day. Press ⌘R to refresh. The screenshots use synthetic data rendered by the app’s own views.

## Privacy and limitations

- Teum reads the foreground app and time since the last input. It does not record keystrokes, screen images, messages, window titles or URLs. It cannot detect posture. Reading without input for five minutes can count as a break.
- Settings, daily totals, up to 192 recent work and break intervals and interruption summaries stay on your Mac. There is no analytics SDK, account or network service.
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
