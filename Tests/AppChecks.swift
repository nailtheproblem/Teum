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
        var front = "com.apple.finder"
        var time = 0.0
        var realStart: TimeInterval?
        var reads = 0
        var scans = 0
        var visibleBanners = Set<UInt32>()
        let feed = ActivitySource(frontApp: { front }, now: {
            time + (realStart.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0)
        }, idle: { reads += 1; return 0 }, bannerIDs: { scans += 1; return visibleBanners })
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
        let delegate = TeumApp(defaults: prefs, activity: feed, focusShortcut: shortcut)
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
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
        precondition(mini.isVisible && mini.clock.readout?.text == "44:15")
        front = "com.kakao.KakaoTalkMac"
        refresh()
        let workBeforeKakao = delegate.work.today.total
        let previousPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        time += 44.75
        realStart = ProcessInfo.processInfo.systemUptime
        refresh()
        func banners() -> [NSWindow] { app.windows.filter { $0.isVisible && $0.contentView is ReminderView } }
        precondition(banners().isEmpty)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.55))
        precondition(banners().count == 1)
        precondition(delegate.work.today.total == workBeforeKakao)
        precondition(delegate.session.phase == .measuring && mini.clock.readout?.text == "45:00")
        precondition(!banners()[0].frame.intersects(mini.frame))
        precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == previousPID)
        func choose(_ title: String) {
            let card = banners()[0].contentView!
            let button = card.subviews.compactMap { $0 as? NSButton }.first { $0.title == title }!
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
        for _ in 1...10 { time += 59; refresh() }
        precondition(banners().isEmpty)
        time += delegate.session.reminderAt - delegate.session.elapsed - 0.15
        realStart = ProcessInfo.processInfo.systemUptime
        refresh()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.40))
        precondition(banners().count == 1)
        choose("Take a Break")
        front = selected[0]
        precondition(banners().isEmpty && delegate.session.phase == .resting)
        precondition(mini.clock.readout?.text == "05:00")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.15))
        precondition(mini.clock.readout?.text == "04:59")
        time += 301
        refresh()
        precondition(delegate.session.phase == .measuring && delegate.session.elapsed == 0)
        time = delegate.session.time
        realStart = nil
        for title in ["10 More Minutes", "Take a Break"] {
            select(root, "Preview Reminder")
            let fields = banners()[0].contentView!.subviews.compactMap { $0 as? NSTextField }
            precondition(fields.contains { $0.stringValue == "Preview · 45-minute reminder" })
            precondition(fields.allSatisfy { $0.intrinsicContentSize.width <= $0.bounds.width })
            choose(title)
            precondition(!delegate.session.hasReminded && delegate.session.restEnd == nil)
        }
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
        report?.close()
        precondition(delegate.workReport == nil)
        select(root, "Work Report…")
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
        let display = CGRect(x: 360, y: -900, width: 1440, height: 900)
        let banner = CGRect(x: 1420, y: -850, width: 360, height: 80)
        precondition(BannerWindows.matches(banner, layer: 23, on: display))
        precondition(!BannerWindows.matches(display, layer: 23, on: display))
        precondition(!BannerWindows.matches(banner, layer: 0, on: display))
        precondition(!BannerWindows.matches(banner.offsetBy(dx: -600, dy: 0), layer: 23, on: display))
        precondition(BannerWindows().sample() != nil, "Quartz metadata query")
        print("AppKit checks passed: timers, opt-in, retry, banner burst with hidden clock, messenger return, cooldown, disable, Quartz")
    }
}
