import AppKit
import ServiceManagement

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
    var screenLocked: () -> Bool = {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true
    }
}

final class TeumApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let goals = [25, 30, 45, 50, 60, 90]
    private let limits = [30, 60, 90, 120, 180]
    private let defaults: UserDefaults
    private let activity: ActivitySource
    private let discoverApps: () -> [WorkApp]
    private let focusShortcut: FocusShortcut
    private let workspace = NSWorkspace.shared
    private var apps: [String: String] = [:]
    private(set) var settings: SettingsWindow?
    private(set) var session = FocusSession()
    private var timer: Timer?
    private var timerHistory = TimerHistory()
    private var blockedBy = Set<String>()
    private var lockEligible = false
    private let reminder = Reminder()
    let menu = NSMenu()
    private let appMenu = NSMenu()
    private var menuOpen = false
    private lazy var status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var summary = SummaryView()
    private(set) lazy var mini = MiniTimerPanel(menu: menu)
    private var miniEnabled = true
    private var miniMode: MiniTimerMode = .elapsed
    private var loggingEnabled = true
    private var tipsEnabled = true
    private var watchBanners = true
    private var advice = FocusAdvice()
    private var savedPrevious: InterruptionLog.Previous?
    private let history: WorkHistory?
    private(set) var work: WorkLedger
    private(set) var workReport: WorkReport?
    private var workEnabled = true
    private var statusSymbol = ""
    #if TEUM_WIDGET
    private let widget = WidgetPublisher()
    #endif

    init(defaults: UserDefaults = .standard, activity: ActivitySource = .init(),
         focusShortcut: FocusShortcut? = nil, history: WorkHistory? = nil,
         discoverApps: @escaping () -> [WorkApp] = { WorkApp.installed() + WorkApp.running() }) {
        self.discoverApps = discoverApps
        self.defaults = defaults
        self.activity = activity
        self.focusShortcut = focusShortcut ?? FocusShortcut(identifier: defaults.string(forKey: "focusShortcutID"))
        self.history = history
        let enabled = !defaults.bool(forKey: "disableWorkTotals")
        self.work = WorkLedger(data: enabled ? defaults.data(forKey: "todayWork") : nil, history: history)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppLanguage.current = AppLanguage(defaults: defaults)
        let saved = defaults.dictionary(forKey: "apps") as? [String: String]
        apps = saved ?? [:]
        let minutes = defaults.integer(forKey: "minutes")
        let limit = defaults.integer(forKey: "idleSeconds")
        if goals.contains(minutes) { session.goal = Double(minutes * 60) }
        if limits.contains(limit) { session.idleLimit = Double(limit) }
        let arguments = CommandLine.arguments
        func seconds(for option: String) -> Int? {
            guard let index = arguments.firstIndex(of: option), index + 1 < arguments.count else { return nil }
            return Int(arguments[index + 1])
        }
        if let elapsed = seconds(for: "--resume-seconds") {
            session.resumeAfterUpdate(seconds: elapsed, followUpIn: seconds(for: "--follow-up-in"))
            timerHistory = TimerHistory(carriedDesk: session.elapsed)
        }
        miniEnabled = !defaults.bool(forKey: "hideMiniTimer")
        miniMode = MiniTimerMode(defaults: defaults)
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
        // A launch during a lock misses the original notification.
        if activity.screenLocked() { blockedBy.insert("lock") }
        refresh()
        if saved == nil { openSettings(onboarding: true) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let settings {
            settings.makeKeyAndOrderFront(nil)
            return false
        }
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

    @objc func workspaceChanged(_ note: Notification) {
        // Display sleep can close an automatic break just before macOS reports
        // the lock. Keep eligibility across that boundary, never its timestamp.
        if blockedBy.isEmpty {
            lockEligible = session.canStartLockBreak(automaticRest: timerHistory.automaticRest)
        }
        var lock: FocusSession.ScreenLockChange?
        switch note.name {
        case NSWorkspace.willSleepNotification: blockedBy.insert("sleep")
        case NSWorkspace.didWakeNotification: blockedBy.remove("sleep")
        case NSWorkspace.screensDidSleepNotification: blockedBy.insert("display")
        case NSWorkspace.screensDidWakeNotification: blockedBy.remove("display")
        case NSWorkspace.sessionDidResignActiveNotification: blockedBy.insert("session")
        case NSWorkspace.sessionDidBecomeActiveNotification: blockedBy.remove("session")
        case .init("com.apple.screenIsLocked"):
            if blockedBy.insert("lock").inserted, lockEligible {
                lock = .locked
                lockEligible = false
            }
        case .init("com.apple.screenIsUnlocked"):
            if blockedBy.remove("lock") != nil { lock = .unlocked }
        default: break
        }
        if blockedBy.isEmpty { lockEligible = false }
        else { reminder.hide() }
        refresh(lock: lock)
    }

    private func refresh(lock: FocusSession.ScreenLockChange? = nil) {
        // Display and sleep notifications can nest inside a single lock. Keep
        // the first boundary until unlock so midnight and the two-hour cutoff
        // are both settled once, without polling the locked session.
        if session.lockStartedAt != nil && blockedBy.contains("lock") { return }
        let frontID = activity.frontApp()
        let name = frontID.flatMap { apps[$0] }
        let selected = name != nil && blockedBy.isEmpty
        let now = activity.now()
        var inputAt: TimeInterval?
        // An app switch can end a break between checks, even with reports off.
        let needsInput = selected || session.started || timerHistory.automaticRest || work.automaticRest
        if needsInput && blockedBy.isEmpty && !session.paused && (session.restEnd ?? 0) <= now {
            let idle = activity.idle()
            if idle.isFinite && idle >= 0 { inputAt = now - idle }
        }
        let wasExtended = session.hasReminded
        let outsideApp = loggingEnabled && blockedBy.isEmpty && !selected ? frontID : nil
        if session.advance(to: now, selected: selected, inputAt: inputAt,
                           outsideApp: outsideApp, blocked: !blockedBy.isEmpty, lock: lock),
           let prompt = session.reminderPrompt {
            showReminder(prompt, preview: false)
        } else if wasExtended && !session.hasReminded {
            reminder.hide()
        }
        timerHistory.record(session, inputAt: inputAt, blocked: !blockedBy.isEmpty)
        renderStatus(app: name)
        if workEnabled {
            let day = work.today.start
            work.record(session, date: Date(), app: name, blocked: !blockedBy.isEmpty, inputAt: inputAt)
            let rolledOver = day != work.today.start
            if rolledOver || lock == .unlocked ||
                (session.automaticRestStart != nil && workReport?.selectedDate != work.today.start) {
                workReport?.display(work.today)
            }
            saveWork(force: rolledOver || !blockedBy.isEmpty || session.paused ||
                     session.automaticRestStart != nil || session.lockBreakStart != nil)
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
        if (menuOpen || miniEnabled),
           let change = TimerReadout.nextChange(session, at: now, history: timerHistory,
                                                mode: menuOpen ? .current : miniMode) {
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
        if !menuOpen, let deadline = session.nextDelay, now < session.time + deadline {
            if miniEnabled { updateMini(at: now) }
            if let sample = advice.nextSample, now + 0.05 >= sample { updateAdvice(at: now) }
            schedule(at: now)
        } else {
            refresh()
        }
    }

    private func updateMini(at now: TimeInterval) {
        let readout = TimerReadout(session, at: now, history: timerHistory, mode: miniMode)
        mini.clock.update(readout, ring: readout.phase == .resting ? .init() : timerHistory.ring(at: now))
    }

    private func renderStatus(app: String?) {
        let image: String
        let state: String
        switch session.phase {
        case .measuring where session.countdownEnd != nil:
            image = "cup.and.saucer"; state = localized("Checking for a break", "휴식 여부 확인 중")
        case .measuring: image = "timer.circle.fill"; state = localized("Tracking desk time", "사용 시간 측정 중")
        case .paused: image = "pause.circle"; state = localized("Timer paused", "타이머 일시 정지")
        case .resting: image = "cup.and.saucer.fill"; state = localized("On a 5-minute break", "5분 휴식 중")
        case .outside, .waiting: image = "timer"; state = localized("Waiting for activity", "입력 대기 중")
        }
        if image != statusSymbol {
            statusSymbol = image
            status.button?.image = symbol(image, size: 16) ?? symbol("timer", size: 16)
            status.button?.toolTip = "Teum · \(state)"
        }
        if menuOpen { summary.update(session, app: app, hasApps: !apps.isEmpty) }
        if miniEnabled && blockedBy.isEmpty {
            updateMini(at: session.time)
            if !mini.isVisible {
                mini.reposition()
                mini.orderFrontRegardless()
            }
        } else if mini.isVisible {
            mini.orderOut(nil)
        }
    }

    private func showReminder(_ prompt: ReminderPrompt, preview: Bool) {
        reminder.show(prompt, preview: preview,
                      avoiding: mini.isVisible ? mini.frame : nil) { [weak self] choice in
            guard let self else { return }
            switch choice {
            case .extend:
                self.refresh()
                guard self.session.hasReminded else { return }
                self.session.extendFocus()
                self.refresh()
            case .rest: self.startRest()
            case .dismiss: self.session.dismissReminder()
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
            add(menu, localized("End Break", "휴식 종료"), "play", #selector(resume))
        } else if session.paused {
            add(menu, localized("Resume Timer", "타이머 재개"), "play", #selector(resume))
        } else {
            let rest = add(menu, localized("Take a 5-Minute Break", "5분 휴식 시작"), nil, #selector(startRest))
            if let cup = Artwork.Icon.coffee.image?.copy() as? NSImage {
                cup.size = NSSize(width: 18, height: 18)
                rest.image = cup
            }
            add(menu, localized("Pause Timer", "타이머 일시 정지"), "pause", #selector(pause))
        }
        add(menu, localized("Reset Timer", "타이머 초기화"), "arrow.counterclockwise", #selector(reset))
        addWorkMenu()
        addInterruptionsMenu()
        menu.addItem(.separator())
        add(menu, localized("Work Apps  ·  \(apps.count)", "업무 앱  ·  \(apps.count)개"), "macwindow").submenu = appMenu
        let goalMenu = NSMenu()
        let limitMenu = NSMenu()
        for minutes in goals {
            let row = add(goalMenu, localized("\(minutes) min", "\(minutes)분"), nil, #selector(changeGoal))
            row.tag = minutes
            row.state = session.goal == Double(minutes * 60) ? .on : .off
        }
        let explanation = add(limitMenu, localized("Stop crediting work after inactivity", "입력이 없을 때 업무 시간 기록을 멈추는 기준"))
        explanation.isEnabled = false
        limitMenu.addItem(.separator())
        for seconds in limits {
            let row = add(limitMenu, durationText(Double(seconds)), nil, #selector(changeLimit))
            row.tag = seconds
            row.state = session.idleLimit == Double(seconds) ? .on : .off
        }
        limitMenu.addItem(.separator())
        add(limitMenu, localized("5 idle minutes reset the reminder", "5분간 입력이 없으면 휴식 알림 기준 초기화")).isEnabled = false
        let goal = String(Int(session.goal / 60)) + localized(" min", "분")
        add(menu, localized("Move Reminder", "휴식 알림") + "  ·  \(goal)", "clock").submenu = goalMenu
        add(menu, localized("Idle Threshold", "입력 대기 시간") + "  ·  \(durationText(session.idleLimit))", "hourglass").submenu = limitMenu
        add(menu, localized("Preview Reminder", "알림 미리 보기"), "bell", #selector(preview))
        menu.addItem(.separator())
        add(menu, localized("Show Mini Timer", "미니 타이머 표시"), nil, #selector(toggleMini)).state = miniEnabled ? .on : .off
        if miniEnabled { add(menu, localized("Move to Top Right", "오른쪽 상단으로 이동"), "arrow.up.right", #selector(pinMini)) }
        let loginState = SMAppService.mainApp.status
        let title = loginState == .requiresApproval
            ? localized("Approve Launch at Login…", "로그인 시 실행 승인…")
            : localized("Launch at Login", "로그인 시 실행")
        add(menu, title, nil, #selector(toggleLogin)).state = loginState == .enabled ? .on : .off
        add(menu, localized("Settings…", "설정…"), "gearshape", #selector(showSettings)).keyEquivalent = ","
        add(menu, localized("Quit Teum", "Teum 종료"), nil, #selector(quit)).keyEquivalent = "q"
    }

    func menuWillOpen(_ requested: NSMenu) {
        if requested === menu { menuOpen = true; refresh() }
    }

    func menuDidClose(_ requested: NSMenu) {
        if requested === menu { menuOpen = false; refresh() }
    }

    private func saveWork(force: Bool = false) {
        guard workEnabled, let data = work.checkpoint(at: activity.now(), force: force) else { return }
        history?.retryWrites()
        defaults.set(data, forKey: "todayWork")
    }

    // Build the ranking only when the menu opens, never during a clock tick.
    private func addWorkMenu() {
        let report = NSMenu()
        let today = work.today
        if workEnabled { add(menu, localized("Work Report…", "업무 리포트…"), "chart.bar.xaxis", #selector(showWorkReport)) }
        let title = workEnabled
            ? localized("Work Today", "오늘의 업무") + "  ·  \(durationText(today.total))"
            : localized("Work Tracking Off", "업무 시간 기록 꺼짐")
        add(menu, title, "chart.bar").submenu = report
        if workEnabled {
            let tasks = NSMenu()
            let current = today.task.map { String($0.prefix(16)) + ($0.count > 16 ? "…" : "") } ?? localized("Unassigned", "미지정")
            add(menu, localized("Current Task  ·  \(current)", "현재 작업  ·  \(current)"), "tag").submenu = tasks
            add(tasks, localized("New Task…", "새 작업…"), "plus", #selector(newTask))
            add(tasks, localized("Unassigned", "미지정"), nil, #selector(chooseTask)).state = today.task == nil ? .on : .off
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
                if values.isEmpty { add(report, localized("No activity yet", "기록 없음")).isEnabled = false }
                for (index, entry) in WorkLedger.ranked(values).enumerated() {
                    let length = durationText(entry.value)
                    let row = add(report, "\(index + 1).  \(entry.key)    \(length)")
                    row.isEnabled = false
                }
                report.addItem(.separator())
            }
            breakdown(localized("By App", "앱별"), today.apps)
            breakdown(localized("By Task", "작업별"), today.tasks)
            if today.unassigned >= 1 {
                add(report, localized("Unassigned", "미지정") + "    \(durationText(today.unassigned))").isEnabled = false
            }
            add(report, localized("Clear Today’s Work", "오늘의 업무 기록 삭제"), nil, #selector(clearWork))
        }
        if workEnabled && history != nil {
            add(report, localized("Clear Past Days…", "지난 날짜의 기록 삭제…"), nil, #selector(clearPastDays))
        }
        add(report, localized("Track Work Time", "업무 시간 기록"), nil, #selector(toggleWork)).state = workEnabled ? .on : .off
    }

    @objc private func showWorkReport() {
        guard workEnabled else { return }
        refresh()
        let window = workReport ?? WorkReport(history: history)
        if workReport == nil, let size = defaults.string(forKey: "reportSize") {
            let wanted = NSSizeFromString(size)
            if let screen = NSScreen.main?.visibleFrame, wanted.width >= window.contentMinSize.width,
               wanted.height >= window.contentMinSize.height {
                window.setContentSize(.init(width: min(wanted.width, screen.width),
                                            height: min(wanted.height, screen.height)))
                window.center()
            }
        }
        workReport = window
        window.onRefresh = { [weak self] in
            guard let self else { return }
            self.refresh()
            self.history?.retryWrites()
            self.workReport?.display(self.work.today)
        }
        window.onClose = { [weak self, weak window] in
            if let size = window?.contentView?.bounds.size {
                self?.defaults.set(NSStringFromSize(size), forKey: "reportSize")
            }
            self?.workReport = nil
        }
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
        alert.messageText = localized("New Task", "새 작업")
        alert.informativeText = localized("Time in selected work apps will count toward this task.", "업무 앱 사용 시간을 이 작업에 기록합니다.")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 265, height: 24))
        field.placeholderString = localized("Checkout redesign", "결제 화면 개편")
        field.maximumNumberOfLines = 1
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: localized("Start", "시작"))
        alert.addButton(withTitle: localized("Cancel", "취소"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn,
              !field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        refresh()
        work.choose(field.stringValue)
        saveWork(force: true)
    }

    @objc private func clearWork() {
        refresh()
        do { try work.clear() }
        catch { NSAlert(error: error).runModal(); return }
        workReport?.display(work.today)
        defaults.removeObject(forKey: "todayWork")
    }

    private func removeHistory(disabling: Bool) -> Bool {
        let prompt = NSAlert()
        prompt.messageText = disabling
            ? localized("Turn off tracking and delete all work records?", "기록을 끄고 모든 업무 기록을 삭제할까요?")
            : localized("Delete all past days?", "지난 날짜의 기록을 모두 삭제할까요?")
        prompt.informativeText = disabling
            ? localized("This removes today’s work and every saved report on this Mac.",
                        "오늘의 업무와 이 Mac에 저장된 모든 업무 리포트가 삭제됩니다.")
            : localized("Today’s work and the running timer will stay intact.", "오늘의 기록과 실행 중인 타이머는 유지됩니다.")
        prompt.addButton(withTitle: localized("Cancel", "취소"))
        prompt.addButton(withTitle: localized("Delete", "삭제")).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        guard prompt.runModal() == .alertSecondButtonReturn else { return false }
        do { try work.clearHistory(); return true }
        catch { NSAlert(error: error).runModal(); return false }
    }

    @objc private func clearPastDays() {
        refresh()
        if removeHistory(disabling: false) { workReport?.goToday() }
    }

    @objc private func toggleWork() {
        if workEnabled, history?.hasDays == true, !removeHistory(disabling: true) { return }
        defaults.set(workEnabled, forKey: "disableWorkTotals")
        if workEnabled {
            workReport?.close()
            workEnabled = false
            work = WorkLedger(history: history)
            defaults.removeObject(forKey: "todayWork")
        } else {
            workEnabled = true
            refresh()
        }
    }

    private func addInterruptionsMenu() {
        let submenu = NSMenu()
        let current = session.interruptions.includingOpenVisit(at: session.time)
        let title = loggingEnabled
            ? localized("Interruptions", "업무 중단") + "  ·  \(current.total.description)"
            : localized("Interruptions Off", "업무 중단 기록 꺼짐")
        add(menu, title, "arrow.left.arrow.right").submenu = submenu
        func section(_ name: String, _ summary: InterruptionSummary) {
            let header = "\(name)  ·  \(summary.total.description)"
            if #available(macOS 14.0, *) {
                submenu.addItem(.sectionHeader(title: header))
            } else {
                add(submenu, header).isEnabled = false
            }
            for (category, value) in [(localized("KakaoTalk", "카카오톡"), summary.kakao),
                                      (localized("Other messaging apps", "기타 메신저"), summary.messenger),
                                      (localized("Other apps", "기타 앱"), summary.other)] {
                add(submenu, "\(category)    \(value.description)").isEnabled = false
            }
            submenu.addItem(.separator())
        }
        if loggingEnabled {
            section(localized("This Session", "현재 세션"), current)
            if let last = session.interruptions.previous { section(localized("Previous Session", "이전 세션"), last.summary) }
            add(submenu, localized("Clear Interruptions", "업무 중단 기록 삭제"), nil, #selector(clearInterruptions))
        }
        add(submenu, localized("Track Interruptions", "업무 중단 기록"), nil, #selector(toggleLogging)).state = loggingEnabled ? .on : .off
        submenu.addItem(.separator())
        add(submenu, localized("Suggest Do Not Disturb", "방해금지 모드 제안"), nil, #selector(toggleTips)).state = tipsEnabled ? .on : .off
        if tipsEnabled {
            let row = add(submenu, localized("Detect Notification Bursts", "연속 알림 감지"), nil, #selector(toggleBanners))
            row.state = watchBanners ? .on : .off
            row.toolTip = localized("Suggest Do Not Disturb after 4 or more banners in 2 minutes", "2분 동안 알림이 4개 이상 표시되면 방해금지 모드 제안")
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

    @objc private func showSettings() { openSettings(onboarding: false) }

    private func openSettings(onboarding: Bool) {
        if settings == nil {
            let window = SettingsWindow(selected: apps, onboarding: onboarding,
                                        language: AppLanguage.current, mode: miniMode, discover: discoverApps)
            window.onSave = { [weak self] language, mode, selected in
                guard let self else { return }
                self.miniMode = mode
                self.defaults.set(mode.rawValue, forKey: MiniTimerMode.key)
                self.defaults.set(language.rawValue, forKey: "language")
                if AppLanguage.current != language {
                    AppLanguage.current = language
                    self.statusSymbol = ""
                    self.mini.clock.translate()
                    self.workReport?.translate()
                }
                self.setApps(selected)
            }
            window.onClose = { [weak self] in self?.settings = nil }
            settings = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    private func setApps(_ selected: [String: String]) {
        apps = selected
        defaults.set(apps, forKey: "apps")
        refresh()
    }

    private func populateApps() {
        appMenu.removeAllItems()
        add(appMenu, localized("Manage Work Apps…", "업무 앱 관리…"), "checklist", #selector(showSettings))
        // While editing, direct changes would be overwritten by the pending selection.
        guard settings == nil else { return }
        appMenu.addItem(.separator())
        let running = Dictionary(WorkApp.running().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let saved = apps.map { WorkApp(id: $0.key, name: $0.value, url: running[$0.key]?.url) }
        let other = running.values.filter { apps[$0.id] == nil }
        for group in [saved, other] where !group.isEmpty {
            for app in group.sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
                let row = add(appMenu, app.name, nil, #selector(toggleApp))
                row.image = app.icon(size: 18)
                row.state = apps[app.id] != nil ? .on : .off
                row.representedObject = app.id
                row.toolTip = app.id
            }
            appMenu.addItem(.separator())
        }
        add(appMenu, localized("Add Another App…", "다른 앱 추가…"), "plus", #selector(chooseApps))
    }

    @objc private func toggleApp(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        var selected = apps
        selected[id] = selected[id] == nil ? item.title : nil
        setApps(selected)
    }

    @objc private func chooseApps() {
        let additions = WorkApp.choose(language: .current)
        guard !additions.isEmpty else { return }
        var selected = apps
        for app in additions where selected[app.id] == nil { selected[app.id] = app.name }
        setApps(selected)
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
        timerHistory = TimerHistory()
        refresh()
    }

    @objc private func preview() {
        showReminder(ReminderPrompt(minutes: Int(session.goal / 60)), preview: true)
    }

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
            alert.messageText = localized("Couldn’t update Launch at Login", "로그인 시 실행 설정을 변경할 수 없습니다")
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
