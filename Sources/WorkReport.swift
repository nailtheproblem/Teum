import AppKit

private typealias Span = WorkLedger.Span

extension WorkLedger.Span {
    var range: String {
        let precise = seconds < 60
        return clock(start, seconds: precise) + " – " + clock(end, seconds: precise)
    }
    var name: String {
        switch kind {
        case .manual: return localized("Break", "휴식")
        case .automatic:
            return screenLock == true ? localized("Screen lock break", "화면 잠금 휴식") : localized("Automatic break", "자동 휴식")
        case .work: return task ?? localized("Work", "업무")
        }
    }
    var icon: Artwork.Icon { kind == .work ? .pencil : .coffee }
    var color: NSColor { kind == .work ? .workInk : .restInk }
}

extension NSColor {
    static let workInk = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.40, green: 0.82, blue: 0.73, alpha: 1)
            : NSColor(srgbRed: 0.05, green: 0.45, blue: 0.40, alpha: 1)
    }
    static let restInk = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 1, green: 0.73, blue: 0.46, alpha: 1)
            : NSColor(srgbRed: 0.73, green: 0.35, blue: 0.10, alpha: 1)
    }
}

private class ReportCanvas: NSView {
    override var isFlipped: Bool { true }
    @discardableResult
    func text(_ value: String, _ rect: NSRect, _ size: CGFloat, _ weight: NSFont.Weight = .regular,
              ink: NSColor = .labelColor, align: NSTextAlignment = .left, digits: Bool = false) -> NSTextField {
        let field = NSTextField(labelWithString: value)
        field.font = digits ? .monospacedDigitSystemFont(ofSize: size, weight: weight)
                            : .systemFont(ofSize: size, weight: weight)
        field.textColor = ink
        field.frame = rect
        field.alignment = align
        field.lineBreakMode = .byTruncatingTail
        field.maximumNumberOfLines = 1
        field.toolTip = value
        addSubview(field)
        return field
    }

    func glyph(_ icon: Artwork.Icon, _ x: CGFloat, _ y: CGFloat) {
        let image = NSImageView(frame: NSRect(x: x - 2, y: y - 2, width: 22, height: 22))
        image.image = icon.image
        image.setAccessibilityElement(false)
        addSubview(image)
    }
}

private final class HistoryRows: ReportCanvas {
    static let height: CGFloat = 50
    var selection: Int? { didSet { needsDisplay = true } }

    func populate(_ spans: [Span], reverse: Bool, clip: DateInterval?) {
        for (row, original) in spans.enumerated() {
            let span = clip.map { original.clipped(to: $0) } ?? original
            let index = reverse ? spans.count - 1 - row : row
            let y = CGFloat(index) * Self.height
            glyph(span.icon, 4, y+16)
            let resumed = row > 0 && spans[row-1].kind != .work && span.kind == .work
            let label = resumed && span.task == nil ? localized("Work resumed", "업무 재개") : span.name
            let name = text(label, .init(x: 36, y: y+15, width: bounds.width - 332, height: 22), 14, .medium, ink: span.color)
            name.autoresizingMask = .width
            let range = text(span.range, .init(x: bounds.width - 290, y: y+17, width: 157, height: 20), 12,
                             ink: .secondaryLabelColor, digits: true)
            let duration = text(durationText(span.seconds), .init(x: bounds.width - 130, y: y+15, width: 128, height: 22),
                                14, .medium, align: .right, digits: true)
            range.autoresizingMask = .minXMargin
            duration.autoresizingMask = .minXMargin
            if span != original {
                let full = localized("Full session", "전체 세션") + "  ·  " + original.range + "  ·  " + durationText(original.seconds)
                for field in [name, range, duration] {
                    field.toolTip = label + "\n" + full
                    field.setAccessibilityHelp(full)
                }
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if let selection {
            NSColor.controlAccentColor.withAlphaComponent(0.10).setFill()
            NSBezierPath(roundedRect: .init(x: 0, y: CGFloat(selection)*Self.height,
                                            width: bounds.width, height: Self.height), xRadius: 8, yRadius: 8).fill()
        }
        NSColor.separatorColor.withAlphaComponent(0.20).setFill()
        for y in stride(from: Self.height, to: bounds.height, by: Self.height) {
            NSRect(x: 36, y: y-0.5, width: bounds.width-40, height: 0.5).fill()
        }
    }
}

private final class RankingRows: ReportCanvas {
    static let height: CGFloat = 50
    private var entries: [ActivityDay.Entry] = []

    func populate(_ rows: [ActivityDay.Entry], estimated: Bool) {
        entries = rows
        for (index, row) in rows.enumerated() {
            let y = CGFloat(index) * Self.height
            let name = text(row.name, .init(x: 0, y: y+5, width: bounds.width - 222, height: 21), 14, .medium)
            name.autoresizingMask = .width
            let duration = (estimated ? "≈" : "") + durationText(row.seconds)
            text(duration, .init(x: bounds.width - 218, y: y+5, width: 138, height: 21),
                 14, .medium, align: .right, digits: true).autoresizingMask = .minXMargin
            text(row.percentage, .init(x: bounds.width - 77, y: y+6, width: 77, height: 20),
                 13, .regular, ink: .secondaryLabelColor, align: .right, digits: true).autoresizingMask = .minXMargin
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        for (index, row) in entries.enumerated() {
            let track = NSRect(x: 2, y: CGFloat(index) * Self.height + 31, width: bounds.width-4, height: 7)
            guard track.intersects(dirtyRect) else { continue }
            NSColor.labelColor.withAlphaComponent(0.075).setFill()
            NSBezierPath(roundedRect: track, xRadius: 3.5, yRadius: 3.5).fill()
            var fill = track
            fill.size.width = max(1, track.width * row.fraction)
            (row.unknown ? NSColor.secondaryLabelColor : .workInk).withAlphaComponent(0.86).setFill()
            NSBezierPath(roundedRect: fill, xRadius: min(3.5, fill.width/2), yRadius: 3.5).fill()
        }
    }
}

private final class ReportPage: ReportCanvas {
    override func draw(_ dirtyRect: NSRect) {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0.11, green: 0.14, blue: 0.16, alpha: 1)
                : NSColor(srgbRed: 0.994, green: 0.988, blue: 0.972, alpha: 1)
        }.setFill()
        bounds.fill()
    }

    let scroll = NSScrollView()
    let sort = NSButton()
    let reload = NSButton()

    let back = NSButton()
    let forward = NSButton()
    let dateButton = NSButton()
    let todayButton = NSButton()
    private let landscape = ReportLandscape()
    private let separator = NSBox()
    private var summary = [ReportCanvas]()
    private var emptyViews = [NSView]()
    private var isToday = true
    private var titleLabel: NSTextField!
    private var subtitle: NSTextField!

    private func positionViews() {
        let width = bounds.width
        let height = bounds.height
        let header = min(182, max(116, round((height - 520) * 0.45) + 116))
        let summaryHeight: CGFloat = min(98, max(80, round((height - 530) / 8) + 80))
        landscape.frame = .init(x: 0, y: 0, width: width, height: header)
        titleLabel.frame = .init(x: 32, y: max(35, round(0.20 * header) + 3), width: width - 60, height: 44)
        subtitle.frame.origin.y = titleLabel.frame.maxY - 1
        subtitle.frame.size.width = width - 64
        reload.frame = .init(x: width - 54, y: 7, width: 32, height: 30)
        forward.frame = .init(x: width - 87, y: 7, width: 30, height: 30)
        dateButton.frame = .init(x: width - 264, y: 7, width: 177, height: 30)
        back.frame = .init(x: width - 294, y: 7, width: 30, height: 30)
        todayButton.frame = .init(x: width - 359, y: 7, width: 64, height: 30)
        for (i, item) in summary.enumerated() {
            let column = floor((width - 68 - 164) / 2)
            item.frame.origin = .init(x: 34 + CGFloat(i) * column, y: header + round((summaryHeight - 58) / 2))
        }
        let start = header + summaryHeight
        if let chart {
            let chartHeight = min(178, max(126, round(162 + (height - 796) * 0.14)))
            chart.frame = .init(x: 34, y: start, width: width - 68, height: chartHeight)
            separator.frame = .init(x: 34, y: chart.frame.maxY + 12, width: width - 68, height: 1)
            let top = chart.frame.maxY + 26
            sections.frame = .init(x: 32, y: top, width: 260, height: 27)
            details.frame = .init(x: 0, y: top, width: width, height: height - top)
            if let rows = scroll.documentView { rows.frame.size.width = width - 68 }
        } else {
            let centre = round((height + start) / 2) - 10
            for (index, item) in emptyViews.enumerated() {
                item.frame.origin.y = centre + [-48, 8, 38][index]
                if index > 0 { item.frame.size.width = width - 60 }
                item.frame.origin.x = round((width - item.frame.width) / 2)
            }
        }
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        guard titleLabel != nil else { return }
        positionViews()
    }

    private func insight(_ spans: [Span]) -> String {
        guard let last = spans.last else { return localized("Work and breaks appear here as the day unfolds.", "오늘의 업무와 휴식 기록이 표시됩니다.") }
        let value = durationText(last.seconds)
        let rest = localized("Break", "휴식") + " · " + value
        guard spans.count > 1 else {
            return last.kind == .work ? localized("Current session", "현재 세션") + " · " + value : rest
        }
        let prior = spans[spans.count - 2]
        let previous = durationText(prior.seconds)
        if last.kind != .work {
            guard prior.kind == .work else { return rest }
            return localized("\(previous) work  →  \(value) break", "업무 \(previous)  →  휴식 \(value)")
        }
        if prior.kind != .work {
            let pair = localized("\(previous) break  →  \(value) work", "휴식 \(previous)  →  업무 \(value)")
            if spans.count >= 3, spans[spans.count - 3].kind == .work {
                let first = durationText(spans[spans.count - 3].seconds)
                return localized("\(first) work", "업무 \(first)") + "  →  " + pair
            }
            return pair
        }
        return localized("Latest work session · \(value)", "최근 업무 세션 · \(value)")
    }

    func populate(_ day: WorkLedger.Day, asOf date: Date, isToday: Bool, historyError: Bool,
                  reverse: Bool, section: Int, selection: DateInterval?) {
        self.isToday = isToday
        let spans = day.spans
        let hour = Calendar.current.component(.hour, from: date)
        landscape.evening = hour < 6 || hour >= 17
        addSubview(landscape)
        let titleInk = NSColor(srgbRed: 1, green: 0.97, blue: 0.9, alpha: 1)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: localized("en_US_POSIX", "ko_KR"))
        formatter.dateFormat = localized("EEEE, MMM d", "M월 d일 EEEE")
        let heading = isToday ? localized("Today’s activity", "오늘의 활동") : formatter.string(from: day.start)
        titleLabel = text(heading, .init(x: 32, y: 0, width: bounds.width - 60, height: 44), 30, .bold, ink: titleInk)
        let total = durationText(day.total)
        let description: String
        if historyError {
            description = localized("Couldn’t access saved activity. Refresh to retry.", "저장된 기록을 불러올 수 없습니다. 새로고침해 주세요.")
        } else if !isToday {
            if let first = spans.first, let last = spans.last {
                let range = clock(first.start) + " – " + (Calendar.current.isDate(last.end, inSameDayAs: day.start) ? clock(last.end) : "24:00")
                description = localized("Recorded activity", "활동 기록") + "  ·  " + range
            } else {
                description = day.total > 0 ? localized("Work time", "업무 시간") + "  ·  " + total : ""
            }
        } else {
            description = spans.isEmpty && day.total > 0
                ? localized("\(total) recorded before hourly tracking", "시간대별 기록 시작 전 업무 \(total)")
                : insight(spans)
        }
        subtitle = text(description, .init(x: 34, y: 0, width: bounds.width - 64, height: 24), 13, .medium, ink: titleInk)

        formatter.dateFormat = isToday ? localized("EEE, MMM d  ·  HH:mm", "M월 d일 (EEE)  ·  HH:mm")
                                       : localized("MMM d, yyyy", "yyyy년 M월 d일")
        dateButton.title = formatter.string(from: isToday ? date : day.start)
        dateButton.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        dateButton.imagePosition = .imageLeading
        todayButton.title = localized("Today", "오늘")
        todayButton.font = .systemFont(ofSize: 12, weight: .semibold)
        todayButton.isHidden = isToday
        forward.isEnabled = !isToday
        for (button, icon, label) in [
            (back, "chevron.left", localized("Previous day", "전날")),
            (forward, "chevron.right", localized("Next day", "다음 날")),
            (dateButton, "calendar", localized("Choose a date", "날짜 선택")),
            (reload, "arrow.clockwise", localized("Refresh", "새로고침")),
            (todayButton, "", todayButton.title)
        ] {
            if !icon.isEmpty { button.image = symbol(icon, size: 13) }
            button.isBordered = false
            button.contentTintColor = titleInk
            button.toolTip = label
            button.setAccessibilityLabel(label)
            addSubview(button)
        }
        dateButton.setAccessibilityValue(dateButton.title)
        reload.toolTip = localized("Refresh (⌘R)", "새로고침 (⌘R)")

        let data = ActivityDay(day)
        let longest = spans.lazy.filter { $0.kind == .work }.map(\.seconds).max() ?? 0
        let values: [(String, Artwork.Icon, TimeInterval)] = [
            (localized("Work time", "업무 시간"), .pencil, day.total),
            (localized("Break time", "휴식 시간"), .coffee, data.all.rest),
            (localized("Longest session", "최장 업무 시간"), .mountain, longest)
        ]
        for (i, (label, icon, seconds)) in values.enumerated() {
            let item = ReportCanvas(frame: .init(x: 0, y: 0, width: 166, height: 62))
            item.glyph(icon, 2, 2)
            item.text(label, .init(x: 25, y: 2, width: 139, height: 20), 13, .medium, ink: .secondaryLabelColor)
            let length = i == 2 && longest == 0 && day.total > 0 ? "—" : durationText(seconds)
            item.text(length, .init(x: 2, y: 28, width: 164, height: 34), length.count > 7 ? 22 : 25, .semibold, digits: true)
            addSubview(item)
            summary.append(item)
        }

        guard day.hasActivity else {
            let image = NSImageView(frame: .init(x: 0, y: 0, width: 48, height: 44))
            image.image = Artwork.Icon.chart.image
            addSubview(image)
            let main = isToday ? localized("No activity recorded yet", "활동 기록 없음")
                               : localized("No activity on this day", "이날의 활동 기록 없음")
            let tip = isToday ? localized("Use a work app, then refresh to see the first hour.", "업무 앱을 사용한 후 새로고침하면 활동 기록이 표시됩니다.")
                              : localized("Choose a marked date in the calendar.", "달력에서 활동 기록이 있는 날짜를 선택하세요.")
            emptyViews = [image, text(main, .init(x: 0, y: 0, width: 548, height: 28), 16, .semibold, align: .center),
                          text(tip, .init(x: 0, y: 0, width: 548, height: 22), 13, ink: .secondaryLabelColor, align: .center)]
            positionViews()
            return
        }

        let plot = ActivityChart(frame: .zero, data: data, selected: selection)
        chart = plot
        addSubview(plot)
        separator.boxType = .separator
        addSubview(separator)
        sections.selectedSegment = section
        sections.target = self
        sections.action = #selector(changeSection)
        sections.setAccessibilityLabel(localized("Work breakdown", "업무 상세 내역"))
        sections.setWidth(68, forSegment: 0)
        sections.setWidth(92, forSegment: 1)
        sections.setWidth(92, forSegment: 2)
        addSubview(sections)
        positionViews()
        addSubview(details, positioned: .below, relativeTo: sections)
        plot.onSelect = { [weak self] in self?.showDetails() }
        self.activity = data
        self.spans = spans
        self.reverse = reverse
        showDetails()
    }

    private(set) var chart: ActivityChart?
    private var activity: ActivityDay?
    private var spans: [Span] = []
    private var reverse = false
    private let details = ReportCanvas()
    let sections = NSSegmentedControl(labels: [localized("Apps", "앱"), localized("Tasks", "작업"), localized("Sessions", "세션")],
                                     trackingMode: .selectOne, target: nil, action: nil)

    @objc private func changeSection() {
        showDetails()
        window?.makeFirstResponder(chart)
    }
    @objc private func allHours() { chart?.choose(nil) }

    private func showDetails() {
        guard let data = activity, let chart else { return }
        details.subviews.forEach { $0.removeFromSuperview() }
        scroll.documentView = nil
        let selected = chart.selection
        let history = sections.selectedSegment == 2
        chart.onInspect = nil
        let byTask = sections.selectedSegment == 1
        let width = details.bounds.width
        let right = width - (history ? 129 : 34)
        let summary = chart.summary
        let totals = summary.totals
        let estimated = summary.estimatedWork || (!history && !byTask && summary.estimatedApps)
        let custom = selected != nil && chart.selectedHour == nil
        if let selected {
            let reset = NSButton(title: data.range(selected), target: self, action: #selector(allHours))
            reset.image = symbol("xmark.circle.fill", size: 13)
            reset.imagePosition = .imageTrailing
            reset.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            reset.frame = .init(x: right-136, y: 0, width: 140, height: 26)
            reset.isBordered = false
            reset.contentTintColor = .workInk
            reset.toolTip = localized("Show all hours", "전체 시간 보기")
            reset.setAccessibilityLabel(data.range(selected) + localized(", clear selection", ", 선택 해제"))
            reset.autoresizingMask = .minXMargin
            details.addSubview(reset)
        } else if !history {
            details.text(localized("All day  ·  ", "하루 전체  ·  ") + durationText(totals.work),
                         .init(x: 302, y: 5, width: width - 336, height: 21), 13, .medium,
                         ink: .secondaryLabelColor, align: .right, digits: true).autoresizingMask = .width
        }

        let height = details.bounds.height
        var footer: String
        if summary.estimatedWork || summary.estimatedRest {
            footer = localized("≈ marks estimates where exact times are unavailable.",
                               "≈ 표시는 정확한 시각 정보가 없는 구간의 추정치입니다.")
        } else if estimated {
            footer = localized("≈ App times are estimated from each app’s share of the hour.",
                               "≈ 앱별 시간은 시간대별 사용 비율로 추정한 값입니다.")
        } else if data.missing > 0.5 {
            let missing = durationText(data.missing)
            footer = localized("\(missing) without timestamps is included only in the daily total.",
                               "시간 정보가 없는 \(missing)은 하루 합계에만 포함됩니다.")
        } else if !data.partialHours.isEmpty || spans.contains(where: \.includesGaps) {
            footer = localized("Hatching marks intervals with incomplete timing details.",
                               "빗금은 세부 시각 정보가 불완전한 구간입니다.")
        } else if isToday && byTask && totals.work > 0 && totals.tasks.isEmpty {
            footer = localized("Choose Current Task from the menu to start tracking tasks.", "메뉴에서 ‘현재 작업’을 선택하면 작업별 기록이 시작됩니다.")
        } else {
            footer = selected == nil
                ? localized("Click an hour or drag across either strip to select a range.", "시간대를 클릭하거나 두 시간축에서 드래그해 구간을 선택하세요.")
                : localized("Drag to select another range. Press Esc to show the full day.", "드래그로 구간을 다시 선택하거나 Esc 키로 하루 전체를 표시하세요.")
        }
        let top: CGFloat = 42
        var empty = custom ? localized("No work recorded in this range.", "선택한 구간에 기록된 업무가 없습니다.")
                           : localized("No work recorded for this hour.", "이 시간대에 기록된 업무가 없습니다.")
        if totals.rest > 0 {
            empty = localized("Break time", "휴식 시간") + "  ·  " + (summary.estimatedRest ? "≈" : "") + durationText(totals.rest)
        }
        if history {
            let visible = selected.map(data.spans(in:)) ?? spans
            if custom && visible.contains(where: \.includesGaps) {
                footer = localized("Sessions with gaps show their full duration.", "공백이 포함된 세션은 전체 시간이 표시됩니다.")
            } else if custom && !visible.isEmpty {
                footer = localized("Only time within the selection is shown. Hover for full sessions.",
                                   "선택한 구간의 시간만 표시됩니다. 항목 위에 포인터를 올리면 전체 시간이 표시됩니다.")
            } else if selected != nil && !visible.isEmpty {
                footer = localized("Sessions overlapping the selection show their full duration.",
                                   "선택한 구간과 겹치는 세션은 전체 시간이 표시됩니다.")
            }
            empty = custom ? localized("No sessions recorded in this range.", "선택한 구간에 기록된 세션이 없습니다.")
                           : localized("No sessions recorded for this hour.", "이 시간대에 기록된 세션이 없습니다.")
            if !visible.isEmpty {
                sort.title = reverse ? localized("Newest", "최신순") : localized("Oldest", "오래된순")
                sort.image = symbol(reverse ? "arrow.up" : "arrow.down", size: 11)
                sort.imagePosition = .imageLeading
                sort.font = .systemFont(ofSize: 12, weight: .medium)
                sort.frame = .init(x: width - 111, y: 0, width: 84, height: 26)
                sort.toolTip = reverse ? localized("Show oldest first", "오래된 순으로 보기") : localized("Show newest first", "최신순으로 보기")
                sort.isBordered = false
                sort.contentTintColor = .secondaryLabelColor
                sort.autoresizingMask = .minXMargin
                details.addSubview(sort)
                let rows = HistoryRows(frame: .init(x: 0, y: 0, width: width - 68, height: CGFloat(visible.count)*HistoryRows.height))
                rows.populate(visible, reverse: reverse, clip: custom ? selected : nil)
                scroll.documentView = rows
                let count = visible.count
                let reverse = self.reverse
                chart.onInspect = { [weak rows] span in
                    guard let index = visible.firstIndex(of: span) else { return }
                    let row = reverse ? count - 1 - index : index
                    rows?.selection = row
                    rows?.scrollToVisible(.init(x: 0, y: CGFloat(row)*HistoryRows.height, width: 1,
                                                 height: HistoryRows.height))
                }
            }
        } else {
            let rows = data.breakdown(totals, byTask: byTask)
            if !rows.isEmpty {
                let ranking = RankingRows(frame: .init(x: 0, y: 0, width: width - 68, height: CGFloat(rows.count)*RankingRows.height))
                ranking.populate(rows, estimated: estimated)
                scroll.documentView = ranking
            }
        }

        if let rows = scroll.documentView {
            scroll.frame = NSRect(x: 34, y: top, width: width - 50, height: height-top-48)
            scroll.autoresizingMask = [.width, .height]
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            details.addSubview(scroll)
            let y = history && !reverse ? rows.frame.height - 1 : 0
            rows.scrollToVisible(.init(x: 0, y: y, width: 1, height: 1))
        } else {
            details.text(empty, .init(x: 28, y: height / 2 - 14, width: width - 56, height: 24),
                         14, .medium, ink: .secondaryLabelColor, align: .center).autoresizingMask = [.width, .minYMargin, .maxYMargin]
        }
        details.text(footer, .init(x: 12, y: height-33, width: width - 24, height: 22),
                     12, ink: .secondaryLabelColor, align: .center).autoresizingMask = [.width, .minYMargin]
    }
}

final class WorkReport: NSWindow, NSWindowDelegate {
    var onRefresh: (() -> Void)?
    var onClose: (() -> Void)?
    private let history: WorkHistory?
    private var newestFirst = false
    private var snapshot: (WorkLedger.Day, Date)?
    private var pastDate: Date?
    private var section = 0
    var selectedDate: Date? { pastDate ?? snapshot?.0.start }
    private var picker: NSPopover?

    init(history: WorkHistory? = nil) {
        self.history = history
        let height = max(520, min(796, (NSScreen.main?.visibleFrame.height ?? 820)-26))
        super.init(contentRect: .init(x: 0, y: 0, width: 608, height: height),
                   styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        contentMinSize = NSSize(width: 560, height: 520)
        title = localized("Teum · Work Report", "Teum · 업무 리포트")
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        delegate = self
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        center()
    }

    func translate() {
        title = localized("Teum · Work Report", "Teum · 업무 리포트")
        render()
    }

    func display(_ day: WorkLedger.Day, asOf date: Date = Date()) {
        snapshot = (day, date)
        if let pastDate, pastDate >= day.start { self.pastDate = nil }
        render()
    }

    private func render() {
        guard let (today, date) = snapshot else { return }
        picker?.close()
        picker = nil
        let day = pastDate.map { history?.load($0) ?? WorkLedger.Day(start: $0) } ?? today
        let old = contentView as? ReportPage
        if let old, old.chart != nil { section = max(0, old.sections.selectedSegment) }
        let selection = old?.chart?.dayStart == day.start ? old?.chart?.selection : nil
        let page = ReportPage(frame: .init(origin: .zero, size: contentView?.bounds.size ?? frame.size))
        page.populate(day, asOf: date, isToday: pastDate == nil,
                      historyError: history?.hasUnsavedDays == true || (pastDate != nil && history?.readFailed == true),
                      reverse: newestFirst, section: section, selection: selection)
        for (button, action) in [(page.reload, #selector(reload)), (page.sort, #selector(sortRows)),
                                 (page.back, #selector(previousDay)), (page.forward, #selector(nextDay)),
                                 (page.todayButton, #selector(goToday)), (page.dateButton, #selector(showCalendar))] {
            button.target = self
            button.action = action
        }
        contentView = page
        initialFirstResponder = page.chart
        makeFirstResponder(page.chart)
    }

    func selectDate(_ date: Date) {
        guard let today = snapshot?.0.start else { return }
        let start = Calendar.current.startOfDay(for: date)
        guard start <= today else { return }
        pastDate = start == today ? nil : start
        render()
    }

    private func stepDay(_ delta: Int) {
        guard let selectedDate, let date = Calendar.current.date(byAdding: .day, value: delta, to: selectedDate) else { return }
        selectDate(date)
    }

    @objc private func previousDay() { stepDay(-1) }
    @objc private func nextDay() { stepDay(1) }
    @objc func goToday() { pastDate = nil; render() }

    @objc private func showCalendar(_ sender: NSButton) {
        guard let selectedDate, let today = snapshot?.0 else { return }
        if let picker, picker.isShown { picker.close(); return }
        let todayStart = today.start
        let hasActivity = today.hasActivity
        let control = ReportCalendar(selected: selectedDate, today: todayStart, recorded: { [weak self] dates in
            var result = self?.history?.recordedDates(in: dates) ?? []
            if hasActivity { result.insert(todayStart) }
            return result
        }, choose: { [weak self] date in self?.selectDate(date) })
        let controller = NSViewController()
        controller.view = control
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = controller
        popover.contentSize = control.bounds.size
        popover.animates = false
        picker = popover
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .maxY)
    }

    @objc private func reload() { onRefresh?() }
    @objc private func sortRows() { newestFirst.toggle(); render() }

    func windowWillClose(_ notification: Notification) {
        (contentView as? ReportPage)?.chart?.cancelDrag()
        picker?.close()
        onClose?()
    }

    func windowDidResignKey(_ notification: Notification) {
        (contentView as? ReportPage)?.chart?.cancelDrag()
    }

    override func cancelOperation(_ sender: Any?) {
        if (contentView as? ReportPage)?.chart?.cancelDrag() == true { return }
        if let chart = (contentView as? ReportPage)?.chart, chart.selection != nil {
            chart.choose(nil)
        } else { close() }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command {
            switch event.charactersIgnoringModifiers {
            case "w": close(); return true
            case "r": reload(); return true
            case "[": previousDay(); return true
            case "]": nextDay(); return true
            default: break
            }
        }
        if modifiers.isEmpty, let chart = (contentView as? ReportPage)?.chart, chart.acceptsFirstResponder,
           !(firstResponder is NSSegmentedControl), event.keyCode == 123 || event.keyCode == 124 {
            makeFirstResponder(chart)
            chart.step(event.keyCode == 123 ? -1 : 1)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
