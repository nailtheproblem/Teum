import AppKit

private typealias Span = WorkLedger.Span

func clock(_ date: Date, seconds: Bool = false) -> String {
    let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
    let text = String(format: "%02d:%02d", c.hour!, c.minute!)
    return seconds ? text + String(format: ":%02d", c.second!) : text
}

private extension Span {
    var range: String {
        let precise = seconds < 60
        return clock(start, seconds: precise) + " – " + clock(end, seconds: precise)
    }
    var name: String {
        switch kind {
        case .manual: return "Break"
        case .automatic: return "Automatic break"
        case .work: return task ?? "Work"
        }
    }
    var icon: String { kind == .work ? "pencil.line" : "cup.and.saucer.fill" }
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

    func glyph(_ name: String, _ x: CGFloat, _ y: CGFloat, _ ink: NSColor) {
        let image = NSImageView(frame: NSRect(x: x, y: y, width: 18, height: 18))
        image.image = symbol(name, size: 14)
        image.contentTintColor = ink
        image.setAccessibilityElement(false)
        addSubview(image)
    }
}

private final class FlowBar: NSView, NSViewToolTipOwner {
    var spans = [Span]()
    var select: ((Int) -> Void)?
    private var regions = [NSRect]()

    func configure(_ spans: [Span]) {
        self.spans = spans
        let total = spans.reduce(0) { $0 + $1.seconds }
        var elapsed = 0.0
        for span in spans where total > 0 {
            let rect = NSRect(x: bounds.width * elapsed / total, y: 0,
                              width: bounds.width * span.seconds / total, height: bounds.height)
            regions.append(rect)
            addToolTip(rect, owner: self, userData: nil)
            elapsed += span.seconds
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Work and breaks in chronological order")
    }

    override func draw(_ dirtyRect: NSRect) {
        for (index, rect) in regions.enumerated() {
            let gap = min(1.4, rect.width / 8)
            let body = rect.insetBy(dx: gap, dy: 0)
            spans[index].color.withAlphaComponent(0.84).setFill()
            NSBezierPath(roundedRect: body, xRadius: min(body.width / 2, 4), yRadius: 4).fill()
        }
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = regions.firstIndex(where: { $0.contains(point) }) { select?(index) }
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag,
                       point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        guard let index = regions.firstIndex(where: { $0.contains(point) }) else { return "" }
        let span = spans[index]
        return "\(span.range)  ·  \(span.name)  ·  \(durationText(span.seconds))"
    }
}

private final class HistoryRows: ReportCanvas {
    static let height: CGFloat = 50
    var selection: Int? { didSet { needsDisplay = true } }

    func populate(_ spans: [Span], reverse: Bool) {
        for (row, span) in spans.enumerated() {
            let index = reverse ? spans.count - 1 - row : row
            let y = CGFloat(index) * Self.height
            glyph(span.icon, 4, y+16, span.color)
            let resumed = row > 0 && spans[row-1].kind != .work && span.kind == .work
            let label = resumed && span.task == nil ? "Work resumed" : span.name
            text(label, .init(x: 36, y: y+15, width: 208, height: 22), 14, .medium, ink: span.color)
            text(span.range, .init(x: 250, y: y+17, width: 157, height: 20), 12,
                 ink: .secondaryLabelColor, digits: true)
            text(durationText(span.seconds), .init(x: 410, y: y+15, width: 128, height: 22),
                 14, .medium, align: .right, digits: true)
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

    func populate(_ rows: [ActivityDay.Entry]) {
        entries = rows
        for (index, row) in rows.enumerated() {
            let y = CGFloat(index) * Self.height
            let name = text(row.name, .init(x: 0, y: y+5, width: 318, height: 21), 14, .medium)
            name.toolTip = row.name
            text(durationText(row.seconds), .init(x: 322, y: y+5, width: 138, height: 21),
                 14, .medium, align: .right, digits: true)
            text(row.percentage, .init(x: 463, y: y+6, width: 77, height: 20),
                 13, .regular, ink: .secondaryLabelColor, align: .right, digits: true)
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

    private func insight(_ spans: [Span]) -> String {
        guard let last = spans.last else { return "Work and breaks appear here as the day unfolds." }
        let value = durationText(last.seconds)
        guard spans.count > 1 else {
            return last.kind == .work ? "Current session · \(value)" : "Break · \(value)"
        }
        let prior = spans[spans.count - 2]
        let previous = durationText(prior.seconds)
        if last.kind != .work {
            return prior.kind == .work ? "\(previous) work  →  \(value) break" : "Break · \(value)"
        }
        if prior.kind != .work {
            let pair = "\(previous) break  →  \(value) work"
            if spans.count >= 3, spans[spans.count - 3].kind == .work {
                return "\(durationText(spans[spans.count - 3].seconds)) work  →  " + pair
            }
            return pair
        }
        return "Latest work session · \(value)"
    }

    func populate(_ day: WorkLedger.Day, asOf date: Date, reverse: Bool, section: Int, selectedHour: Int?) {
        let spans = day.spans
        let landscape = ReportLandscape(frame: NSRect(x: 0, y: 0, width: bounds.width, height: 182))
        let hour = Calendar.current.component(.hour, from: date)
        landscape.evening = hour < 6 || hour >= 17
        addSubview(landscape)
        let titleInk = NSColor(name: nil) { [evening = landscape.evening] appearance in
            evening || appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1, green: 0.97, blue: 0.9, alpha: 1)
                : NSColor(srgbRed: 0.07, green: 0.23, blue: 0.23, alpha: 1)
        }
        text("Today’s activity", .init(x: 32, y: 39, width: 290, height: 44), 30, .bold, ink: titleInk)
        let description = spans.isEmpty && day.total > 0 ? "\(durationText(day.total)) recorded before hourly tracking" : insight(spans)
        text(description, .init(x: 34, y: 82, width: 390, height: 24), 13, .medium, ink: titleInk)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, MMM d  ·  HH:mm"
        text(formatter.string(from: date), .init(x: 280, y: 14, width: 270, height: 20),
             12, .medium, ink: titleInk, align: .right)
        reload.image = symbol("arrow.clockwise", size: 13)
        reload.frame = .init(x: 554, y: 7, width: 32, height: 30)
        reload.isBordered = false
        reload.contentTintColor = titleInk
        reload.toolTip = "Refresh (⌘R)"
        reload.setAccessibilityLabel("Refresh")
        addSubview(reload)

        let data = ActivityDay(day)
        let longest = spans.lazy.filter { $0.kind == .work }.map(\.seconds).max() ?? 0
        let values: [(String, String, TimeInterval, NSColor)] = [
            ("Work time", "pencil.line", day.total, .workInk),
            ("Break time", "cup.and.saucer.fill", data.all.rest, .restInk),
            ("Longest session", "mountain.2", longest, .secondaryLabelColor)
        ]
        for (i, (label, icon, seconds, color)) in values.enumerated() {
            let x = 34 + CGFloat(i)*191
            glyph(icon, x, 203, color)
            text(label, .init(x: x+23, y: 203, width: 118, height: 20), 13, .medium, ink: .secondaryLabelColor)
            let length = i == 2 && longest == 0 && day.total > 0 ? "—" : durationText(seconds)
            text(length, .init(x: x, y: 229, width: 164, height: 36), length.count > 7 ? 22 : 25, .semibold, digits: true)
        }

        guard day.total > 0 || !spans.isEmpty || data.all.rest > 0 else {
            let y = (bounds.height+220)/2
            let image = NSImageView(frame: .init(x: 280, y: y-48, width: 48, height: 44))
            image.image = symbol("chart.bar", size: 30)
            image.contentTintColor = .workInk
            addSubview(image)
            text("No activity recorded yet", .init(x: 30, y: y+8, width: 548, height: 28),
                 16, .semibold, align: .center)
            text("Use a work app, then refresh to see the first hour.",
                 .init(x: 30, y: y+38, width: 548, height: 22), 13, ink: .secondaryLabelColor, align: .center)
            return
        }

        let chartHeight = min(194, max(132, bounds.height - 548))
        let plot = ActivityChart(frame: .init(x: 34, y: 280, width: 540, height: chartHeight),
                                 data: data, selected: selectedHour)
        chart = plot
        addSubview(plot)
        let separator = NSBox(frame: .init(x: 34, y: plot.frame.maxY+12, width: 540, height: 1))
        separator.boxType = .separator
        addSubview(separator)
        let top = plot.frame.maxY + 26
        sections.frame = .init(x: 32, y: top, width: 260, height: 27)
        sections.selectedSegment = section
        sections.target = self
        sections.action = #selector(changeSection)
        sections.setAccessibilityLabel("Work breakdown")
        sections.setWidth(68, forSegment: 0)
        sections.setWidth(92, forSegment: 1)
        sections.setWidth(92, forSegment: 2)
        addSubview(sections)
        details.frame = .init(x: 0, y: top, width: bounds.width, height: bounds.height-top)
        addSubview(details, positioned: .below, relativeTo: sections)
        plot.onSelect = { [weak self] _ in self?.showDetails() }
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
    let sections = NSSegmentedControl(labels: ["Apps", "Tasks", "Timeline"],
                                     trackingMode: .selectOne, target: nil, action: nil)

    @objc private func changeSection() { showDetails() }
    @objc private func allHours() { chart?.choose(nil) }

    private func showDetails() {
        guard let data = activity else { return }
        details.subviews.forEach { $0.removeFromSuperview() }
        scroll.documentView = nil
        let selected = chart?.selection
        let history = sections.selectedSegment == 2
        let byTask = sections.selectedSegment == 1
        let right: CGFloat = history ? 479 : 574
        let hour = selected.map { data.hours[$0] } ?? data.all
        if let selected {
            let reset = NSButton(title: data.range(selected), target: self, action: #selector(allHours))
            reset.image = symbol("xmark.circle.fill", size: 13)
            reset.imagePosition = .imageTrailing
            reset.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            reset.frame = .init(x: right-136, y: 0, width: 140, height: 26)
            reset.isBordered = false
            reset.contentTintColor = .workInk
            reset.toolTip = "Show all hours"
            reset.setAccessibilityLabel(data.range(selected) + ", clear selection")
            details.addSubview(reset)
        } else if !history {
            details.text("All day  ·  " + durationText(hour.work),
                         .init(x: 302, y: 5, width: 272, height: 21), 13, .medium,
                         ink: .secondaryLabelColor, align: .right, digits: true)
        }

        let height = details.bounds.height
        var footer: String
        if data.missing > 0.5 {
            footer = "\(durationText(data.missing)) without timestamps is included only in the daily total."
        } else if byTask && hour.work > 0 && hour.tasks.isEmpty {
            footer = "Choose Current Task from the menu to start tracking tasks."
        } else {
            footer = selected == nil
                ? "Select an hour to see its breakdown."
                : "Select the same hour or press Esc to show the full day."
        }
        var top: CGFloat = 42
        var empty = "No work recorded for this hour."
        if history {
            let visible = selected.map { index -> [Span] in
                let slot = data.interval(index)
                return spans.filter { $0.start < slot.end && $0.end > slot.start }
            } ?? spans
            if selected != nil { footer = "The timeline shows full sessions that overlap the selected hour." }
            empty = "No sessions recorded for this hour."
            if !visible.isEmpty {
                sort.title = reverse ? "Newest" : "Oldest"
                sort.image = symbol(reverse ? "arrow.up" : "arrow.down", size: 11)
                sort.imagePosition = .imageLeading
                sort.font = .systemFont(ofSize: 12, weight: .medium)
                sort.frame = .init(x: 497, y: 0, width: 84, height: 26)
                sort.toolTip = reverse ? "Show oldest first" : "Show newest first"
                sort.isBordered = false
                sort.contentTintColor = .secondaryLabelColor
                details.addSubview(sort)
                let bar = FlowBar(frame: .init(x: 33, y: 44, width: 542, height: 12))
                bar.configure(visible)
                details.addSubview(bar)
                top = 65
                let rows = HistoryRows(frame: .init(x: 0, y: 0, width: 540, height: CGFloat(visible.count)*HistoryRows.height))
                rows.populate(visible, reverse: reverse)
                scroll.documentView = rows
                let count = visible.count
                let reverse = self.reverse
                bar.select = { [weak rows] index in
                    let row = reverse ? count - 1 - index : index
                    rows?.selection = row
                    rows?.scrollToVisible(.init(x: 0, y: CGFloat(row)*HistoryRows.height, width: 1,
                                                 height: HistoryRows.height))
                }
            }
        } else {
            let rows = data.breakdown(hour: selected, byTask: byTask)
            if !rows.isEmpty {
                let ranking = RankingRows(frame: .init(x: 0, y: 0, width: 540, height: CGFloat(rows.count)*RankingRows.height))
                ranking.populate(rows)
                scroll.documentView = ranking
            }
        }

        if let rows = scroll.documentView {
            scroll.frame = NSRect(x: 34, y: top, width: 558, height: max(45, height-top-48))
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            details.addSubview(scroll)
            let y = history && !reverse ? rows.frame.height - 1 : 0
            rows.scrollToVisible(.init(x: 0, y: y, width: 1, height: 1))
        } else {
            details.text(empty, .init(x: 28, y: height / 2 - 14, width: 552, height: 24),
                         14, .medium, ink: .secondaryLabelColor, align: .center)
        }
        details.text(footer, .init(x: 12, y: height-33, width: 584, height: 22),
                     12, ink: .secondaryLabelColor, align: .center)
    }
}

final class WorkReport: NSWindow, NSWindowDelegate {
    var onRefresh: (() -> Void)?
    var onClose: (() -> Void)?
    private var newestFirst = false
    private var snapshot: (WorkLedger.Day, Date)?

    init() {
        let height = min(796, (NSScreen.main?.visibleFrame.height ?? 820)-26)
        super.init(contentRect: .init(x: 0, y: 0, width: 608, height: height),
                   styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "Teum · Work Report"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        delegate = self
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        center()
    }

    func display(_ day: WorkLedger.Day, asOf date: Date = Date()) {
        let old = contentView as? ReportPage
        let hour = snapshot?.0.start == day.start ? old?.chart?.selection : nil
        let section = max(0, old?.sections.selectedSegment ?? 0)
        snapshot = (day, date)
        let page = ReportPage(frame: .init(origin: .zero, size: frame.size))
        page.populate(day, asOf: date, reverse: newestFirst, section: section, selectedHour: hour)
        page.reload.target = self
        page.reload.action = #selector(reload)
        page.sort.target = self
        page.sort.action = #selector(sortRows)
        contentView = page
    }

    @objc private func reload() { onRefresh?() }
    @objc private func sortRows() {
        newestFirst.toggle()
        if let (day, date) = snapshot { display(day, asOf: date) }
    }

    func windowWillClose(_ notification: Notification) { onClose?() }
    override func cancelOperation(_ sender: Any?) {
        if let chart = (contentView as? ReportPage)?.chart, chart.selection != nil {
            chart.choose(nil)
        } else { close() }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "w": close(); return true
            case "r": reload(); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
