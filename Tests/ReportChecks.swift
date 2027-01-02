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
        func pointer(_ type: NSEvent.EventType, _ view: NSView, x: CGFloat, y: CGFloat) {
            let pos = view.convert(.init(x: x, y: y), to: nil)
            let event = NSEvent.mouseEvent(with: type, location: pos, modifierFlags: [],
                                           timestamp: 0, windowNumber: report.windowNumber,
                                           context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            case .leftMouseUp: view.mouseUp(with: event)
            default: fatalError("Unexpected test event")
            }
        }
        func press(_ view: NSView, x: CGFloat, y: CGFloat) {
            pointer(.leftMouseDown, view, x: x, y: y)
            pointer(.leftMouseUp, view, x: x, y: y)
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
        let named = data.breakdown(data.all, byTask: true)
        precondition(named.map(\.name) == ["Interface design", "Unassigned"] && named.map(\.seconds) == [4440, 1440])
        precondition(data.breakdown(data.hours[9], byTask: false).first?.name == "Google Chrome")
        precondition(data.breakdown(data.hours[7], byTask: false).isEmpty)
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
        precondition(originalChart.selectedHour == 8 && report.firstResponder === originalChart)
        action("Next hour").performClick(nil)
        precondition(originalChart.selectedHour == 9 && labels().contains("Google Chrome"))
        action("Previous hour").performClick(nil)
        precondition(originalChart.selectedHour == 8)
        arrow(123)
        precondition(originalChart.selectedHour == 7)
        let dragStart = originalChart.overview.width / 24 * 8.5
        let dragEnd = originalChart.overview.width / 24 * 9.5
        let dragY = originalChart.overview.midY
        let expected = DateInterval(start: morning.addingTimeInterval(1800), duration: 3600)
        pointer(.leftMouseDown, originalChart, x: dragStart, y: dragY)
        pointer(.leftMouseDragged, originalChart, x: dragEnd, y: dragY)
        precondition(originalChart.preview == expected && originalChart.selectedHour == 7)
        precondition(originalChart.detailRange == data.interval(7), "Preview keeps the existing scale")
        try save("range-preview")
        pointer(.leftMouseUp, originalChart, x: dragEnd, y: dragY)
        precondition(originalChart.preview == nil && originalChart.selection == expected)
        precondition(originalChart.detailRange == expected && originalChart.selectedHour == nil)
        precondition(originalChart.summary.totals.rest == 12 * 60)
        precondition(action("Show all hours").title == "08:30 – 09:30")
        precondition(labels().contains { $0.contains("estimated") } && labels().contains { $0.hasPrefix("≈") })
        try save("range-selected")
        arrow(124)
        precondition(originalChart.selection == DateInterval(start: expected.end, duration: 3600))
        arrow(123)
        precondition(originalChart.selection == expected)
        tab(1)
        precondition(labels().contains("44m") && labels().contains("4m") && !labels().contains { $0.hasPrefix("≈") })
        tab(2)
        let detailY = originalChart.detail.midY
        let unit = originalChart.detail.width / 60
        let originalRows = find(NSScrollView.self).first!.documentView!
        let beforeDrag = find(NSScrollView.self).first!.contentView.bounds.origin
        let narrow = DateInterval(start: morning.addingTimeInterval(40 * 60), duration: 15 * 60)
        func startReverseDrag() {
            pointer(.leftMouseDown, originalChart, x: unit * 25, y: detailY)
            pointer(.leftMouseDragged, originalChart, x: unit * 10, y: detailY)
            precondition(originalChart.preview == narrow && originalChart.detailRange == expected)
            precondition(find(NSScrollView.self).first?.documentView === originalRows)
            precondition(find(NSScrollView.self).first?.contentView.bounds.origin == beforeDrag,
                         "A drag starting on a session must not inspect or scroll it")
        }
        startReverseDrag()
        try save("range-detail-preview")
        report.cancelOperation(nil)
        pointer(.leftMouseUp, originalChart, x: unit * 10, y: detailY)
        precondition(originalChart.selection == expected && originalChart.preview == nil)
        startReverseDrag()
        report.windowDidResignKey(.init(name: NSWindow.didResignKeyNotification))
        pointer(.leftMouseUp, originalChart, x: unit * 10, y: detailY)
        precondition(originalChart.selection == expected && originalChart.preview == nil)
        startReverseDrag()
        pointer(.leftMouseUp, originalChart, x: unit * 10, y: detailY)
        precondition(originalChart.detailRange == narrow && originalChart.summary.totals.rest == 420)
        precondition(originalChart.accessibilityValueDescription()?.contains("08:40 – 08:55") == true)
        precondition(find(NSScrollView.self).first?.documentView?.bounds.height == 150,
                     "Only the three overlapping sessions remain")
        precondition(labels().contains("08:40 – 08:42") && labels().contains("08:49 – 08:55"))
        let clipped = find(NSTextField.self).first { $0.stringValue == "08:40 – 08:42" }
        precondition(clipped?.toolTip?.contains("08:00 – 08:42") == true && clipped?.accessibilityHelp()?.contains("42m") == true)
        try save("range-sessions")
        // Narrow the selection again to precisely the seven-minute break.
        pointer(.leftMouseDown, originalChart, x: unit * 8, y: detailY)
        pointer(.leftMouseDragged, originalChart, x: unit * 36, y: detailY)
        pointer(.leftMouseUp, originalChart, x: unit * 36, y: detailY)
        precondition(originalChart.summary.totals.work == 0 && originalChart.summary.totals.rest == 420)
        tab(0)
        precondition(labels().contains("Break time  ·  7m") && !labels().contains("Zen"))
        try save("range-only-break")
        action("Show all hours").performClick(nil)
        precondition(originalChart.selection == nil && labels().contains("Zen"))
        // Horizontal movement under the threshold must remain a click.
        pointer(.leftMouseDown, originalChart, x: dragEnd, y: dragY)
        pointer(.leftMouseDragged, originalChart, x: dragEnd - 1, y: dragY)
        pointer(.leftMouseUp, originalChart, x: dragEnd - 1, y: dragY)
        precondition(originalChart.selectedHour == 9)
        // A drag can leave the strip vertically or end outside the day.
        pointer(.leftMouseDown, originalChart, x: dragEnd, y: dragY)
        pointer(.leftMouseDragged, originalChart, x: originalChart.bounds.width + 50, y: detailY)
        pointer(.leftMouseUp, originalChart, x: originalChart.bounds.width + 50, y: detailY)
        precondition(originalChart.selection?.end == data.dayRange.end)
        precondition(action("Show all hours").title == "09:30 – 24:00")
        press(originalChart, x: dragEnd, y: dragY)
        precondition(originalChart.selectedHour == 9)
        func wheel(_ value: Int32) {
            let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                             wheel1: 0, wheel2: value, wheel3: 0)!
            originalChart.scrollWheel(with: NSEvent(cgEvent: cg)!)
        }
        wheel(26)
        precondition(originalChart.selectedHour == 8)
        wheel(-26)
        precondition(originalChart.selectedHour == 9)
        let originalSize = report.contentView!.bounds.size
        tab(2)
        for (size, name) in [(NSSize(width: 560, height: 520), "compact"), (NSSize(width: 960, height: 850), "wide")] {
            report.setContentSize(size)
            try save(name)
            precondition(report.contentView!.bounds.size == size)
            precondition(originalChart === find(ActivityChart.self).first && originalChart.selectedHour == 9)
            precondition(originalChart.bounds.width == size.width - 68)
            precondition(find(NSSegmentedControl.self).first?.selectedSegment == 2)
            let scroll = find(NSScrollView.self).first!
            precondition(scroll.documentView?.frame.width == size.width - 68 && scroll.bounds.height >= 45)
            precondition(originalChart.detail.width == size.width - 68)
            precondition(originalChart.detailRange == data.interval(9))
            press(originalChart, x: originalChart.detail.midX, y: originalChart.detail.midY)
            precondition(originalChart.selectedHour == 9)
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
        precondition(find(ActivityChart.self).first?.selectedHour == 8 && report.selectedDate == yesterday)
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
        let x = chart.overview.width / 24 * 8.5
        press(chart, x: x, y: chart.overview.midY)
        precondition(chart.selectedHour == 8 && labels().contains("42m") && !labels().contains("Google Chrome"))
        try save("selected")
        press(chart, x: x, y: chart.overview.midY)
        precondition(chart.selection == nil && labels().contains("Google Chrome"))
        precondition(chart.accessibilityPerformIncrement() && chart.selectedHour == 8)
        precondition(chart.accessibilityPerformDecrement() && chart.selectedHour == 7)
        precondition(labels().contains("No work recorded for this hour."))
        precondition(chart.accessibilityPerformIncrement() && chart.selectedHour == 8)
        tab(1)
        precondition(labels().contains("Interface design") && labels().contains("100%"))
        try snapshot("selected-task", date)
        precondition(find(ActivityChart.self).first?.selectedHour == 8)
        report.cancelOperation(nil)
        precondition(find(ActivityChart.self).first?.selection == nil && labels().contains("Unassigned"))
        try save("tasks")
        tab(2)
        try save("history")
        let flow = find(ActivityChart.self).first!
        press(flow, x: 8, y: flow.detail.midY)
        precondition(flow.selection == nil && find(NSScrollView.self).first!.contentView.bounds.minY == 0)
        let button = find(NSButton.self).first { $0.title == "Oldest" }!
        button.performClick(nil)
        precondition(find(NSButton.self).contains { $0.title == "Newest" })
        for i in 0..<210 { span(1, i % 2 == 0 ? .manual : .work, String(repeating: "Extended title ", count: 10)) }
        precondition(day.spans.count == 192 && ActivityDay(day).missing < 0.001)
        precondition(ActivityDay(day).partialHours.contains(8), "Older hour totals lack exact placement")
        try snapshot("many", date)
        tab(1)
        try save("long-task")
        tab(0)
        day = WorkLedger.Day(start: calendar.startOfDay(for: morning))
        day.apps = ["Earlier version": 3300]
        try snapshot("legacy", date)
        precondition(labels().contains("Earlier version") && ActivityDay(day).missing == 3300)
        let legacy = find(ActivityChart.self).first!
        legacy.step(1)
        precondition(legacy.selection == nil && !legacy.acceptsFirstResponder)

        // An actual ledger with a short screen lock and a separate, untracked gap.
        let origin = morning.addingTimeInterval(6 * 3600)
        var ledger = WorkLedger(date: origin)
        var session = FocusSession()
        func sample(_ t: Double, _ event: FocusSession.ScreenLockChange? = nil) {
            let blocked = event == .locked
            let input = blocked ? nil : t
            session.advance(to: t, selected: !blocked, inputAt: input, blocked: blocked, lock: event)
            ledger.record(session, date: origin.addingTimeInterval(t), app: blocked ? nil : "T3 Code",
                          blocked: blocked, inputAt: input)
        }
        for t in stride(from: 0.0, through: 1440, by: 60) { sample(t) }
        sample(1500, .locked)
        sample(1680, .unlocked)
        for t in stride(from: 1740.0, through: 3600, by: 60) { sample(t) }
        day = ledger.today
        date = origin.addingTimeInterval(3600)
        report.display(day, asOf: date)
        let timeline = find(ActivityChart.self).first!
        let locked = day.spans[1]
        precondition(locked.screenLock == true && locked.seconds == 180)
        precondition(timeline.detailRange.duration == 3600 && timeline.detailRange.start == origin)
        let middle = CGFloat(26.5 / 60) * timeline.detail.width
        press(timeline, x: middle, y: timeline.detail.midY)
        precondition(timeline.selectedHour == 14)
        let rect = timeline.rect(for: DateInterval(start: locked.start, end: locked.end),
                                 in: timeline.detailRange, track: timeline.detail)!
        precondition(abs(rect.minX - timeline.detail.width * 25 / 60) < 0.001)
        precondition(abs(rect.width - timeline.detail.width * 3 / 60) < 0.001)
        let tip = timeline.view(timeline, stringForToolTip: 0, point: .init(x: middle, y: rect.midY), userData: nil)
        precondition(tip.contains("14:25 – 14:28") && tip.contains("Screen lock break") && tip.contains("3m"))
        precondition(timeline.accessibilityValueDescription()?.contains("Break 3m") == true)
        tab(2)
        precondition(labels().contains("Screen lock break") && labels().contains("14:25 – 14:28"))
        try save("lock-break")
        AppLanguage.current = .korean
        report.translate()
        precondition(labels().contains("화면 잠금 휴식") && labels().contains("3분"))
        try save("lock-break-ko")
        let position = report.frame.origin
        for screen in NSScreen.screens {
            let area = screen.visibleFrame
            report.setFrameOrigin(.init(x: area.midX - report.frame.width / 2, y: area.midY - report.frame.height / 2))
            let view = find(ActivityChart.self).first!
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
            let y = Int((view.detail.minY + 4) * scale)
            // Sample the bar above the captions. A screen lock is brown, both
            // neighbouring intervals green. No assumption about display scale.
            for minute in [24, 26, 29] {
                let x = Int(CGFloat(minute) * view.detail.width * scale / 60)
                let color = bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                precondition((color.redComponent > color.greenComponent) == (minute == 26),
                             "Lock break placement at \(minute) minutes, \(scale)×")
            }
            try save("lock-break-ko-\(Int(scale))x")
        }
        report.setFrameOrigin(position)
        try snapshot("lock-break-ko-dark", date, dark: true)
        AppLanguage.current = .english
        report.translate()
        report.cancelOperation(nil)
        date = date.addingTimeInterval(3600)
        span(20, .work)
        try snapshot("timeline-gap", date)
        let gap = ActivityDay(day)
        precondition(gap.activeRange.duration == 3 * 3600 && gap.hours[15].rest == 0)
        precondition(gap.span(at: origin.addingTimeInterval(5400)) == nil, "No invented break in a blank hour")
        precondition(gap.span(at: locked.end)?.kind == .work, "The return belongs to work")
        AppLanguage.current = .korean
        try snapshot("timeline-overview-ko", date)
        let overview = find(ActivityChart.self).first!
        press(overview, x: overview.overview.width * 14.5 / 24, y: overview.overview.midY)
        precondition(overview.selectedHour == 14 && labels().contains("화면 잠금 휴식"))
        try save("timeline-detail-ko")
        try snapshot("timeline-detail-dark-ko", date, dark: true)
        let korean = find(ActivityChart.self).first!
        let width = korean.detail.width
        pointer(.leftMouseDown, korean, x: width * 35 / 60, y: korean.detail.midY)
        pointer(.leftMouseDragged, korean, x: width * 20 / 60, y: korean.detail.midY)
        pointer(.leftMouseUp, korean, x: width * 20 / 60, y: korean.detail.midY)
        let lockRange = DateInterval(start: origin.addingTimeInterval(20 * 60), duration: 15 * 60)
        precondition(korean.selection == lockRange && korean.summary.totals.work == 720)
        precondition(korean.accessibilityValueDescription()?.contains("휴식 3분") == true)
        precondition(action("전체 시간 보기").title == "14:20 – 14:35")
        precondition(labels().contains("14:20 – 14:25") && labels().contains("14:28 – 14:35"))
        precondition(labels().contains("5분") && labels().contains("7분"))
        try save("range-ko-dark")
        report.appearance = NSAppearance(named: .aqua)
        try save("range-ko-light")
        action("오래된 순으로 보기").performClick(nil)
        precondition(find(ActivityChart.self).first?.selection == lockRange)
        report.setContentSize(report.contentMinSize)
        try save("range-ko-compact")
        precondition(find(ActivityChart.self).first?.selection == lockRange)
        report.setContentSize(originalSize)
        report.display(day, asOf: date)
        precondition(find(ActivityChart.self).first?.selection == lockRange, "Refresh retains a custom range")
        AppLanguage.current = .english
        report.translate()
        let translated = find(ActivityChart.self).first!
        precondition(translated.selection == lockRange && action("Show all hours").title == "14:20 – 14:35")
        pointer(.leftMouseDown, translated, x: 4, y: translated.detail.midY)
        pointer(.leftMouseDragged, translated, x: 200, y: translated.detail.midY)
        report.setContentSize(.init(width: 760, height: 660))
        pointer(.leftMouseUp, translated, x: 200, y: translated.detail.midY)
        precondition(translated.preview == nil && translated.selection == lockRange, "Resizing cancels the gesture")
        report.setContentSize(originalSize)
        report.cancelOperation(nil)
        precondition(translated.selection == nil)
        pointer(.leftMouseDown, translated, x: width * 60 / 180, y: translated.detail.midY)
        pointer(.leftMouseUp, translated, x: width * 112 / 180, y: translated.detail.midY)
        precondition(labels().contains("No sessions recorded in this range."))
        report.selectDate(yesterday)
        precondition(find(ActivityChart.self).first?.selection == nil, "Changing dates clears a custom range")
        report.goToday()

        // An unselected app can keep desk time running across an entire
        // hour with zero credited work, even within a single saved session.
        ledger = WorkLedger(date: morning)
        session = FocusSession()
        for minute in 0...170 {
            let selected = minute < 45 || minute >= 130
            let t = Double(minute * 60)
            session.advance(to: t, selected: selected, inputAt: t)
            ledger.record(session, date: morning.addingTimeInterval(t), app: selected ? "Editor" : nil, inputAt: t)
        }
        day = ledger.today
        let mixed = ActivityDay(day)
        precondition(day.spans.count == 1 && day.spans[0].includesGaps)
        precondition(mixed.spans(in: mixed.interval(8)) == day.spans && mixed.spans(in: mixed.interval(10)) == day.spans)
        precondition(mixed.spans(in: mixed.interval(9)).isEmpty && mixed.span(at: morning.addingTimeInterval(5400)) == nil)
        try snapshot("timeline-mixed", morning.addingTimeInterval(170 * 60))
        let partial = find(ActivityChart.self).first!
        partial.choose(9)
        precondition(labels().contains("No sessions recorded for this hour."))
        partial.choose(10)
        precondition(labels().contains("08:00 – 10:50"))

        var eastern = Calendar(identifier: .gregorian)
        eastern.timeZone = TimeZone(identifier: "America/New_York")!
        for (month, number, hours) in [(3, 8, 23), (11, 1, 25)] {
            let start = eastern.date(from: .init(year: 2026, month: month, day: number))!
            let local = ActivityDay(WorkLedger.Day(start: start), calendar: eastern)
            precondition(local.dayRange.duration == TimeInterval(hours * 3600) && local.hours.count == hours)
            precondition(local.interval(hours - 1).end == local.dayRange.end)
            precondition(local.hour(at: local.dayRange.end.addingTimeInterval(-1)) == hours - 1)
        }
        var refreshed = false
        report.onRefresh = { refreshed = true }
        find(NSButton.self).first { $0.toolTip == localized("Refresh (⌘R)", "새로고침 (⌘R)") }!.performClick(nil)
        precondition(refreshed)
        report.close()
        print("WorkReport: timelines, range filters, drag previews, cancellation, lock breaks, hour zoom, navigation, resize, archives and refresh")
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
        let summary = SummaryView()
        let panel = NSPanel(contentRect: summary.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        panel.contentView = summary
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
            timer.update(readout)
            precondition(timer.bounds.size == window.frame.size && window.frame.height == 26)
            precondition(window.frame.maxX == compact.maxX && window.frame.maxY == compact.maxY)
            if expected.count == 5 { precondition(window.frame == compact) }
            for dark in [false, true] {
                AppLanguage.current = dark ? .korean : .english
                timer.translate()
                let label = readout.phase == .resting ? localized("Break remaining", "남은 휴식 시간") : mode.title(.current)
                let value = timer.accessibilityValue() as! String
                precondition(value.hasPrefix(label + " " + expected))
                let progress = localized("Goal progress", "목표 진행도")
                precondition(value.contains(progress) == (readout.phase != .resting))
                if name == "handoff" { precondition(value.contains("42:44 / 45:00")) }
                if name == "elapsed" { precondition(value.contains("07:00 / 45:00")) }
                let tip = timer.view(timer, stringForToolTip: 0, point: .zero, userData: nil)
                precondition(tip.contains(progress) == (readout.phase != .resting))
                precondition(!tip.contains(localized("Last 60 minutes", "최근 60분")))
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                panel.appearance = window.appearance
                summary.update(session, app: "Test Editor", hasApps: true)
                precondition(summary.readout?.fraction == readout.fraction &&
                             summary.readout?.overtimeFraction == readout.overtimeFraction)
                let over = localized("over goal", "초과")
                for text in [tip, value, summary.accessibilityLabel()!] {
                    precondition(text.contains(over) == (readout.overtimeFraction > 0))
                    if name == "red-start" { precondition(text.contains(localized("1m over goal", "1분 초과"))) }
                }
                window.displayIfNeeded()
                let bitmap = timer.bitmapImageRepForCachingDisplay(in: timer.bounds)!
                timer.cacheDisplay(in: timer.bounds, to: bitmap)
                // Probe the rendered arc, not just its model. The previous view
                // drew recent history even when the readout fraction was correct.
                if name == "handoff" || name == "elapsed" {
                    let scale = CGFloat(bitmap.pixelsWide) / timer.bounds.width
                    func mint(_ x: CGFloat) -> Bool {
                        let color = bitmap.colorAt(x: Int(x * scale), y: Int(13 * scale))!.usingColorSpace(.sRGB)!
                        return color.greenComponent - color.redComponent > 0.25
                    }
                    let filled = name == "handoff"
                    precondition(mint(8.5) == filled && mint(21.5) == filled,
                                 "The outer dial follows the current reminder, including after an update")
                }
                if name == "elapsed" || name == "handoff" || name == "goal-59" {
                    let scale = CGFloat(bitmap.pixelsWide) / timer.bounds.width
                    for x in Int(7 * scale)..<Int(23 * scale) {
                        for y in Int(5 * scale)..<Int(21 * scale) {
                            let pixel = bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                            precondition(pixel.redComponent - pixel.greenComponent < 0.08,
                                         "The mini timer has no brown or tan history marks")
                        }
                    }
                }
                let suffix = name + (dark ? "-dark" : "") + ".png"
                try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/mini-" + suffix))
                if name.hasPrefix("goal") || name.hasPrefix("red-") {
                    panel.displayIfNeeded()
                    let header = summary.bitmapImageRepForCachingDisplay(in: summary.bounds)!
                    summary.cacheDisplay(in: summary.bounds, to: header)
                    try header.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/menu-" + suffix))
                    func checkDial(_ image: NSBitmapImageRep, width: CGFloat, x: CGFloat, y: CGFloat, radius: CGFloat) {
                        let scale = CGFloat(image.pixelsWide) / width
                        func checkColor(_ dx: CGFloat, _ dy: CGFloat, red: Bool) {
                            let pixel = image.colorAt(x: Int((x + dx) * scale), y: Int((y + dy) * scale))!.usingColorSpace(.sRGB)!
                            let difference = pixel.redComponent - pixel.greenComponent
                            precondition(red ? difference > 0.12 : difference < -0.12, "Unexpected ring colour at \(dx), \(dy) for \(name)")
                        }
                        checkColor(0, -radius, red: name.hasPrefix("red-"))
                        checkColor(radius, 0, red: name == "red-half" || name == "red-full")
                        checkColor(-radius, 0, red: name == "red-full")
                    }
                    checkDial(bitmap, width: timer.bounds.width, x: 15, y: 13, radius: 6.5)
                    checkDial(header, width: summary.bounds.width, x: 42, y: 41, radius: 25)
                }
            }
        }
        session.resumeAfterUpdate(seconds: 2508)
        history = TimerHistory(carriedDesk: session.elapsed)
        observe(0, 0)
        observe(56, 56)
        try snapshot("handoff", .elapsed, "42:44")
        for t in stride(from: 72.0, through: 2892, by: 30) {
            if t == 252 {
                observe(251, 251)
                try snapshot("goal-59", .current, "45:59")
            }
            observe(t, t)
            switch t {
            case 192: try snapshot("goal", .current, "45:00")
            case 252: try snapshot("red-start", .current, "46:00")
            case 1542: try snapshot("red-half", .current, "67:30")
            case 2892: try snapshot("red-full", .current, "90:00")
            default: break
            }
        }
        session = FocusSession()
        history = TimerHistory()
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
                    timer.update(reading)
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
        // White digits are bright in all three channels. The red ring is bright in one.
        let columns = Int(2 * scale)..<(bitmap.pixelsWide - Int(2 * scale))
        let rows = Int(7 * scale)..<Int(19 * scale)
        func hasDigit(_ x: Int) -> Bool {
            rows.contains { y in
                let pixel = bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                return min(pixel.redComponent, pixel.greenComponent, pixel.blueComponent) > 0.7
            }
        }
        let first = columns.first(where: hasDigit)!
        let last = columns.last(where: hasDigit)!
        // The ring reaches 22.4 pt. Leave three clear points and a full trailing inset.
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
        timer.update(TimerReadout(session, at: session.goal))
        container.addSubview(timer)
        container.addSubview(ReminderView(ReminderPrompt(minutes: 45), preview: false))
        window.displayIfNeeded()
        let bitmap = container.bitmapImageRepForCachingDisplay(in: container.bounds)!
        container.cacheDisplay(in: container.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/reminder.png"))
    }
}
