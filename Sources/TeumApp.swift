import AppKit
import ServiceManagement
import UniformTypeIdentifiers

struct ActivitySource {
    var frontApp: () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var now: () -> TimeInterval = { [origin = ContinuousClock.now] in
        let delta = origin.duration(to: .now).components
        return Double(delta.seconds) + Double(delta.attoseconds) / 1e18
    }
    var idle: () -> TimeInterval = {
        // kCGAnyInputEventType: only elapsed seconds, never key codes,
        // text, pointer coordinates, tab titles, URLs or screen contents.
        CGEventSource.secondsSinceLastEventType(
            .combinedSessionState, eventType: CGEventType(rawValue: UInt32.max)!
        )
    }
    var bannerIDs: () -> Set<UInt32>? = BannerWindows().sample
}

final class TeumApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let initialApps = [
        "com.t3tools.t3code": "T3 Code",
        "com.google.Chrome": "Google Chrome",
        "app.zen-browser.zen": "Zen"
    ]
    private let goals = [25, 30, 45, 50, 60, 90]
    private let limits = [30, 60, 90, 120, 180]
    private let defaults: UserDefaults
    private let activity: ActivitySource
    private let focusShortcut: FocusShortcut
    private let workspace = NSWorkspace.shared
    private var apps = initialApps
    private(set) var session = FocusSession()
    private var timer: Timer?
    private var blockedBy = Set<String>()
    private let reminder = Reminder()
    let menu = NSMenu()
    private let appMenu = NSMenu()
    private var menuOpen = false
    private lazy var status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var summary = SummaryView()
    private(set) lazy var mini = MiniTimerPanel(menu: menu)
    private var miniEnabled = true
    private var loggingEnabled = true
    private var tipsEnabled = true
    private var watchBanners = true
    private var advice = FocusAdvice()
    private var savedPrevious: InterruptionLog.Previous?
    private(set) var work: WorkLedger
    private(set) var workReport: WorkReport?
    private var workEnabled = true
    private var statusSymbol = ""
    #if TEUM_WIDGET
    private let widget = WidgetPublisher()
    #endif

    init(defaults: UserDefaults = .standard, activity: ActivitySource = .init(),
         focusShortcut: FocusShortcut? = nil) {
        self.defaults = defaults
        self.activity = activity
        self.focusShortcut = focusShortcut ?? FocusShortcut(identifier: defaults.string(forKey: "focusShortcutID"))
        self.work = WorkLedger(data: defaults.data(forKey: "todayWork"))
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let saved = defaults.dictionary(forKey: "apps") as? [String: String] { apps = saved }
        let minutes = defaults.integer(forKey: "minutes")
        let limit = defaults.integer(forKey: "idleSeconds")
        if goals.contains(minutes) { session.goal = Double(minutes * 60) }
        if limits.contains(limit) { session.idleLimit = Double(limit) }
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--resume-seconds"), index + 1 < arguments.count,
           let seconds = Int(arguments[index + 1]) {
            session.resumeAfterUpdate(seconds: seconds)
        }
        miniEnabled = !defaults.bool(forKey: "hideMiniTimer")
        loggingEnabled = !defaults.bool(forKey: "disableInterruptions")
        workEnabled = !defaults.bool(forKey: "disableWorkTotals")
        tipsEnabled = !defaults.bool(forKey: "disableFocusTips")
        watchBanners = !defaults.bool(forKey: "disableBannerDetection")
        if let until = defaults.object(forKey: "focusQuietUntil") as? Date {
            let remaining = min(until.timeIntervalSinceNow, 90 * 60)
            if remaining > 0 { advice.suppress(until: activity.now() + remaining) }
        }
        if loggingEnabled, let data = defaults.data(forKey: "previousInterruptions") {
            savedPrevious = try? JSONDecoder().decode(InterruptionLog.Previous.self, from: data)
            session.interruptions.previous = savedPrevious
        }

        menu.delegate = self
        appMenu.delegate = self
        status.menu = menu
        status.button?.setAccessibilityLabel("Teum")
        let center = workspace.notificationCenter
        center.addObserver(self, selector: #selector(screenChanged),
                           name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.willSleepNotification,
                     NSWorkspace.didWakeNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(workspaceChanged), name: .init(name), object: nil,
                suspensionBehavior: .deliverImmediately
            )
        }
        refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        setMiniEnabled(true)
        mini.reposition(reset: true)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        let now = activity.now()
        if workEnabled {
            var ending = session
            ending.advance(to: now, selected: false, inputAt: nil, blocked: true)
            work.record(ending, date: Date(), app: nil, blocked: true)
        }
        #if TEUM_WIDGET
        widget.publish(session, work: work, stopping: true)
        #endif
        saveWork(force: true)
        session.interruptions.returned(at: now)
        if session.interruptions.current.total.visits > 0 { session.interruptions.finish() }
        saveInterruptions()
    }

    private func saveInterruptions() {
        let previous = loggingEnabled ? session.interruptions.previous : nil
        guard previous != savedPrevious else { return }
        savedPrevious = previous
        if let previous, let data = try? JSONEncoder().encode(previous) {
            defaults.set(data, forKey: "previousInterruptions")
        } else {
            defaults.removeObject(forKey: "previousInterruptions")
        }
    }

    @objc private func screenChanged(_ note: Notification) {
        advice.resetBaseline()
        guard miniEnabled, blockedBy.isEmpty else { return }
        mini.reposition()
        mini.orderFrontRegardless()
    }

    @objc private func workspaceChanged(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification: blockedBy.insert("sleep")
        case NSWorkspace.didWakeNotification: blockedBy.remove("sleep")
        case NSWorkspace.screensDidSleepNotification: blockedBy.insert("display")
        case NSWorkspace.screensDidWakeNotification: blockedBy.remove("display")
        case NSWorkspace.sessionDidResignActiveNotification: blockedBy.insert("session")
        case NSWorkspace.sessionDidBecomeActiveNotification: blockedBy.remove("session")
        case .init("com.apple.screenIsLocked"): blockedBy.insert("lock")
        case .init("com.apple.screenIsUnlocked"): blockedBy.remove("lock")
        default: break
        }
        if !blockedBy.isEmpty { reminder.hide() }
        refresh()
    }

    private func refresh() {
        let frontID = activity.frontApp()
        let name = frontID.flatMap { apps[$0] }
        let selected = name != nil && blockedBy.isEmpty
        let now = activity.now()
        var inputAt: TimeInterval?
        if (selected || session.started || work.automaticRest) && blockedBy.isEmpty && !session.paused && (session.restEnd ?? 0) <= now {
            let idle = activity.idle()
            if idle.isFinite && idle >= 0 { inputAt = now - idle }
        }
        let wasExtended = session.hasReminded
        let outsideApp = loggingEnabled && blockedBy.isEmpty && !selected ? frontID : nil
        if session.advance(to: now, selected: selected, inputAt: inputAt,
                           outsideApp: outsideApp, blocked: !blockedBy.isEmpty),
           blockedBy.isEmpty {
            showReminder(preview: false)
        } else if wasExtended && !session.hasReminded {
            reminder.hide()
        }
        renderStatus(app: name)
        if workEnabled {
            let day = work.today.start
            work.record(session, date: Date(), app: name, blocked: !blockedBy.isEmpty, inputAt: inputAt)
            if day != work.today.start { workReport?.display(work.today) }
            saveWork(force: !blockedBy.isEmpty || session.paused || session.automaticRestStart != nil)
        }
        #if TEUM_WIDGET
        widget.publish(session, work: work)
        #endif
        updateAdvice(at: now)
        saveInterruptions()
        schedule(at: now)
    }

    private func updateAdvice(at now: TimeInterval) {
        let canPresent = !menuOpen && !reminder.isVisible
        let previous = session.interruptions.previous
        let pending = previous?.pendingTip == true && loggingEnabled
        let reason = advice.update(at: now, session: session, enabled: tipsEnabled,
                                   watchBanners: watchBanners, canPresent: canPresent,
                                   previous: pending ? previous?.summary : nil, sample: activity.bannerIDs)
        if pending, canPresent, let cutoff = session.workCutoff, now < cutoff {
            // A suppressed suggestion should never reappear much later.
            _ = session.interruptions.takeTip()
        }
        guard let reason else { return }
        rememberQuietPeriod(at: now)
        let minutes = Int(session.goal / 60)
        reminder.suggestFocus(reason, minutes: minutes, shortcut: focusShortcut,
                              avoiding: mini.isVisible ? mini.frame : nil) { [weak self] in
            guard let self else { return }
            let time = self.activity.now()
            self.advice.suppress(until: time + Double(minutes * 60))
            self.rememberQuietPeriod(at: time)
        }
    }

    private func rememberQuietPeriod(at now: TimeInterval) {
        let until = Date(timeIntervalSinceNow: advice.quietUntil - now)
        defaults.set(until, forKey: "focusQuietUntil")
    }

    private func schedule(at now: TimeInterval) {
        timer?.invalidate()
        timer = nil
        guard blockedBy.isEmpty, let nextCheck = session.nextDelay else { return }
        var delay = session.time + nextCheck - now
        if (menuOpen || miniEnabled), let change = TimerReadout.nextChange(session, at: now) {
            delay = min(delay, change)
        } else if let sample = advice.nextSample {
            delay = min(delay, sample - now)
        }
        let next = Timer(timeInterval: max(0.02, delay), target: self,
                         selector: #selector(tick), userInfo: nil, repeats: false)
        if session.phase == .waiting { next.tolerance = 0.2 }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    @objc private func tick() {
        let now = activity.now()
        // A visible clock needs new digits each second, not a new input query.
        if !menuOpen, let deadline = session.nextDelay,
           now < session.time + deadline, session.phase == .measuring || session.countdownEnd != nil {
            if miniEnabled { mini.clock.update(TimerReadout(session, at: now)) }
            if let sample = advice.nextSample, now + 0.05 >= sample { updateAdvice(at: now) }
            schedule(at: now)
        } else {
            refresh()
        }
    }

    private func renderStatus(app: String?) {
        let image: String
        let state: String
        switch session.phase {
        case .measuring where session.countdownEnd != nil:
            image = "cup.and.saucer"; state = "Checking for a break"
        case .measuring: image = "timer.circle.fill"; state = "Tracking desk time"
        case .paused: image = "pause.circle"; state = "Timer paused"
        case .resting: image = "cup.and.saucer.fill"; state = "On a 5-minute break"
        case .outside, .waiting: image = "timer"; state = "Waiting for activity"
        }
        if image != statusSymbol {
            statusSymbol = image
            status.button?.image = symbol(image, size: 16) ?? symbol("timer", size: 16)
            status.button?.toolTip = "Teum · \(state)"
        }
        if menuOpen { summary.update(session, app: app, hasApps: !apps.isEmpty) }
        if miniEnabled && blockedBy.isEmpty {
            mini.clock.update(TimerReadout(session, at: session.time))
            if !mini.isVisible {
                mini.reposition()
                mini.orderFrontRegardless()
            }
        } else if mini.isVisible {
            mini.orderOut(nil)
        }
    }

    private func showReminder(preview: Bool) {
        let minutes = preview ? Int(session.goal / 60) : Int((session.elapsed + 0.000_001) / 60)
        reminder.show(minutes: minutes, preview: preview,
                      avoiding: mini.isVisible ? mini.frame : nil) { [weak self] choice in
            guard let self else { return }
            switch choice {
            case .extend:
                self.refresh()
                guard self.session.hasReminded else { return }
                self.session.extendFocus()
                self.refresh()
            case .rest: self.startRest()
            }
        }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ requested: NSMenu) {
        if requested === appMenu { populateApps(); return }
        guard requested === menu else { return }
        refresh()
        menu.removeAllItems()
        let header = NSMenuItem()
        header.view = summary
        menu.addItem(header)
        menu.addItem(.separator())
        if session.phase == .resting {
            add(menu, "End Break", "play", #selector(resume))
        } else if session.paused {
            add(menu, "Resume Timer", "play", #selector(resume))
        } else {
            add(menu, "Take a 5-Minute Break", "cup.and.saucer", #selector(startRest))
            add(menu, "Pause Timer", "pause", #selector(pause))
        }
        add(menu, "Reset Timer", "arrow.counterclockwise", #selector(reset))
        addWorkMenu()
        addInterruptionsMenu()
        menu.addItem(.separator())
        add(menu, "Work Apps  ·  \(apps.count)", "macwindow").submenu = appMenu
        let goalMenu = NSMenu()
        let limitMenu = NSMenu()
        for minutes in goals {
            let row = add(goalMenu, "\(minutes) min", nil, #selector(changeGoal))
            row.tag = minutes
            row.state = session.goal == Double(minutes * 60) ? .on : .off
        }
        let explanation = add(limitMenu, "Stop crediting work after inactivity")
        explanation.isEnabled = false
        limitMenu.addItem(.separator())
        for seconds in limits {
            let row = add(limitMenu, durationText(Double(seconds)), nil, #selector(changeLimit))
            row.tag = seconds
            row.state = session.idleLimit == Double(seconds) ? .on : .off
        }
        limitMenu.addItem(.separator())
        add(limitMenu, "5 minutes of inactivity resets desk time").isEnabled = false
        add(menu, "Move Reminder  ·  \(Int(session.goal / 60)) min", "clock").submenu = goalMenu
        add(menu, "Idle Threshold  ·  \(durationText(session.idleLimit))", "hourglass").submenu = limitMenu
        add(menu, "Preview Reminder", "bell", #selector(preview))
        menu.addItem(.separator())
        add(menu, "Show Mini Timer", nil, #selector(toggleMini)).state = miniEnabled ? .on : .off
        if miniEnabled { add(menu, "Move to Top Right", "arrow.up.right", #selector(pinMini)) }
        let loginState = SMAppService.mainApp.status
        let title = loginState == .requiresApproval ? "Approve Launch at Login…" : "Launch at Login"
        add(menu, title, nil, #selector(toggleLogin)).state = loginState == .enabled ? .on : .off
        add(menu, "Quit Teum", nil, #selector(quit)).keyEquivalent = "q"
    }

    func menuWillOpen(_ requested: NSMenu) {
        if requested === menu { menuOpen = true; refresh() }
    }

    func menuDidClose(_ requested: NSMenu) {
        if requested === menu { menuOpen = false; refresh() }
    }

    private func saveWork(force: Bool = false) {
        guard workEnabled, let data = work.checkpoint(at: activity.now(), force: force) else { return }
        defaults.set(data, forKey: "todayWork")
    }

    // Build the ranking only when the menu opens, never during a clock tick.
    private func addWorkMenu() {
        let report = NSMenu()
        let today = work.today
        if workEnabled { add(menu, "Work Report…", "chart.bar.xaxis", #selector(showWorkReport)) }
        let title = workEnabled ? "Work Today  ·  \(durationText(today.total))" : "Work Tracking Off"
        add(menu, title, "chart.bar").submenu = report
        if workEnabled {
            let tasks = NSMenu()
            let current = today.task.map { String($0.prefix(16)) + ($0.count > 16 ? "…" : "") } ?? "Unassigned"
            add(menu, "Current Task  ·  \(current)", "tag").submenu = tasks
            add(tasks, "New Task…", "plus", #selector(newTask))
            add(tasks, "Unassigned", nil, #selector(chooseTask)).state = today.task == nil ? .on : .off
            var names = Set(today.tasks.keys)
            if let task = today.task { names.insert(task) }
            for name in names.sorted() {
                let row = add(tasks, name, nil, #selector(chooseTask))
                row.representedObject = name
                row.state = today.task == name ? .on : .off
            }
            func breakdown(_ heading: String, _ values: [String: TimeInterval]) {
                if #available(macOS 14.0, *) { report.addItem(.sectionHeader(title: heading)) }
                else { add(report, heading).isEnabled = false }
                if values.isEmpty { add(report, "No activity yet").isEnabled = false }
                for (index, entry) in WorkLedger.ranked(values).enumerated() {
                    let length = durationText(entry.value)
                    let row = add(report, "\(index + 1).  \(entry.key)    \(length)")
                    row.isEnabled = false
                }
                report.addItem(.separator())
            }
            breakdown("By App", today.apps)
            breakdown("By Task", today.tasks)
            if today.unassigned >= 1 {
                add(report, "Unassigned    \(durationText(today.unassigned))").isEnabled = false
            }
            add(report, "Clear Today’s Work", nil, #selector(clearWork))
        }
        add(report, "Track Work Time", nil, #selector(toggleWork)).state = workEnabled ? .on : .off
    }

    @objc private func showWorkReport() {
        guard workEnabled else { return }
        refresh()
        let window = workReport ?? WorkReport()
        workReport = window
        window.onRefresh = { [weak self] in
            guard let self else { return }
            self.refresh()
            self.workReport?.display(self.work.today)
        }
        window.onClose = { [weak self] in self?.workReport = nil }
        window.display(work.today)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func chooseTask(_ sender: NSMenuItem) {
        refresh()
        work.choose(sender.representedObject as? String)
        saveWork(force: true)
    }

    @objc private func newTask() {
        let alert = NSAlert()
        alert.messageText = "New Task"
        alert.informativeText = "Time in selected work apps will count toward this task."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 265, height: 24))
        field.placeholderString = "Checkout redesign"
        field.maximumNumberOfLines = 1
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: "Start")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn,
              !field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        refresh()
        work.choose(field.stringValue)
        saveWork(force: true)
    }

    @objc private func clearWork() {
        refresh()
        work.clear()
        workReport?.display(work.today)
        defaults.removeObject(forKey: "todayWork")
    }

    @objc private func toggleWork() {
        defaults.set(workEnabled, forKey: "disableWorkTotals")
        if workEnabled {
            workReport?.close()
            workEnabled = false
            work = WorkLedger()
            defaults.removeObject(forKey: "todayWork")
        } else {
            workEnabled = true
            refresh()
        }
    }

    private func addInterruptionsMenu() {
        let submenu = NSMenu()
        let current = session.interruptions.includingOpenVisit(at: session.time)
        let title = loggingEnabled ? "Interruptions  ·  \(current.total.description)" : "Interruptions Off"
        add(menu, title, "arrow.left.arrow.right").submenu = submenu
        func section(_ name: String, _ summary: InterruptionSummary) {
            let header = "\(name)  ·  \(summary.total.description)"
            if #available(macOS 14.0, *) {
                submenu.addItem(.sectionHeader(title: header))
            } else {
                add(submenu, header).isEnabled = false
            }
            for (category, value) in [("KakaoTalk", summary.kakao), ("Other messaging apps", summary.messenger),
                                      ("Other apps", summary.other)] {
                add(submenu, "\(category)    \(value.description)").isEnabled = false
            }
            submenu.addItem(.separator())
        }
        if loggingEnabled {
            section("This Session", current)
            if let last = session.interruptions.previous { section("Previous Session", last.summary) }
            add(submenu, "Clear Interruptions", nil, #selector(clearInterruptions))
        }
        add(submenu, "Track Interruptions", nil, #selector(toggleLogging)).state = loggingEnabled ? .on : .off
        submenu.addItem(.separator())
        add(submenu, "Suggest Do Not Disturb", nil, #selector(toggleTips)).state = tipsEnabled ? .on : .off
        if tipsEnabled {
            let row = add(submenu, "Detect Notification Bursts", nil, #selector(toggleBanners))
            row.state = watchBanners ? .on : .off
            row.toolTip = "Suggest Do Not Disturb after 4 or more banners in 2 minutes"
        }
    }

    @objc private func toggleTips() {
        tipsEnabled.toggle()
        defaults.set(!tipsEnabled, forKey: "disableFocusTips")
        if !tipsEnabled { reminder.hideSuggestion() }
        refresh()
    }

    @objc private func toggleBanners() {
        watchBanners.toggle()
        defaults.set(!watchBanners, forKey: "disableBannerDetection")
        if !watchBanners { reminder.hideSuggestion() }
        refresh()
    }

    @objc private func clearInterruptions() {
        session.interruptions = InterruptionLog()
        advice.clearSignals()
        saveInterruptions()
        refresh()
    }

    @objc private func toggleLogging() {
        loggingEnabled.toggle()
        defaults.set(!loggingEnabled, forKey: "disableInterruptions")
        if !loggingEnabled { clearInterruptions() }
    }

    @discardableResult
    private func add(_ parent: NSMenu, _ title: String, _ icon: String? = nil,
                     _ action: Selector? = nil) -> NSMenuItem {
        let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
        row.target = self
        if let icon { row.image = symbol(icon) }
        parent.addItem(row)
        return row
    }

    private func populateApps() {
        appMenu.removeAllItems()
        // Enumerate only while opening the picker. No running-app history.
        var other: [String: String] = [:]
        for app in workspace.runningApplications where app.activationPolicy == .regular {
            guard let id = app.bundleIdentifier, let name = app.localizedName,
                  apps[id] == nil, id != Bundle.main.bundleIdentifier else { continue }
            other[id] = name
        }
        for group in [apps, other] where !group.isEmpty {
            for (id, name) in group.sorted(by: { $0.value.localizedStandardCompare($1.value) == .orderedAscending }) {
                let row = add(appMenu, name, nil, #selector(toggleApp))
                row.state = apps[id] != nil ? .on : .off
                row.representedObject = id
                row.toolTip = id
            }
            appMenu.addItem(.separator())
        }
        add(appMenu, "Add Another App…", "plus", #selector(chooseApps))
    }

    @objc private func toggleApp(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        apps[id] = apps[id] == nil ? item.title : nil
        defaults.set(apps, forKey: "apps")
        refresh()
    }

    @objc private func chooseApps() {
        let chooser = NSOpenPanel()
        chooser.allowedContentTypes = [.applicationBundle]
        chooser.allowsMultipleSelection = true
        chooser.canChooseDirectories = false
        chooser.directoryURL = URL(fileURLWithPath: "/Applications")
        chooser.prompt = "Add"
        chooser.title = "Select Work Apps"
        NSApp.activate(ignoringOtherApps: true)
        guard chooser.runModal() == .OK else { return }
        for url in chooser.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier else { continue }
            apps[id] = url.deletingPathExtension().lastPathComponent
        }
        defaults.set(apps, forKey: "apps")
        refresh()
    }

    @objc private func changeGoal(_ item: NSMenuItem) {
        refresh()
        session.goal = Double(item.tag * 60)
        defaults.set(item.tag, forKey: "minutes")
        refresh()
    }

    @objc private func changeLimit(_ item: NSMenuItem) {
        refresh()
        session.idleLimit = Double(item.tag)
        defaults.set(item.tag, forKey: "idleSeconds")
        refresh()
    }

    @objc private func startRest() {
        refresh()
        reminder.hide()
        session.beginRest()
        refresh()
        saveWork(force: true)
    }

    @objc private func pause() {
        refresh()
        reminder.hide()
        session.setPaused(true)
        refresh()
    }

    @objc private func resume() {
        session.setPaused(false)
        refresh()
        saveWork(force: true)
    }

    @objc private func reset() {
        refresh()
        reminder.hide()
        session.reset()
        refresh()
    }

    @objc private func preview() { showReminder(preview: true) }

    private func setMiniEnabled(_ enabled: Bool) {
        miniEnabled = enabled
        defaults.set(!enabled, forKey: "hideMiniTimer")
        refresh()
    }

    @objc private func toggleMini() { setMiniEnabled(!miniEnabled) }
    @objc private func pinMini() { mini.reposition(reset: true) }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t update Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
