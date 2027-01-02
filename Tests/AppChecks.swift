import AppKit

/// Run in a separate accessory process. Only the test clock is accelerated.
/// The menu, settings, one-shot timer, panel and buttons are the shipping code.
@main
struct AppChecks {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let suite = "io.github.eunhyeokjung.Teum.tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let selected = ["com.t3tools.t3code", "com.google.Chrome", "app.zen-browser.zen"]
        prefs.set("en", forKey: "language")
        prefs.set(Dictionary(uniqueKeysWithValues: zip(selected, ["T3 Code", "Google Chrome", "Zen"])), forKey: "apps")
        var front = "com.apple.finder"
        var time = 0.0
        var idle = 0.0
        var realStart: TimeInterval?
        var reads = 0
        var scans = 0
        var visibleBanners = Set<UInt32>()
        let feed = ActivitySource(frontApp: { front }, now: {
            time + (realStart.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0)
        }, idle: { reads += 1; return idle }, bannerIDs: { scans += 1; return visibleBanners },
           screenLocked: { false })
        // Exercise the real Process/pipe path without changing the user's Focus.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("shortcuts")
        let calls = directory.appendingPathComponent("shortcuts.calls")
        let mock = """
        #!/bin/sh
        set -eu
        minutes=$(/bin/cat)
        echo "$1|$2|$minutes" >> "$0.calls"
        [ "$minutes" != "25" ] || [ -e "$0.retry" ] || { touch "$0.retry"; exit 1; }
        """
        try! mock.write(to: executable, atomically: true, encoding: .utf8)
        try! FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let testID = UUID().uuidString
        let shortcut = FocusShortcut(identifier: testID, executable: executable)
        func invocations() -> [String] {
            (try? String(contentsOf: calls, encoding: .utf8).split(separator: "\n").map(String.init)) ?? []
        }
        let history = WorkHistory(directory: directory.appendingPathComponent("History"))
        let delegate = TeumApp(defaults: prefs, activity: feed, focusShortcut: shortcut, history: history)
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        // This test drives every foreground change through the synthetic feed.
        // Real app switches can otherwise trigger an extra input read mid-tick.
        NSWorkspace.shared.notificationCenter.removeObserver(
            delegate, name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        precondition(delegate.settings == nil, "A saved selection skips onboarding")
        let root = delegate.menu
        func refresh() { delegate.menuNeedsUpdate(root) }
        func select(_ menu: NSMenu, _ title: String) {
            guard let item = menu.items.first(where: { $0.title == title }), let action = item.action
            else { fatalError("Missing menu item: \(title)") }
            precondition(NSApp.sendAction(action, to: item.target, from: item))
        }
        for _ in 0..<5 {
            refresh()
            delegate.menuWillOpen(root)
            delegate.menuDidClose(root)
        }
        precondition(reads == 0 && scans == 0 && delegate.session.phase == .outside)
        let mini = delegate.mini
        func checkProgress() {
            delegate.menuWillOpen(root)
            let header = root.items.first?.view as! SummaryView
            precondition(header.readout?.fraction == mini.clock.readout?.fraction
                         && header.readout?.overtimeFraction == mini.clock.readout?.overtimeFraction,
                         "The menu and floating clock share both laps")
            delegate.menuDidClose(root)
        }
        precondition(mini.isVisible && !mini.canBecomeKey && !mini.canBecomeMain)
        precondition(mini.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]))
        precondition(mini.clock.readout?.text == "00:00" && mini.frame.size == NSSize(width: 72, height: 26))
        let original = mini.frame
        mini.moveTo(NSPoint(x: original.minX - 88, y: original.minY - 100))
        let moved = mini.frame
        precondition(original != moved)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        precondition(mini.frame == moved && mini.isVisible)
        select(root, "Move to Top Right")
        precondition(mini.frame == original)
        select(root, "Show Mini Timer")
        precondition(!mini.isVisible && prefs.bool(forKey: "hideMiniTimer"))
        _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
        precondition(mini.isVisible && !prefs.bool(forKey: "hideMiniTimer"))
        let picker = root.items.first { $0.title.hasPrefix("Work Apps") }!.submenu!
        delegate.menuNeedsUpdate(picker)
        let ids = picker.items.filter { $0.state == .on }.compactMap { $0.representedObject as? String }
        precondition(Set(ids) == Set(selected))
        precondition(picker.items.filter { $0.state == .on }.allSatisfy { $0.image != nil })
        select(picker, "Zen")
        precondition((prefs.dictionary(forKey: "apps") ?? [:]).count == 2)
        select(picker, "Zen")
        precondition((prefs.dictionary(forKey: "apps") ?? [:]).count == 3)
        let goal = root.items.first { $0.title.hasPrefix("Move Reminder") }!.submenu!
        select(goal, "25 min")
        precondition(delegate.session.goal == 1500)
        select(goal, "45 min")
        precondition(delegate.session.goal == 2700)

        front = selected[0]
        realStart = ProcessInfo.processInfo.systemUptime
        refresh()
        let readsBeforeTick = reads
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.15))
        precondition(mini.clock.readout?.text == "00:01" && reads == readsBeforeTick)
        let start = delegate.session.time
        precondition(scans == 1)
        realStart = nil
        time = start + 10
        refresh()
        select(root, "Pause Timer")
        time = 20
        refresh()
        precondition(abs(delegate.session.elapsed - 10) < 0.0001 && delegate.session.paused)
        precondition(mini.clock.readout?.text == "00:10")
        checkProgress()
        select(root, "Resume Timer")
        time = 30
        refresh()
        precondition(abs(delegate.session.elapsed - 20) < 0.0001)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        let sleepReads = reads
        time = 540
        refresh()
        precondition(delegate.session.elapsed == 0 && reads == sleepReads && !mini.isVisible)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        for i in 1...45 {
            front = selected[i % selected.count]
            time += 59
            refresh()
        }
        precondition(delegate.session.elapsed == 2655)
        // Keep the original 20 seconds of desk time, excluding sleep and pause.
        precondition(mini.isVisible && mini.clock.readout?.text == "44:35")
        precondition(mini.clock.readout?.fraction == 2655.0 / 2700)
        front = "com.kakao.KakaoTalkMac"
        refresh()
        let workBeforeKakao = delegate.work.today.total
        let previousPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        time += 44.75
        realStart = ProcessInfo.processInfo.systemUptime
        refresh()
        func banners() -> [NSWindow] { app.windows.filter { $0.isVisible && $0.contentView is ReminderView } }
        func checkBanner(_ prompt: ReminderPrompt, preview: Bool) {
            precondition(banners().count == 1)
            let card = banners()[0].contentView as! ReminderView
            let fields = card.subviews.compactMap { $0 as? NSTextField }
            precondition(card.preview == preview && !banners()[0].isKeyWindow)
            precondition(fields.contains { $0.stringValue == prompt.heading })
            precondition(fields.contains { $0.stringValue == prompt.message })
            precondition(fields.contains { $0.stringValue.hasPrefix("Preview ·") } == preview)
            precondition(fields.allSatisfy { $0.intrinsicContentSize.width <= $0.bounds.width })
        }
        precondition(banners().isEmpty)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.55))
        precondition(banners().count == 1)
        precondition(delegate.work.today.total == workBeforeKakao)
        precondition(delegate.session.phase == .measuring && mini.clock.readout?.text == "45:20")
        precondition(!banners()[0].frame.intersects(mini.frame))
        precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == previousPID)
        let firstPrompt = delegate.session.reminderPrompt!
        precondition(firstPrompt.stage == .gentle && firstPrompt.minutes == 45)
        select(root, "Preview Reminder")
        checkBanner(firstPrompt, preview: false)
        func choose(_ title: String) {
            let card = banners()[0].contentView!
            let button = card.subviews.compactMap { $0 as? NSButton }.first {
                $0.title == title || $0.accessibilityLabel() == title
            }!
            button.performClick(nil)
        }
        choose("10 More Minutes")
        precondition(banners().isEmpty && delegate.session.hasReminded && delegate.session.elapsed >= 2700)
        precondition(abs(delegate.session.reminderAt - delegate.session.elapsed - 600) < 0.05)
        realStart = nil
        time = delegate.session.time
        // Finish the extension outside messaging so the next session can
        // independently exercise its own previous-session recommendation.
        front = "com.apple.finder"
        refresh()
        checkProgress()
        precondition(mini.clock.readout?.fraction == 1 && mini.clock.readout?.overtimeFraction == 0)
        for _ in 1...10 { time += 59; refresh() }
        precondition(banners().isEmpty)
        checkProgress()
        precondition(mini.clock.readout!.overtimeFraction > 0.2)
        time += delegate.session.reminderAt - delegate.session.elapsed - 0.15
        realStart = ProcessInfo.processInfo.systemUptime
        refresh()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.40))
        let secondPrompt = firstPrompt.next(at: 55, after: .extended)
        checkBanner(secondPrompt, preview: false)
        let due = delegate.session.reminderAt
        choose("Dismiss")
        precondition(banners().isEmpty && delegate.session.reminderAt == due)
        time = delegate.session.time
        realStart = nil
        checkProgress()
        precondition(mini.clock.readout!.overtimeFraction >= 600.0 / 2700)
        for _ in 1...9 { time += 60; refresh() }
        select(root, "Preview Reminder")
        choose("10 More Minutes")
        precondition(delegate.session.reminderPrompt == secondPrompt && delegate.session.reminderAt == due)
        time += 60
        realStart = ProcessInfo.processInfo.systemUptime
        refresh()
        checkBanner(secondPrompt.next(at: 65, after: .dismissed), preview: false)
        choose("Take a Break")
        front = selected[0]
        precondition(banners().isEmpty && delegate.session.phase == .resting)
        precondition(mini.clock.readout?.text == "05:00")
        precondition(mini.clock.readout?.overtimeFraction == 0)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.15))
        precondition(mini.clock.readout?.text == "04:59")
        time += 301
        refresh()
        precondition(delegate.session.phase == .measuring && delegate.session.elapsed == 0)
        time = delegate.session.time
        realStart = nil
        select(root, "Preview Reminder")
        var samplePrompt = ReminderPrompt(minutes: 45)
        checkBanner(samplePrompt, preview: true)
        for minutes in [55, 65, 75, 85] {
            choose("10 More Minutes")
            samplePrompt = samplePrompt.next(at: minutes, after: .extended)
            checkBanner(samplePrompt, preview: true)
            precondition(!delegate.session.hasReminded && delegate.session.restEnd == nil)
        }
        choose("Take a Break")
        precondition(banners().isEmpty && !delegate.session.hasReminded && delegate.session.restEnd == nil)
        let workStart = delegate.work.today.total
        for seconds in [12.0, 21.0] {
            time += 10
            front = "com.kakao.KakaoTalkMac"
            refresh()
            time += seconds
            front = selected[1]
            refresh()
        }
        precondition(abs(delegate.session.elapsed - 53) < 0.01)
        precondition(abs(delegate.work.today.total - workStart - 20) < 0.01)
        let workMenu = root.items.first { $0.title.hasPrefix("Work Today") }!.submenu!
        precondition(workMenu.items.contains { $0.title.contains("T3 Code") })
        let stats = root.items.first { $0.title.hasPrefix("Interruptions") }!.submenu!
        precondition(stats.items.contains { $0.title.contains("KakaoTalk") && $0.title.contains("2 visits · 33s") })
        func tips() -> [NSWindow] { app.windows.filter { $0.isVisible && $0.contentView is SuggestionView } }
        precondition(tips().isEmpty)
        select(root, "Take a 5-Minute Break")
        precondition(tips().isEmpty && prefs.data(forKey: "previousInterruptions") != nil)
        time += 301
        refresh()
        precondition(tips().count == 1 && delegate.session.interruptions.previous?.pendingTip == false)
        precondition(!tips()[0].frame.intersects(mini.frame) && !tips()[0].isKeyWindow)
        func tipButton(_ title: String) -> NSButton {
            tips()[0].contentView!.subviews.compactMap { $0 as? NSButton }.first { $0.title == title }!
        }
        precondition(invocations().isEmpty)
        let enable = tipButton("Turn On for 45 min")
        enable.performClick(nil)
        precondition(!enable.isEnabled)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        precondition(invocations() == ["run|\(testID)|45"])
        refresh()
        precondition(tips().isEmpty)
        let preview = Reminder()
        let sample = delegate.session.interruptions.previous!.summary
        preview.suggestFocus(.previous(sample), minutes: 25, shortcut: shortcut, avoiding: mini.frame)
        tipButton("Dismiss").performClick(nil)
        precondition(tips().isEmpty && invocations().count == 1)
        preview.suggestFocus(.previous(sample), minutes: 25, shortcut: shortcut, avoiding: mini.frame)
        tipButton("Turn On for 25 min").performClick(nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        precondition(invocations().last == "run|\(testID)|25")
        tipButton("Try Again").performClick(nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        precondition(tips().isEmpty && invocations().count == 3)
        let updated = root.items.first { $0.title.hasPrefix("Interruptions") }!.submenu!
        select(updated, "Clear Interruptions")
        precondition(prefs.data(forKey: "previousInterruptions") == nil)
        select(updated, "Track Interruptions")
        time += 10
        front = "com.kakao.KakaoTalkMac"
        refresh()
        time += 12
        front = selected[0]
        refresh()
        precondition(delegate.session.interruptions.current.total.visits == 0)
        precondition(delegate.session.elapsed == 22, "Interruption logging must not gate the clock")
        precondition(delegate.work.today.spans.contains { $0.kind == .manual })
        select(root, "Work Report…")
        weak var report = delegate.workReport
        precondition(report?.isVisible == true)
        select(root, "Work Report…")
        precondition(delegate.workReport === report)
        let customSize = NSSize(width: 655, height: 584)
        report?.setContentSize(customSize)
        report?.close()
        precondition(delegate.workReport == nil)
        select(root, "Work Report…")
        precondition(delegate.workReport?.contentView?.frame.size == customSize)
        precondition(workMenu.items.contains { $0.title == "Clear Past Days…" })
        select(workMenu, "Clear Today’s Work")
        precondition(delegate.work.today.spans.isEmpty)
        let emptyLabels = delegate.workReport?.contentView?.subviews.compactMap { ($0 as? NSTextField)?.stringValue } ?? []
        precondition(emptyLabels.contains("No activity recorded yet"))
        select(workMenu, "Track Work Time")
        precondition(delegate.workReport == nil && prefs.bool(forKey: "disableWorkTotals"))
        precondition(prefs.data(forKey: "todayWork") == nil)
        time += 20
        refresh()
        precondition(delegate.work.today.total == 0 && delegate.session.elapsed == 42)
        precondition(root.items.allSatisfy { $0.title != "Work Report…" })
        let suppressedScans = scans
        select(root, "Take a 5-Minute Break")
        time += 2100
        refresh()
        precondition(scans == suppressedScans && tips().isEmpty, "Honor a successful 45-minute Focus")
        select(root, "Take a 5-Minute Break")
        time += 660
        refresh()
        precondition(scans == suppressedScans + 1)
        select(root, "Show Mini Timer")
        func settings() -> NSMenu { root.items.first { $0.title.hasPrefix("Interruptions") }!.submenu! }
        select(settings(), "Detect Notification Bursts")
        time += 10
        refresh()
        precondition(scans == suppressedScans + 1 && prefs.bool(forKey: "disableBannerDetection"))
        select(settings(), "Detect Notification Bursts")
        for id in 1...3 {
            visibleBanners = [UInt32(id)]
            time += 3
            refresh()
            precondition(tips().isEmpty)
        }
        // The fourth event must wake the same run loop timer even with no clock UI.
        visibleBanners = [4]
        time += 1.9
        realStart = ProcessInfo.processInfo.systemUptime
        refresh()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
        precondition(tips().count == 1 && invocations().count == 3 && !mini.isVisible)
        let probe = BannerWindows(center: .current)
        let panelID = UInt32(tips()[0].windowNumber)
        precondition(probe.sample()?.contains(panelID) == true, "Quartz must detect a real banner-sized test panel")
        precondition(BannerWindows().sample()?.contains(panelID) == false, "Exclude non-system windows")
        let labels = tips()[0].contentView!.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
        precondition(labels.contains(FocusReason.banners.detail))
        tipButton("Dismiss").performClick(nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
        precondition(probe.sample()?.contains(panelID) == false, "Closed panels disappear")
        realStart = nil
        time += 2
        refresh()
        let afterDismiss = scans
        select(root, "Take a 5-Minute Break")
        time += 301
        refresh()
        precondition(tips().isEmpty && scans == afterDismiss && invocations().count == 3)
        precondition(prefs.object(forKey: "focusQuietUntil") is Date)
        select(root, "Take a 5-Minute Break")
        time += 1800
        refresh()
        select(settings(), "Track Interruptions")
        select(settings(), "Detect Notification Bursts")
        let noBanners = scans
        for _ in 1...3 {
            time += 5; front = "com.kakao.KakaoTalkMac"; refresh()
            precondition(tips().isEmpty)
            time += 5; front = selected[2]; refresh()
        }
        precondition(scans == noBanners && tips().count == 1 && invocations().count == 3)
        let messengerLabels = tips()[0].contentView!.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
        precondition(messengerLabels.contains(FocusReason.messenger.detail))
        select(settings(), "Suggest Do Not Disturb")
        precondition(tips().isEmpty && prefs.bool(forKey: "disableFocusTips"))
        // Switch from the default to a real menu choice. Compare both the
        // preview and the actual banner against independently expected text.
        select(root, "Reset Timer")
        select(goal, "50 min")
        precondition(prefs.integer(forKey: "minutes") == 50)
        select(root, "Preview Reminder")
        checkBanner(ReminderPrompt(minutes: 50), preview: true)
        choose("10 More Minutes")
        checkBanner(ReminderPrompt(minutes: 50).next(at: 60, after: .extended), preview: true)
        choose("Dismiss")
        for _ in 1...49 { time += 60; refresh() }
        precondition(banners().isEmpty)
        time += 60
        refresh()
        precondition(delegate.session.reminderPrompt?.heading == "50 minutes already")
        checkBanner(delegate.session.reminderPrompt!, preview: false)
        choose("10 More Minutes")
        for _ in 1...10 { time += 60; refresh() }
        precondition(delegate.session.reminderPrompt?.heading == "That’s 60 minutes now")
        checkBanner(delegate.session.reminderPrompt!, preview: false)
        choose("Take a Break")
        // The ring and the cumulative clock still work when work logging is off.
        time += 300
        front = selected[0]
        refresh()
        select(root, "Reset Timer")
        for _ in 1...50 { time += 60; refresh() }
        precondition(!mini.isVisible && !banners().isEmpty)
        idle = 300
        time += 300
        refresh()
        precondition(banners().isEmpty && !delegate.session.hasReminded)
        idle = 0
        time += 300
        refresh()
        for _ in 1...7 { time += 60; refresh() }
        select(root, "Show Mini Timer")
        precondition(mini.isVisible && mini.clock.readout?.text == "67:00")
        precondition(mini.clock.readout?.progressText == "07:00 / 50:00")
        precondition(abs(delegate.session.elapsed - 420) < 0.001 && delegate.session.reminderAt == 3000)
        checkProgress()
        precondition(mini.clock.readout?.fraction == 420.0 / 3000)
        precondition(prefs.data(forKey: "todayWork") == nil && delegate.work.today.total == 0)
        select(root, "Reset Timer")
        precondition(mini.clock.readout?.text == "00:00" && mini.clock.readout?.fraction == 0)
        select(root, "Take a 5-Minute Break")
        time += 15
        refresh()
        precondition(mini.clock.readout?.text == "04:45")
        checkProgress()
        precondition(mini.clock.readout?.fraction == 15.0 / 300)
        select(root, "Reset Timer")
        precondition(delegate.session.restEnd == nil && mini.clock.readout?.text == "00:00")
        precondition(mini.clock.readout?.fraction == 0)
        // Return to an unselected app between two checks. The last input
        // ends the break even when the work ledger is switched off.
        time += 90
        refresh()
        idle = 300
        time += 300
        refresh()
        let beforeIdleTick = reads
        realStart = ProcessInfo.processInfo.systemUptime
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.35))
        precondition(mini.clock.readout?.text == "06:31", "Elapsed time advances during an automatic break")
        precondition(reads == beforeIdleTick, "A display tick must not sample input")
        realStart = nil
        idle = 598
        time += 298
        refresh()
        front = "com.apple.finder"
        idle = 1
        time += 3
        refresh()
        precondition(mini.clock.readout?.fraction == 0)
        precondition(mini.clock.readout?.text == "11:30" && !delegate.session.started)
        let outsideReads = reads
        time += 30
        refresh()
        precondition(reads == outsideReads && mini.clock.readout?.text == "11:30")

        // Deliver events only to the test delegate. Never lock the user's screen.
        func event(_ name: Notification.Name) { delegate.workspaceChanged(Notification(name: name)) }
        let lock = Notification.Name("com.apple.screenIsLocked")
        let unlock = Notification.Name("com.apple.screenIsUnlocked")
        event(lock)
        time += 40
        event(unlock)
        precondition(mini.clock.readout?.text == "11:30", "No break before a new session")
        front = selected[0]
        idle = 0
        select(root, "Reset Timer")
        time += 30
        event(lock)
        time += 90
        event(unlock)
        precondition(mini.clock.readout?.text == "02:00" && mini.clock.readout?.fraction == 0)
        precondition(prefs.data(forKey: "todayWork") == nil, "The ring also works with logging off")

        refresh()
        let offMenu = root.items.first { $0.title == "Work Tracking Off" }!.submenu!
        select(offMenu, "Track Work Time")
        select(root, "Reset Timer")
        time += 45
        refresh()
        select(root, "Work Report…")
        let open = delegate.workReport!
        let beforeLock = delegate.work.today.total
        let inputReads = reads
        event(lock)
        precondition(!mini.isVisible)
        time += 5
        event(lock)
        time += 5
        event(NSWorkspace.screensDidSleepNotification)
        time += 10
        event(NSWorkspace.willSleepNotification)
        time += 100
        event(NSWorkspace.didWakeNotification)
        time += 55
        event(NSWorkspace.screensDidWakeNotification)
        precondition(reads == inputReads && !mini.isVisible)
        time += 5
        event(unlock)
        event(unlock)
        precondition(mini.isVisible && mini.clock.readout?.text == "03:45" && mini.clock.readout?.fraction == 0)
        precondition(delegate.work.today.total == beforeLock && delegate.session.elapsed == 0)
        let locks = delegate.work.today.spans.filter { $0.screenLock == true }
        precondition(locks.count == 1 && locks[0].seconds == 180)
        let saved = try! JSONDecoder().decode(WorkLedger.Day.self, from: prefs.data(forKey: "todayWork")!)
        precondition(saved == delegate.work.today && delegate.workReport === open)
        func reportLabels(in view: NSView) -> [String] {
            if let label = view as? NSTextField { return [label.stringValue] }
            return view.subviews.flatMap { reportLabels(in: $0) }
        }
        precondition(reportLabels(in: open.contentView!).contains("3m"), "Unlock updates the open report")
        open.close()
        select(root, "Pause Timer")
        event(lock)
        time += 300
        event(unlock)
        precondition(delegate.work.today == saved && mini.clock.readout?.text == "03:45")

        // A display or session notification can close an automatic break
        // before the lock arrives. Only the actual lock adds more rest.
        refresh()
        select(root, "Resume Timer")
        for (sleep, wake) in [
            (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification),
            (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification),
            (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification)
        ] {
            idle = 0
            select(root, "Reset Timer")
            time += 45
            refresh()
            idle = 310
            time += idle
            refresh()
            precondition(delegate.work.automaticRest && mini.clock.readout?.text == "05:55")
            let count = delegate.work.today.spans.filter { $0.screenLock == true }.count
            event(sleep)
            time += 1
            event(lock)
            precondition(delegate.session.lockStartedAt == time)
            time += 60
            event(unlock)
            time += 3
            idle = 0
            event(wake)
            let afterWake = delegate.work.today.spans.filter { $0.screenLock == true }
            precondition(afterWake.count == count + 1 && afterWake.last?.seconds == 60)
            precondition(mini.clock.readout?.text == "06:55" && delegate.session.elapsed == 0)
        }

        // Waking without a lock or new input must discard the earlier eligibility.
        idle = 310
        time += idle
        refresh()
        precondition(delegate.work.automaticRest)
        event(NSWorkspace.screensDidSleepNotification)
        time += 60
        event(NSWorkspace.screensDidWakeNotification)
        let afterSleep = delegate.work.today
        event(lock)
        time += 60
        event(unlock)
        precondition(delegate.work.today == afterSleep && !delegate.session.started)
        let display = CGRect(x: 360, y: -900, width: 1440, height: 900)
        let banner = CGRect(x: 1420, y: -850, width: 360, height: 80)
        precondition(BannerWindows.matches(banner, layer: 23, on: display))
        precondition(!BannerWindows.matches(display, layer: 23, on: display))
        precondition(!BannerWindows.matches(banner, layer: 0, on: display))
        precondition(!BannerWindows.matches(banner.offsetBy(dx: -600, dy: 0), layer: 23, on: display))
        precondition(BannerWindows().sample() != nil, "Quartz metadata query")
        // Simulate an upgrade while the screen is already locked and a
        // selected app is still reported as frontmost.
        var lockedTime = 0.0
        let lockedFeed = ActivitySource(frontApp: { selected[0] }, now: { lockedTime },
            idle: { fatalError("No idle reads during lock") }, bannerIDs: { nil }, screenLocked: { true })
        let lockedApp = TeumApp(defaults: prefs, activity: lockedFeed, focusShortcut: shortcut)
        lockedApp.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        lockedTime += 3600
        lockedApp.menuNeedsUpdate(lockedApp.menu)
        precondition(!lockedApp.session.started && !lockedApp.mini.isVisible)
        print("AppKit checks passed: timers, opt-in, retry, banner burst with hidden clock, messenger return, cooldown, disable, Quartz")
    }
}
