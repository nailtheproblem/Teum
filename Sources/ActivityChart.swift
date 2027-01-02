import AppKit

/// A single snapshot, shared by the timeline and the selected breakdown.
/// Hour indices are offsets from local midnight, not hard-coded hour labels.
struct ActivityDay {
    let start: Date
    let hours: [WorkLedger.Hour]
    let all: WorkLedger.Hour
    let missing: TimeInterval
    let dayRange: DateInterval
    let activeRange: DateInterval
    struct Segment {
        let span: WorkLedger.Span
        let interval: DateInterval
    }
    let segments: [Segment]
    let partialHours: [Int]
    let occupied: [Int]

    init(_ day: WorkLedger.Day, calendar: Calendar = .current) {
        start = day.start
        let end = calendar.date(byAdding: .day, value: 1, to: day.start)!
        dayRange = DateInterval(start: day.start, end: end)
        let count = Int(ceil(end.timeIntervalSince(day.start) / 3600))
        let buckets = day.hours
        hours = (0..<count).map { buckets[$0] ?? WorkLedger.Hour() }
        all = WorkLedger.Hour(apps: day.apps, tasks: day.tasks, rest: hours.reduce(0) { $0 + $1.rest })
        missing = max(0, day.total - hours.reduce(0) { $0 + $1.work })
        occupied = hours.indices.filter { (buckets[$0]?.work ?? 0) + (buckets[$0]?.rest ?? 0) > 0 }
        if let first = occupied.first, let last = occupied.last {
            activeRange = DateInterval(start: day.start.addingTimeInterval(Double(first) * 3600),
                                       end: min(end, day.start.addingTimeInterval(Double(last + 1) * 3600)))
        } else {
            activeRange = dayRange
        }
        // A day keeps more hourly totals than detailed intervals. Mark hours
        // with missing detail rather than assigning those totals a start time.
        var covered = Array(repeating: 0.0, count: count)
        var visible: [Segment] = []
        visible.reserveCapacity(day.spans.count)
        for span in day.spans where span.end > span.start {
            var position = max(0, span.start.timeIntervalSince(day.start))
            let limit = min(dayRange.duration, span.end.timeIntervalSince(day.start))
            // App switches can share a session. Use known hour totals to leave
            // whole uncredited hours blank, keeping the original row for clicks.
            let split = span.includesGaps && missing < 0.5
            if !split {
                visible.append(Segment(span: span, interval: DateInterval(start: span.start, end: span.end)))
            }
            while position < limit {
                let i = Int(position / 3600)
                let next = min(limit, Double(i + 1) * 3600)
                if split, let bucket = buckets[i], bucket.work > 0 {
                    let part = DateInterval(start: day.start.addingTimeInterval(position), duration: next - position)
                    visible.append(Segment(span: span, interval: part))
                }
                covered[i] += next - position
                position = next
            }
        }
        segments = visible
        partialHours = occupied.filter { i in
            guard let bucket = buckets[i] else { return false }
            return bucket.work + bucket.rest > covered[i] + 1
        }
    }

    func interval(_ index: Int) -> DateInterval {
        let hour = start.addingTimeInterval(Double(index) * 3600)
        return DateInterval(start: hour, end: min(dayRange.end, hour.addingTimeInterval(3600)))
    }

    func timeLabel(_ date: Date) -> String { date >= dayRange.end ? "24:00" : clock(date) }

    func range(_ index: Int) -> String {
        let slice = interval(index)
        return clock(slice.start) + " – " + timeLabel(slice.end)
    }

    func hour(at time: Date) -> Int {
        min(hours.count - 1, max(0, Int(time.timeIntervalSince(start) / 3600)))
    }

    func span(at time: Date) -> WorkLedger.Span? {
        segments.last { $0.interval.start <= time && time < $0.interval.end }?.span
    }

    func spans(in hour: Int) -> [WorkLedger.Span] {
        let slice = interval(hour)
        return segments.compactMap {
            $0.interval.start < slice.end && $0.interval.end > slice.start ? $0.span : nil
        }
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
            rows.append(Entry(name: byTask ? localized("Unassigned", "미지정") : localized("Earlier work without app details", "앱 정보가 없는 이전 업무"),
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

/// Both scales share the same dates and hit testing. No per-span views or timers.
final class ActivityChart: NSView, NSViewToolTipOwner {
    private let data: ActivityDay
    var dayStart: Date { data.start }
    private var hovered: Int? { didSet { if hovered != oldValue { needsDisplay = true } } }
    private var tracking: NSTrackingArea?
    private var drag: (range: DateInterval, slot: Int)?
    private var scrollOffset: CGFloat = 0
    private(set) var selection: Int?
    var onSelect: ((Int?) -> Void)?
    var onInspect: ((WorkLedger.Span) -> Void)?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { hasTiming }

    private var title: String { localized("Activity timeline", "활동 타임라인") }
    private var hasTiming: Bool { !data.occupied.isEmpty || !data.segments.isEmpty }
    private var untimed: String { localized("No timestamps for this day", "이날은 기록된 시각 정보가 없습니다.") }
    private var pitch: CGFloat { bounds.width / CGFloat(data.hours.count) }
    var detailRange: DateInterval { selection.map(data.interval) ?? data.activeRange }
    var overview: NSRect {
        .init(x: 0, y: bounds.height > 145 ? 56 : 47, width: bounds.width, height: 12)
    }
    var detail: NSRect {
        let height = min(36, max(22, round(bounds.height * 0.21)))
        return .init(x: 0, y: bounds.height - 26 - height, width: bounds.width, height: height)
    }
    private var plot: NSRect {
        guard hasTiming else { return .zero }
        return .init(x: 0, y: 29, width: bounds.width, height: max(0, bounds.height - 29))
    }

    private func range(at point: NSPoint) -> DateInterval? {
        guard plot.contains(point) else { return nil }
        return point.y < (overview.maxY + detail.minY) / 2 ? data.dayRange : detailRange
    }

    private func time(at x: CGFloat, in range: DateInterval) -> Date {
        let fraction = min(1, max(0, x / max(1, bounds.width)))
        return min(range.end.addingTimeInterval(-0.0001), range.start.addingTimeInterval(fraction * range.duration))
    }

    func rect(for interval: DateInterval, in range: DateInterval, track: NSRect) -> NSRect? {
        guard let part = interval.intersection(with: range), part.duration > 0 else { return nil }
        let x = track.minX + track.width * part.start.timeIntervalSince(range.start) / range.duration
        return NSRect(x: x, y: track.minY, width: track.width * part.duration / range.duration, height: track.height)
    }

    init(frame: NSRect, data: ActivityDay, selected: Int?) {
        self.data = data
        selection = selected.flatMap { data.hours.indices.contains($0) ? $0 : nil }
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityLabel(title)
        guard hasTiming else {
            selection = nil
            setAccessibilityRole(.staticText)
            setAccessibilityValue(untimed)
            return
        }
        let titleWidth = (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 17, weight: .semibold)]).width
        for step in [-1, 1] {
            let name = step < 0 ? localized("Previous hour", "이전 시간") : localized("Next hour", "다음 시간")
            let button = NSButton()
            button.image = symbol(step < 0 ? "chevron.left" : "chevron.right", size: 12)
            button.target = self
            button.action = #selector(moveHour)
            button.tag = step
            button.frame = .init(x: ceil(titleWidth) + (step < 0 ? 6 : 34), y: 0, width: 28, height: 26)
            button.isBordered = false
            button.contentTintColor = .secondaryLabelColor
            button.toolTip = name
            button.setAccessibilityLabel(name)
            addSubview(button)
        }
        setAccessibilityRole(.slider)
        setAccessibilityHelp(localized("Use arrow keys to select an hour. Press Escape to show the full day.",
                                       "방향키로 시간대를 선택하고 Esc 키로 하루 전체를 표시합니다."))
        setAccessibilityMinValue(0)
        setAccessibilityMaxValue(data.hours.count)
        updateAccessibility()
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard tracking?.rect != plot else { return }
        if let tracking { removeTrackingArea(tracking) }
        tracking = nil
        removeAllToolTips()
        guard !plot.isEmpty else { return }
        addToolTip(plot, owner: self, userData: nil)
        let area = NSTrackingArea(rect: plot, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    private func index(_ event: NSEvent) -> Int? {
        let point = convert(event.locationInWindow, from: nil)
        guard let range = range(at: point) else { return nil }
        return data.hour(at: time(at: point.x, in: range))
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag,
              point: NSPoint, userData: UnsafeMutableRawPointer?) -> String {
        guard let range = range(at: point) else { return "" }
        let instant = time(at: point.x, in: range)
        if let span = data.span(at: instant) {
            let note = span.includesGaps ? localized(" · Includes gaps", " · 공백 포함") : ""
            return "\(span.range)  ·  \(span.name)  ·  \(durationText(span.seconds))" + note
        }
        let hour = data.hour(at: instant)
        if data.partialHours.contains(hour) { return hourDescription(hour) }
        return clock(instant) + localized("  ·  No recorded activity", "  ·  기록 없음")
    }

    override func resetCursorRects() {
        if !plot.isEmpty { addCursorRect(plot, cursor: .pointingHand) }
    }
    override func mouseEntered(with event: NSEvent) { hovered = index(event) }
    override func mouseMoved(with event: NSEvent) { hovered = index(event) }
    override func mouseExited(with event: NSEvent) { hovered = nil }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let range = range(at: point) else { return }
        window?.makeFirstResponder(self)
        let instant = time(at: point.x, in: range)
        if detail.contains(point), let onInspect, let span = data.span(at: instant) {
            onInspect(span)
            return
        }
        let slot = data.hour(at: instant)
        // Keep the original scale under the pointer while the detail zooms.
        drag = (range, slot)
        choose(slot == selection ? nil : slot)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let slot = data.hour(at: time(at: x, in: drag.range))
        guard slot != drag.slot else { return }
        self.drag = (drag.range, slot)
        choose(slot)
    }

    override func mouseUp(with event: NSEvent) { drag = nil }

    override func scrollWheel(with event: NSEvent) {
        guard hasTiming else { super.scrollWheel(with: event); return }
        if event.phase.contains(.began) || event.phase.contains(.cancelled) || event.phase.contains(.ended) {
            scrollOffset = 0
        }
        guard event.momentumPhase.isEmpty else { return }
        let dx = event.scrollingDeltaX
        guard abs(dx) > abs(event.scrollingDeltaY) else { super.scrollWheel(with: event); return }
        window?.makeFirstResponder(self)
        // Respect the system's scroll direction. Ignore inertia so a flick
        // doesn't continue changing the breakdown after fingers lift.
        if event.hasPreciseScrollingDeltas {
            if scrollOffset * dx > 0 { scrollOffset = 0 }
            scrollOffset -= dx
            let threshold = max(24, pitch)
            let steps = Int(scrollOffset / threshold)
            guard steps != 0 else { return }
            scrollOffset -= CGFloat(steps) * threshold
            step(steps)
        } else {
            step(dx < 0 ? 1 : -1)
        }
    }

    @objc private func moveHour(_ sender: NSButton) {
        window?.makeFirstResponder(self)
        step(sender.tag)
    }

    func choose(_ slot: Int?) {
        guard hasTiming else { return }
        if let slot, !data.hours.indices.contains(slot) { return }
        hovered = nil
        guard selection != slot else { return }
        selection = slot
        updateAccessibility()
        needsDisplay = true
        onSelect?(slot)
    }

    private func hourDescription(_ index: Int) -> String {
        let hour = data.hours[index]
        let work = localized("Work", "업무") + " " + durationText(hour.work)
        let rest = localized("Break", "휴식") + " " + durationText(hour.rest)
        return "\(data.range(index)), \(work), \(rest)"
    }

    private func updateAccessibility() {
        setAccessibilityValue((selection ?? -1) + 1)
        if let selection {
            setAccessibilityValueDescription(hourDescription(selection))
        } else {
            setAccessibilityValueDescription(localized("All hours", "전체 시간"))
        }
    }
    override func accessibilityPerformIncrement() -> Bool { step(1); return hasTiming }
    override func accessibilityPerformDecrement() -> Bool { step(-1); return hasTiming }
    func step(_ delta: Int) {
        let last = data.hours.count - 1
        if let selection {
            choose(min(last, max(0, selection + delta)))
        } else {
            choose(delta > 0 ? data.occupied.first ?? 0 : data.occupied.last ?? last)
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
        _ = label(title, x: 0, y: 2, size: 17, weight: .semibold, color: .labelColor)
        guard hasTiming else {
            _ = label(untimed, x: bounds.midX, y: bounds.midY + 4, size: 13, alignment: 0.5)
            return
        }
        guard !plot.isEmpty else { return }
        let current = hovered ?? selection
        var right = bounds.width - 1
        for (name, ink, seconds) in [(localized("Break", "휴식"), NSColor.restInk, current.map { data.hours[$0].rest }),
                                     (localized("Work", "업무"), NSColor.workInk, current.map { data.hours[$0].work })] {
            let caption = name + (seconds.map { " " + durationText($0) } ?? "")
            right -= label(caption, x: right, y: 6, size: 12, weight: .medium, color: .labelColor, alignment: 1)
            ink.setFill()
            NSBezierPath(roundedRect: .init(x: right-16, y: 9, width: 10, height: 10), xRadius: 2, yRadius: 2).fill()
            right -= 32
        }
        if let current, right > (subviews.last?.frame.maxX ?? 0) + 100 {
            _ = label(data.range(current), x: right, y: 6, weight: .medium, alignment: 1)
        }

        let wide = detailRange
        if wide != data.dayRange, let focus = rect(for: wide, in: data.dayRange, track: overview) {
            let bridge = NSBezierPath()
            bridge.move(to: .init(x: focus.minX, y: overview.maxY))
            bridge.line(to: .init(x: focus.maxX, y: overview.maxY))
            bridge.line(to: .init(x: detail.maxX, y: detail.minY))
            bridge.line(to: .init(x: detail.minX, y: detail.minY))
            bridge.close()
            NSColor.workInk.withAlphaComponent(0.075).setFill()
            bridge.fill()
        }
        drawTrack(overview, range: data.dayRange, enlarged: false)
        drawTrack(detail, range: wide, enlarged: true)
        drawAxis(overview, range: data.dayRange, above: true)
        drawAxis(detail, range: wide, above: false)
        if let current, let highlight = rect(for: data.interval(current), in: data.dayRange, track: overview) {
            let border = NSBezierPath(roundedRect: highlight.insetBy(dx: 0.5, dy: -3), xRadius: 4, yRadius: 4)
            NSColor.labelColor.withAlphaComponent(0.75).setStroke()
            border.lineWidth = 1.5
            border.stroke()
        }
    }

    private func drawTrack(_ box: NSRect, range: DateInterval, enlarged: Bool) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: box, xRadius: enlarged ? 6 : 3, yRadius: enlarged ? 6 : 3).addClip()
        NSColor.labelColor.withAlphaComponent(0.075).setFill()
        box.fill()
        for index in data.partialHours {
            if let region = rect(for: data.interval(index), in: range, track: box) {
                hatch(region, ink: NSColor.secondaryLabelColor.withAlphaComponent(0.38))
            }
        }
        let pixel = 1 / (window?.backingScaleFactor ?? 1)
        // Draw breaks last so a short, subpixel break still has a visible marker.
        for work in [true, false] {
            for segment in data.segments where (segment.span.kind == .work) == work {
                let span = segment.span
                let interval = segment.interval
                guard var body = rect(for: interval, in: range, track: box) else { continue }
                if body.width < pixel {
                    body.origin.x = min(floor(body.midX / pixel) * pixel, box.maxX - pixel)
                    body.size.width = pixel
                }
                span.color.setFill()
                body.fill()
                if span.includesGaps { hatch(body, ink: NSColor.white.withAlphaComponent(0.4)) }
                if enlarged, range.duration <= 3600, !span.includesGaps, body.width >= 20 {
                    let caption = durationText(min(interval.end, range.end).timeIntervalSince(max(interval.start, range.start)))
                    let ink: NSColor = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                        ? NSColor.black.withAlphaComponent(0.84) : .white
                    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
                    if (caption as NSString).size(withAttributes: [.font: font]).width + 6 <= body.width {
                        _ = label(caption, x: body.midX, y: round(body.midY - 8), weight: .semibold, color: ink, alignment: 0.5)
                    }
                }
            }
        }
    }

    private func hatch(_ rect: NSRect, ink: NSColor) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: rect).addClip()
        let lines = NSBezierPath()
        for x in stride(from: rect.minX - rect.height, through: rect.maxX, by: 5) {
            lines.move(to: .init(x: x, y: rect.maxY))
            lines.line(to: .init(x: x + rect.height, y: rect.minY))
        }
        ink.setStroke()
        lines.stroke()
    }

    private func drawAxis(_ box: NSRect, range: DateInterval, above: Bool) {
        let capacity = max(2, Int(box.width / 62))
        let steps: [Double] = [900, 1800, 3600, 7200, 10800, 14400, 21600, 28800, 43200]
        let step = steps.first { $0 * Double(capacity) >= range.duration } ?? 43200
        let y = above ? box.minY - 21 : box.maxY + 8
        func tick(_ date: Date, _ alignment: CGFloat) {
            let x = box.minX + box.width * date.timeIntervalSince(range.start) / range.duration
            _ = label(data.timeLabel(date), x: x, y: y, size: 11, alignment: alignment)
            if alignment == 0.5 {
                NSColor.secondaryLabelColor.withAlphaComponent(0.4).setFill()
                NSRect(x: round(x), y: above ? box.minY - 5 : box.maxY + 2, width: 1, height: 3).fill()
            }
        }
        tick(range.start, 0)
        for seconds in stride(from: step, to: range.duration, by: step) {
            if (range.duration - seconds) * box.width / range.duration >= 58 {
                tick(range.start.addingTimeInterval(seconds), 0.5)
            }
        }
        tick(range.end, 1)
    }
}
