import AppKit

/// A single snapshot, shared by the hourly plot and the selected breakdown.
/// Hour indices are offsets from local midnight, not hard-coded hour labels.
struct ActivityDay {
    let start: Date
    let hours: [WorkLedger.Hour]
    let all: WorkLedger.Hour
    let missing: TimeInterval

    init(_ day: WorkLedger.Day, calendar: Calendar = .current) {
        start = day.start
        let end = calendar.date(byAdding: .day, value: 1, to: day.start)!
        let count = Int(ceil(end.timeIntervalSince(day.start) / 3600))
        let buckets = day.hours
        hours = (0..<count).map { buckets[$0] ?? WorkLedger.Hour() }
        all = WorkLedger.Hour(apps: day.apps, tasks: day.tasks, rest: hours.reduce(0) { $0 + $1.rest })
        missing = max(0, day.total - hours.reduce(0) { $0 + $1.work })
    }

    func interval(_ index: Int) -> DateInterval {
        DateInterval(start: start.addingTimeInterval(Double(index) * 3600), duration: 3600)
    }

    func range(_ index: Int) -> String {
        let slice = interval(index)
        let end = index + 1 == hours.count ? "24:00" : clock(slice.end)
        return clock(slice.start) + " – " + end
    }

    func breakdown(hour: Int?, byTask: Bool) -> [Entry] {
        let totals = hour.map { hours[$0] } ?? all
        let total = totals.work
        guard total > 0 else { return [] }
        var rows = (byTask ? totals.tasks : totals.apps).compactMap { key, seconds in
            seconds > 0 ? Entry(name: key, seconds: seconds, fraction: seconds / total, unknown: false) : nil
        }
        let other = byTask ? totals.unassigned : totals.unattributed
        if other > 0.0001 {
            rows.append(Entry(name: byTask ? "Unassigned" : "Earlier work without app details",
                              seconds: other, fraction: other / total, unknown: true))
        }
        return rows.sorted {
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    struct Entry {
        let name: String
        let seconds: TimeInterval
        let fraction: Double
        let unknown: Bool
        var percentage: String {
            if fraction < 0.005 { return "<1%" }
            if fraction > 0.995 && fraction < 0.999999 { return ">99%" }
            return "\(Int((fraction * 100).rounded()))%"
        }
    }
}

/// All columns, axes and hover feedback are drawn in one view. No animation,
/// display link, per-column views, background sampling or periodic redraws.
final class ActivityChart: NSView {
    private let data: ActivityDay
    private var hovered: Int? { didSet { if hovered != oldValue { needsDisplay = true } } }
    private var tracking: NSTrackingArea?
    private(set) var selection: Int?
    var onSelect: ((Int?) -> Void)?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    private var plot: NSRect {
        NSRect(x: 15, y: 44, width: bounds.width - 54, height: bounds.height - 72)
    }
    private var pitch: CGFloat { plot.width / CGFloat(data.hours.count) }

    init(frame: NSRect, data: ActivityDay, selected: Int?) {
        self.data = data
        selection = selected
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityLabel("Hourly work and breaks")
        setAccessibilityHelp("Use arrow keys to select an hour. Press Escape to show the full day.")
        setAccessibilityMinValue(0)
        setAccessibilityMaxValue(data.hours.count)
        updateAccessibility()
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: plot, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    private func index(_ event: NSEvent) -> Int? {
        let point = convert(event.locationInWindow, from: nil)
        guard plot.contains(point) else { return nil }
        return min(data.hours.count - 1, Int((point.x - plot.minX) / pitch))
    }

    override func resetCursorRects() { addCursorRect(plot, cursor: .pointingHand) }
    override func mouseEntered(with event: NSEvent) { hovered = index(event) }
    override func mouseMoved(with event: NSEvent) { hovered = index(event) }
    override func mouseExited(with event: NSEvent) { hovered = nil }
    override func mouseDown(with event: NSEvent) {
        guard let slot = index(event) else { return }
        window?.makeFirstResponder(self)
        choose(slot == selection ? nil : slot)
    }

    func choose(_ slot: Int?) {
        if let slot, !data.hours.indices.contains(slot) { return }
        hovered = nil
        selection = slot
        updateAccessibility()
        needsDisplay = true
        onSelect?(slot)
    }

    private func updateAccessibility() {
        setAccessibilityValue((selection ?? -1) + 1)
        if let selection {
            let hour = data.hours[selection]
            setAccessibilityValueDescription("\(data.range(selection)), Work \(durationText(hour.work)), Break \(durationText(hour.rest))")
        } else {
            setAccessibilityValueDescription("All hours")
        }
    }
    override func accessibilityPerformIncrement() -> Bool { step(1); return true }
    override func accessibilityPerformDecrement() -> Bool { step(-1); return true }
    private func step(_ delta: Int) {
        let occupied = data.hours.indices.filter { data.hours[$0].work + data.hours[$0].rest > 0 }
        if let selection {
            let next = selection + delta
            choose(data.hours.indices.contains(next) ? next : nil)
        } else {
            choose(delta > 0 ? occupied.first ?? 0 : occupied.last ?? (data.hours.count - 1))
        }
    }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: step(-1)
        case 124: step(1)
        case 53 where selection != nil: choose(nil)
        default: super.keyDown(with: event)
        }
    }

    private func label(_ value: String, x: CGFloat, y: CGFloat, size: CGFloat = 12,
                       weight: NSFont.Weight = .regular, color: NSColor = .secondaryLabelColor,
                       alignment: CGFloat = 0) -> CGFloat {
        let style: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: color
        ]
        let width = (value as NSString).size(withAttributes: style).width
        (value as NSString).draw(at: NSPoint(x: (x - width * alignment).rounded(), y: y), withAttributes: style)
        return width
    }

    override func draw(_ dirtyRect: NSRect) {
        let current = hovered ?? selection
        _ = label("Hourly activity", x: 0, y: 2, size: 17, weight: .semibold, color: .labelColor)
        var right = bounds.width - 1
        for (name, ink, seconds) in [("Break", NSColor.restInk, current.map { data.hours[$0].rest }),
                                     ("Work", NSColor.workInk, current.map { data.hours[$0].work })] {
            let caption = name + (seconds.map { " " + durationText($0) } ?? "")
            right -= label(caption, x: right, y: 6, size: 12, weight: .medium, color: .labelColor, alignment: 1)
            ink.setFill()
            NSBezierPath(roundedRect: .init(x: right-16, y: 9, width: 10, height: 10), xRadius: 2, yRadius: 2).fill()
            right -= 32
        }
        if let current { _ = label(data.range(current), x: right, y: 6, weight: .medium, alignment: 1) }

        let box = plot
        for minute in stride(from: 0, through: 60, by: 20) {
            let y = box.maxY - CGFloat(minute) / 60 * box.height
            NSColor.separatorColor.setFill()
            NSRect(x: box.minX, y: y, width: box.width, height: 0.5).fill()
            _ = label("\(minute)m", x: bounds.width, y: y-8, size: 11, alignment: 1)
        }
        let guides = [0, 6, 12, 18, data.hours.count]
        for i in guides {
            let x = box.minX + pitch * CGFloat(i)
            let line = NSBezierPath()
            line.move(to: .init(x: x, y: box.minY))
            line.line(to: .init(x: x, y: box.maxY))
            line.lineWidth = 0.6
            line.setLineDash([2, 3], count: 2, phase: 0)
            NSColor.separatorColor.setStroke()
            line.stroke()
            let hour = i == data.hours.count ? 24 : Calendar.current.component(.hour, from: data.interval(i).start)
            _ = label("\(hour):00", x: x, y: box.maxY + 8, size: 11, alignment: 0.5)
        }

        for (i, hour) in data.hours.enumerated() {
            let left = box.minX + CGFloat(i) * pitch
            let rect = NSRect(x: left + 2.5, y: box.minY, width: pitch - 5, height: box.height)
            if current == i {
                NSColor.workInk.withAlphaComponent(0.12).setFill()
                NSBezierPath(roundedRect: rect.insetBy(dx: -1.5, dy: 0), xRadius: 4, yRadius: 4).fill()
            }
            let total = hour.work + hour.rest
            guard total > 0 else { continue }
            let height = min(box.height, max(1, box.height * total / 3600))
            let block = NSRect(x: rect.minX, y: box.maxY - height, width: rect.width, height: height)
            let radius = min(3, height / 2)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: block, xRadius: radius, yRadius: radius).addClip()
            let alpha: CGFloat = current == nil || i == current ? 0.94 : 0.43
            let restHeight = height * hour.rest / total
            NSColor.restInk.withAlphaComponent(alpha).setFill()
            NSRect(x: block.minX, y: block.minY, width: block.width, height: restHeight).fill()
            NSColor.workInk.withAlphaComponent(alpha).setFill()
            NSRect(x: block.minX, y: block.minY + restHeight, width: block.width, height: height - restHeight).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
