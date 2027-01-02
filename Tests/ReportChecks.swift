import AppKit

@main struct ReportChecks {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        precondition(Artwork.day != nil && Artwork.dusk != nil && Artwork.day !== Artwork.dusk)
        precondition(Artwork.Icon.allCases.allSatisfy { $0.image?.isValid == true })
        try renderReminder()
        try renderTimerHistory()
        checkTimerEdges()
        try checkReminderLayouts()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let archive = WorkHistory(directory: directory)
        let report = WorkReport(history: archive)
        let calendar = Calendar.current
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 8))!
        var day = WorkLedger.Day(start: calendar.startOfDay(for: morning))
        var date = morning
        func span(_ min: Int, _ kind: WorkLedger.Span.Kind, _ task: String? = nil, app: String = "T3 Code") {
            let seconds = Double(min * 60)
            let end = date.addingTimeInterval(seconds)
            day.append(.init(kind: kind, start: date, end: end, seconds: seconds, task: task),
                       continuing: false, app: kind == .work ? app : nil)
            if kind == .work {
                day.apps[app, default: 0] += seconds
                if let task { day.tasks[task, default: 0] += seconds }
            }
            date = end
        }
        func find<T: NSView>(_ type: T.Type, _ view: NSView? = nil) -> [T] {
            let children = (view ?? report.contentView!).subviews
            return children.compactMap { $0 as? T } + children.flatMap { find(type, $0) }
        }
        func save(_ name: String) throws {
            let view = report.contentView!
            view.layoutSubtreeIfNeeded()
            let refresh = find(NSButton.self).first { $0.toolTip == localized("Refresh (⌘R)", "새로고침 (⌘R)") }!
            let hit = view.superview?.hitTest(view.convert(.init(x: refresh.frame.midX, y: refresh.frame.midY), to: nil))
            precondition(hit === refresh, "Refresh must be clickable below the title bar")
            let clipped = view.subviews.compactMap { $0 as? NSTextField }.filter { $0.intrinsicContentSize.width > $0.frame.width }
            precondition(clipped.isEmpty, "No clipped summary labels")
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/\(name).png"))
        }
        func snapshot(_ name: String, _ time: Date, dark: Bool = false) throws {
            report.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            report.display(day, asOf: time)
            try save(name)
        }
        func tab(_ index: Int) {
            let tabs = find(NSSegmentedControl.self).first!
            tabs.selectedSegment = index
            precondition(tabs.sendAction(tabs.action, to: tabs.target))
        }
        func press(_ view: NSView, x: CGFloat, y: CGFloat) {
            let pos = view.convert(.init(x: x, y: y), to: nil)
            let click = NSEvent.mouseEvent(with: .leftMouseDown, location: pos, modifierFlags: [],
                                           timestamp: 0, windowNumber: report.windowNumber,
                                           context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            view.mouseDown(with: click)
        }
        func labels() -> [String] { find(NSTextField.self).map(\.stringValue) }
        try snapshot("empty",date)
        span(42, .work, "Interface design")
        span(7, .automatic)
        span(32, .work, "Interface design", app: "Zen")
        span(5, .manual)
        span(24, .work, app: "Google Chrome")
        let data = ActivityDay(day)
        precondition(data.hours.count == 24 && data.missing == 0)
        precondition(data.hours[8].work == 53 * 60 && data.hours[8].rest == 7 * 60)
        precondition(data.hours[9].work == 45 * 60 && data.hours[9].rest == 5 * 60)
        let named = data.breakdown(hour: nil, byTask: true)
        precondition(named.map(\.name) == ["Interface design", "Unassigned"] && named.map(\.seconds) == [4440, 1440])
        precondition(data.breakdown(hour: 9, byTask: false).first?.name == "Google Chrome")
        precondition(data.breakdown(hour: 7, byTask: false).isEmpty)
        date = date.addingTimeInterval(19 * 60)
        span(44, .work, "Timer development")
        span(8, .manual)
        span(37, .work, "Timer development")
        date = date.addingTimeInterval(64 * 60)
        span(19, .work, "Research", app: "Google Chrome")
        span(6, .manual)
        span(44, .work, "Timer development")
        span(12, .automatic)
        span(38, .work, "Research", app: "Zen")
        date = date.addingTimeInterval(26 * 60)
        span(40, .work, "Documentation", app: "Google Chrome")
        span(9, .automatic)
        span(27, .work, "Documentation", app: "Zen")
        AppLanguage.current = .korean
        try snapshot("day-ko", date)
        precondition(labels().contains("오늘의 활동") && labels().contains("5시간 47분"))
        AppLanguage.current = .english
        try snapshot("day", date)
        precondition(find(ReportLandscape.self).first?.scene === Artwork.day)
        try snapshot("day-dark", date, dark: true)
        precondition(find(ReportLandscape.self).first?.scene === Artwork.dusk)
        date = date.addingTimeInterval(36 * 60)
        span(32, .work, "Timer development")
        span(5, .manual)
        span(24, .work)
        try snapshot("evening", date)
        precondition(find(ReportLandscape.self).first?.scene === Artwork.dusk)
        try snapshot("dark", date.addingTimeInterval(2*3600), dark: true)
        precondition(labels().contains("T3 Code") && labels().contains("Zen"))
        func action(_ label: String) -> NSButton {
            guard let button = find(NSButton.self).first(where: { $0.toolTip == label }) else { fatalError("Missing: \(label)") }
            let centre = button.convert(.init(x: button.bounds.midX, y: button.bounds.midY), to: nil)
            let hit = report.contentView?.superview?.hitTest(centre)
            precondition(hit === button, "Button is obscured: \(label)")
            return button
        }
        func arrow(_ code: UInt16) {
            let key = code == 123 ? "\u{f702}" : "\u{f703}"
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                                         timestamp: 0, windowNumber: report.windowNumber, context: nil,
                                         characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
            precondition(report.performKeyEquivalent(with: event))
        }
        let originalChart = find(ActivityChart.self).first!
        precondition(report.styleMask.contains(.resizable))
        precondition(!action("Next day").isEnabled)
        arrow(124)
        precondition(originalChart.selection == 8 && report.firstResponder === originalChart)
        action("Next hour").performClick(nil)
        precondition(originalChart.selection == 9 && labels().contains("Google Chrome"))
        action("Previous hour").performClick(nil)
        precondition(originalChart.selection == 8)
        arrow(123)
        precondition(originalChart.selection == 7)
        let dragStart = 15 + (originalChart.bounds.width - 54) / 24 * 8.5
        press(originalChart, x: dragStart, y: 72)
        let dragEnd = originalChart.convert(.init(x: dragStart + (originalChart.bounds.width - 54) / 24, y: 72), to: nil)
        let drag = NSEvent.mouseEvent(with: .leftMouseDragged, location: dragEnd, modifierFlags: [],
                                      timestamp: 0, windowNumber: report.windowNumber,
                                      context: nil, eventNumber: 2, clickCount: 1, pressure: 1)!
        originalChart.mouseDragged(with: drag)
        precondition(originalChart.selection == 9)
        originalChart.mouseUp(with: drag)
        func wheel(_ value: Int32) {
            let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                             wheel1: 0, wheel2: value, wheel3: 0)!
            originalChart.scrollWheel(with: NSEvent(cgEvent: cg)!)
        }
        wheel(26)
        precondition(originalChart.selection == 8)
        wheel(-26)
        precondition(originalChart.selection == 9)
        let originalSize = report.contentView!.bounds.size
        tab(2)
        for (size, name) in [(NSSize(width: 560, height: 520), "compact"), (NSSize(width: 960, height: 850), "wide")] {
            report.setContentSize(size)
            try save(name)
            precondition(report.contentView!.bounds.size == size)
            precondition(originalChart === find(ActivityChart.self).first && originalChart.selection == 9)
            precondition(originalChart.bounds.width == size.width - 68)
            precondition(find(NSSegmentedControl.self).first?.selectedSegment == 2)
            let scroll = find(NSScrollView.self).first!
            precondition(scroll.documentView?.frame.width == size.width - 68 && scroll.bounds.height >= 45)
            let bar = find(NSView.self).first { $0.accessibilityLabel() == "Work and breaks in chronological order" }!
            precondition(bar.frame.width == size.width - 66)
            press(bar, x: bar.bounds.maxX - 2, y: 4)
            precondition(action("Next hour").isEnabled)
        }
        report.setContentSize(originalSize)
        tab(0)
        originalChart.choose(nil)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: day.start)!
        var previous = WorkLedger.Day(start: yesterday)
        previous.apps = ["Test editor": 1200]
        previous.append(.init(kind: .work, start: yesterday.addingTimeInterval(28800),
                              end: yesterday.addingTimeInterval(30000), seconds: 1200, task: nil),
                        continuing: false, app: "Test editor")
        archive.save(previous)
        action("Previous day").performClick(nil)
        precondition(report.selectedDate == yesterday && labels().contains("Test editor"))
        precondition(action("Next day").isEnabled)
        arrow(124)
        report.display(day, asOf: date)
        precondition(find(ActivityChart.self).first?.selection == 8 && report.selectedDate == yesterday)
        try save("past")
        report.setContentSize(report.contentMinSize)
        try save("past-compact")
        report.setContentSize(originalSize)
        action("Previous day").performClick(nil)
        precondition(labels().contains("No activity on this day"))
        precondition(find(ActivityChart.self).isEmpty)
        action("Next day").performClick(nil)
        precondition(find(ActivityChart.self).first?.selection == nil)
        report.orderFront(nil)
        action("Choose a date").performClick(nil)
        let months = app.windows.compactMap { $0.contentView }.flatMap { find(ReportCalendar.self, $0) + [$0 as? ReportCalendar].compactMap { $0 } }
        guard let month = months.first else { fatalError("Calendar did not open") }
        let buttons = { find(NSButton.self, month) }
        precondition(buttons().first { $0.title == "17" }?.isEnabled == false)
        precondition(buttons().first { $0.title == "15" }?.accessibilityLabel()?.contains("recorded activity") == true)
        let bitmap = month.bitmapImageRepForCachingDisplay(in: month.bounds)!
        month.cacheDisplay(in: month.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/calendar.png"))
        buttons().first { $0.toolTip == "Previous month" }!.performClick(nil)
        precondition(buttons().first { $0.title == "30" }?.isEnabled == true)
        buttons().first { $0.toolTip == "Next month" }!.performClick(nil)
        buttons().first { $0.title == "16" }!.performClick(nil)
        precondition(report.selectedDate == day.start && labels().contains("Google Chrome"))
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: day.start)!
        report.selectDate(tomorrow)
        precondition(report.selectedDate == day.start)
        report.selectDate(yesterday)
        report.display(WorkLedger.Day(start: tomorrow), asOf: tomorrow)
        precondition(report.selectedDate == yesterday && labels().contains("Test editor"))
        report.display(day, asOf: date)
        report.orderOut(nil)
        report.selectDate(yesterday)
        AppLanguage.current = .korean
        report.translate()
        precondition(report.selectedDate == yesterday && labels().contains("Test editor"))
        action("오늘").performClick(nil)
        precondition(report.selectedDate == day.start)
        AppLanguage.current = .english
        report.translate()
        let chart = find(ActivityChart.self).first!
        let x = 15 + (chart.bounds.width - 54) / 24 * 8.5
        press(chart, x: x, y: 72)
        precondition(chart.selection == 8 && labels().contains("42m") && !labels().contains("Google Chrome"))
        try save("selected")
        press(chart, x: x, y: 72)
        precondition(chart.selection == nil && labels().contains("Google Chrome"))
        precondition(chart.accessibilityPerformIncrement() && chart.selection == 8)
        precondition(chart.accessibilityPerformDecrement() && chart.selection == 7)
        precondition(labels().contains("No work recorded for this hour."))
        precondition(chart.accessibilityPerformIncrement() && chart.selection == 8)
        tab(1)
        precondition(labels().contains("Interface design") && labels().contains("100%"))
        try snapshot("selected-task", date)
        precondition(find(ActivityChart.self).first?.selection == 8)
        report.cancelOperation(nil)
        precondition(find(ActivityChart.self).first?.selection == nil && labels().contains("Unassigned"))
        try save("tasks")
        tab(2)
        try save("history")
        let flow = find(NSView.self).first { $0.accessibilityLabel() == "Work and breaks in chronological order" }!
        press(flow, x: 8, y: 5)
        let button = find(NSButton.self).first { $0.title == "Oldest" }!
        button.performClick(nil)
        precondition(find(NSButton.self).contains { $0.title == "Newest" })
        for i in 0..<210 { span(1, i % 2 == 0 ? .manual : .work, String(repeating: "Extended title ", count: 10)) }
        precondition(day.spans.count == 192 && ActivityDay(day).missing < 0.001)
        try snapshot("many", date)
        tab(1)
        try save("long-task")
        tab(0)
        day = WorkLedger.Day(start: calendar.startOfDay(for: morning))
        day.apps = ["Earlier version": 3300]
        try snapshot("legacy", date)
        precondition(labels().contains("Earlier version") && ActivityDay(day).missing == 3300)
        var refreshed = false
        report.onRefresh = { refreshed = true }
        find(NSButton.self).first { $0.toolTip == localized("Refresh (⌘R)", "새로고침 (⌘R)") }!.performClick(nil)
        precondition(refreshed)
        report.close()
        print("WorkReport: hourly keys, buttons, drag and scroll, resize, calendar, archived reports, sorting and refresh")
    }

    @MainActor private static func checkReminderLayouts() throws {
        let language = AppLanguage.current
        defer { AppLanguage.current = language }
        for lang in [AppLanguage.english, .korean] {
            AppLanguage.current = lang
            for session in 0..<3 {
                for reply in ReminderPrompt.Response.allCases {
                    var prompt = ReminderPrompt(minutes: 90, session: UInt64(session))
                    for _ in 0..<4 {
                        for preview in [false, true] {
                            let card = ReminderView(prompt, preview: preview)
                            for field in card.subviews.compactMap({ $0 as? NSTextField }) {
                                precondition(field.intrinsicContentSize.width <= field.bounds.width,
                                             "Clipped reminder: \(field.stringValue)")
                            }
                            let icon = card.subviews.compactMap { $0 as? NSImageView }.first
                            precondition(icon?.image != nil)
                        }
                        prompt = prompt.next(at: prompt.minutes + 10, after: reply)
                    }
                }
            }
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 324, height: 488),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            let container = panel.contentView!
            var prompt = ReminderPrompt(minutes: 45)
            for index in 0..<4 {
                let card = ReminderView(prompt, preview: false)
                card.setFrameOrigin(NSPoint(x: 0, y: (3 - index) * 124))
                container.addSubview(card)
                prompt = prompt.next(at: prompt.minutes + 10, after: .extended)
            }
            for dark in [false, true] {
                panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                panel.displayIfNeeded()
                let bitmap = container.bitmapImageRepForCachingDisplay(in: container.bounds)!
                container.cacheDisplay(in: container.bounds, to: bitmap)
                let name = "reminders-\(lang.rawValue)" + (dark ? "-dark" : "")
                try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/\(name).png"))
            }
        }
    }

    @MainActor private static func renderTimerHistory() throws {
        let language = AppLanguage.current
        defer { AppLanguage.current = language }
        let window = MiniTimerPanel(menu: NSMenu())
        let timer = window.clock
        let compact = window.frame
        var session = FocusSession()
        var history = TimerHistory()
        func observe(_ time: Double, _ input: Double) {
            session.advance(to: time, selected: true, inputAt: input)
            history.record(session, inputAt: input, blocked: false)
        }
        func snapshot(_ name: String, _ mode: MiniTimerMode, _ expected: String) throws {
            let readout = TimerReadout(session, at: session.time, history: history, mode: mode)
            precondition(readout.text == expected)
            let ring = readout.phase == .resting ? TimerHistory.Ring() : history.ring(at: session.time)
            timer.update(readout, ring: ring)
            precondition(timer.bounds.size == window.frame.size && window.frame.height == 26)
            precondition(window.frame.maxX == compact.maxX && window.frame.maxY == compact.maxY)
            if expected.count == 5 { precondition(window.frame == compact) }
            for dark in [false, true] {
                AppLanguage.current = dark ? .korean : .english
                timer.translate()
                let label = readout.phase == .resting ? localized("Break remaining", "남은 휴식 시간") : mode.title(.current)
                let value = timer.accessibilityValue() as! String
                precondition(value.hasPrefix(label + " " + expected))
                if ring.rest == 600 || ring.idle == 600 {
                    let duration = ring.rest == 600 ? localized("Break 10m", "휴식 10분") : localized("Idle 10m", "입력 공백 10분")
                    let tip = timer.view(timer, stringForToolTip: 0, point: .zero, userData: nil)
                    precondition(value.contains(duration) && tip.contains(duration))
                }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.displayIfNeeded()
                let bitmap = timer.bitmapImageRepForCachingDisplay(in: timer.bounds)!
                timer.cacheDisplay(in: timer.bounds, to: bitmap)
                let path = ".build/mini-" + name + (dark ? "-dark" : "") + ".png"
                try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
            }
        }
        for t in stride(from: 0.0, through: 3000, by: 30) { observe(t, t) }
        let desk = (session, history)
        observe(3060, 3000)
        try snapshot("countdown", .elapsed, "04:00")
        observe(3300, 3000)
        precondition(session.nextDelay == 4)
        for mode in MiniTimerMode.allCases {
            let change = TimerReadout.nextChange(session, at: 3300.25, history: history, mode: mode)
            precondition(change == (mode == .elapsed ? 0.75 : nil))
        }
        for t in stride(from: 3600.0, through: 4020, by: 60) { observe(t, t) }
        try snapshot("elapsed", .elapsed, "67:00")
        try snapshot("desk", .desk, "57:00")
        try snapshot("current", .current, "07:00")
        precondition(TimerReadout(session, at: session.time).text == "07:00")
        observe(4025, 4025)
        try snapshot("rest", .elapsed, "67:05")
        (session, history) = desk
        for t in stride(from: 3060.0, through: 3600, by: 60) {
            observe(t, t.truncatingRemainder(dividingBy: 120) == 0 ? t : t - 60)
        }
        for t in stride(from: 3660.0, through: 4020, by: 60) { observe(t, t) }
        observe(4025, 4025)
        try snapshot("idle", .elapsed, "67:05")
        for t in stride(from: 4080.0, through: 5940, by: 60) { observe(t, t) }
        observe(5999, 5999)
        try snapshot("99-59", .elapsed, "99:59")
        observe(6000, 6000)
        try snapshot("long", .elapsed, "100:00")
        let threeDigits = window.frame
        precondition(threeDigits.width > compact.width, "Make room for the third minute digit")
        observe(6180, 6180)
        observe(6364, 6364)
        try snapshot("106-04", .elapsed, "106:04")
        precondition(window.frame == threeDigits)
        observe(6424, 6364)
        try snapshot("idle-after-long", .elapsed, "04:00")
        observe(6425, 6425)
        try snapshot("resumed-long", .elapsed, "107:05")
        precondition(window.frame == threeDigits)
        for t in stride(from: 6480.0, through: 60000, by: 60) { observe(t, t) }
        try snapshot("1000-00", .desk, "1000:00")
        precondition(window.frame.width > threeDigits.width)
        session.beginRest()
        try snapshot("break-after-long", .current, "05:00")
    }

    @MainActor private static func checkTimerEdges() {
        let window = MiniTimerPanel(menu: NSMenu())
        let timer = window.clock
        var session = FocusSession()
        session.advance(to: 0, selected: true, inputAt: 0)
        var history = TimerHistory()
        history.record(session, inputAt: 0, blocked: false)
        // Exercise both edges on each available display, including negative origins.
        for screen in NSScreen.screens {
            let area = screen.visibleFrame
            for left in [true, false] {
                let x = left ? area.minX : area.maxX - window.frame.width
                window.moveTo(NSPoint(x: x, y: area.midY))
                let anchor = window.frame
                for seconds in [5999, 6000, 6364, 888 * 60 + 58, 59999, 60000, 0] {
                    let now = Double(seconds)
                    let reading = TimerReadout(session, at: now)
                    timer.update(reading, ring: history.ring(at: now))
                    precondition(area.contains(window.frame) && window.frame.minY == anchor.minY)
                    precondition(left ? window.frame.minX == anchor.minX : window.frame.maxX == anchor.maxX)
                    if seconds < 6000 { precondition(window.frame == anchor) }
                    checkTimerInsets(timer, reading.text)
                }
            }
        }
    }

    @MainActor private static func checkTimerInsets(_ timer: MiniTimerView, _ text: String) {
        let bitmap = timer.bitmapImageRepForCachingDisplay(in: timer.bounds)!
        timer.cacheDisplay(in: timer.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / timer.bounds.width
        // Find the white digits in the centre band, excluding the pill's border.
        let columns = Int(2 * scale)..<(bitmap.pixelsWide - Int(2 * scale))
        let rows = Int(7 * scale)..<Int(19 * scale)
        func hasDigit(_ x: Int) -> Bool {
            rows.contains { y in bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!.redComponent > 0.7 }
        }
        let first = columns.first(where: hasDigit)!
        let last = columns.last(where: hasDigit)!
        // The ring reaches 22.7 pt. Leave three clear points and a full trailing inset.
        let trailing = CGFloat(bitmap.pixelsWide - 1 - last) / scale
        precondition(CGFloat(first) / scale >= 26 && (6...13).contains(trailing),
                     "Unexpected digit spacing at \(text), \(scale)×")
    }

    // Generate documentation from the shipping views. Never capture the desktop
    // or read a real preferences domain when making public screenshots.
    @MainActor private static func renderReminder() throws {
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 324, height: 150),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .aqua)
        let container = window.contentView!
        let timer = MiniTimerView()
        timer.setFrameOrigin(NSPoint(x: 252, y: 124))
        var session = FocusSession()
        session.advance(to: 0, selected: true, inputAt: 0)
        var history = TimerHistory()
        history.record(session, inputAt: 0, blocked: false)
        timer.update(TimerReadout(session, at: session.goal), ring: history.ring(at: session.goal))
        container.addSubview(timer)
        container.addSubview(ReminderView(ReminderPrompt(minutes: 45), preview: false))
        window.displayIfNeeded()
        let bitmap = container.bitmapImageRepForCachingDisplay(in: container.bounds)!
        container.cacheDisplay(in: container.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/reminder.png"))
    }
}
