import AppKit

@main struct ReportChecks {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        try renderReminder()
        let report = WorkReport()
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
            let refresh = find(NSButton.self).first { $0.toolTip == "Refresh (⌘R)" }!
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
        try snapshot("day", date)
        date = date.addingTimeInterval(36 * 60)
        span(32, .work, "Timer development")
        span(5, .manual)
        span(24, .work)
        try snapshot("evening", date)
        try snapshot("dark", date.addingTimeInterval(2*3600), dark: true)
        precondition(labels().contains("T3 Code") && labels().contains("Zen"))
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
        find(NSButton.self).first { $0.toolTip == "Refresh (⌘R)" }!.performClick(nil)
        precondition(refreshed)
        report.close()
        print("WorkReport: 24 hours, work & breaks, time selection, task and app fractions, history, legacy, sorting, refresh")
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
        container.addSubview(ReminderView(minutes: 45, preview: false))
        window.displayIfNeeded()
        let bitmap = container.bitmapImageRepForCachingDisplay(in: container.bounds)!
        container.cacheDisplay(in: container.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/reminder.png"))
    }
}
