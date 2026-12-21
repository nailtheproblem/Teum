import AppKit

/// A transient month picker. Only the visible month's dates are queried.
final class ReportCalendar: NSView {
    private let calendar = Calendar.current
    private let selected: Date
    private let today: Date
    private let recorded: ([Date]) -> Set<Date>
    private let choose: (Date) -> Void
    private var month: Date
    private var dates = [Date]()
    private let heading = NSTextField(labelWithString: "")
    private let forward = NSButton()
    private let grid = NSView(frame: .init(x: 12, y: 45, width: 266, height: 236))
    override var isFlipped: Bool { true }

    init(selected: Date, today: Date, recorded: @escaping ([Date]) -> Set<Date>,
         choose: @escaping (Date) -> Void) {
        self.selected = selected
        self.today = today
        self.recorded = recorded
        self.choose = choose
        self.month = calendar.dateInterval(of: .month, for: selected)!.start
        super.init(frame: .init(x: 0, y: 0, width: 290, height: 322))
        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        heading.frame = .init(x: 22, y: 15, width: 176, height: 22)
        addSubview(heading)
        for (step, button) in [(-1, NSButton()), (1, forward)] {
            let title = step < 0 ? localized("Previous month", "이전 달") : localized("Next month", "다음 달")
            button.frame = .init(x: step < 0 ? 205 : 241, y: 9, width: 34, height: 32)
            button.isBordered = false
            button.image = symbol(step < 0 ? "chevron.left" : "chevron.right", size: 13)
            button.setAccessibilityLabel(title)
            button.toolTip = title
            button.tag = step
            button.target = self
            button.action = #selector(moveMonth)
            addSubview(button)
        }
        addSubview(grid)
        let now = NSButton(title: localized("Today", "오늘"), target: self, action: #selector(goToday))
        now.frame = .init(x: 201, y: 283, width: 78, height: 30)
        now.bezelStyle = .rounded
        addSubview(now)
        let hint = NSTextField(labelWithString: localized("●  Recorded activity", "●  활동 기록 있음"))
        hint.textColor = .workInk
        hint.font = .systemFont(ofSize: 12, weight: .medium)
        hint.frame = .init(x: 21, y: 290, width: 174, height: 20)
        addSubview(hint)
        render()
    }

    required init?(coder: NSCoder) { fatalError("No storyboard") }

    private func render() {
        grid.subviews.forEach { $0.removeFromSuperview() }
        let format = DateFormatter()
        format.locale = Locale(identifier: localized("en_US", "ko_KR"))
        format.calendar = calendar
        format.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        heading.stringValue = format.string(from: month)
        forward.isEnabled = !calendar.isDate(month, equalTo: today, toGranularity: .month)
        for col in 0..<7 {
            let index = (calendar.firstWeekday - 1 + col) % 7
            let label = NSTextField(labelWithString: format.shortStandaloneWeekdaySymbols[index])
            label.font = .systemFont(ofSize: 11, weight: .medium)
            label.textColor = .secondaryLabelColor
            label.alignment = .center
            label.frame = .init(x: col * 38, y: 216, width: 38, height: 18)
            grid.addSubview(label)
        }
        let offset = (calendar.component(.weekday, from: month) + 7 - calendar.firstWeekday) % 7
        let count = calendar.range(of: .day, in: .month, for: month)!.count
        dates = (0..<count).map { calendar.date(byAdding: .day, value: $0, to: month)! }
        let activity = recorded(dates)
        format.dateStyle = .full
        for (index, date) in dates.enumerated() {
            let slot = offset + index
            let hasActivity = activity.contains(date)
            let button = DayButton(title: String(index + 1), target: self, action: #selector(selectDate))
            button.frame = .init(x: slot % 7 * 38 + 2, y: 178 - slot / 7 * 35, width: 34, height: 34)
            button.tag = index
            button.isBordered = false
            button.isEnabled = date <= today
            button.marked = hasActivity
            button.chosen = calendar.isDate(date, inSameDayAs: selected)
            button.font = .monospacedDigitSystemFont(ofSize: 13, weight: date == today ? .bold : .medium)
            button.contentTintColor = button.chosen ? .white : (date == today ? .workInk : nil)
            let status = hasActivity ? localized(", recorded activity", ", 활동 기록 있음") : ""
            button.setAccessibilityLabel(format.string(from: date) + status)
            button.setAccessibilitySelected(button.chosen)
            grid.addSubview(button)
        }
    }

    @objc private func moveMonth(_ sender: NSButton) {
        guard let next = calendar.date(byAdding: .month, value: sender.tag, to: month), next <= today else { return }
        month = next
        render()
    }

    @objc private func selectDate(_ sender: NSButton) { choose(dates[sender.tag]) }
    @objc private func goToday() { choose(today) }

    private final class DayButton: NSButton {
        var chosen = false
        var marked = false
        override func draw(_ dirtyRect: NSRect) {
            if chosen {
                NSColor(srgbRed: 0.04, green: 0.42, blue: 0.37, alpha: 1).setFill()
                NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
            }
            super.draw(dirtyRect)
            if marked {
                (chosen ? NSColor.white : .workInk).setFill()
                NSBezierPath(ovalIn: .init(x: bounds.midX - 2, y: isFlipped ? bounds.height - 8 : 4,
                                           width: 4, height: 4)).fill()
            }
        }
    }
}
