import AppKit

/// Both scales share the same dates and hit testing. No per-span views or timers.
final class ActivityChart: NSView, NSViewToolTipOwner {
    private let data: ActivityDay
    var dayStart: Date { data.start }
    private var hovered: Int? { didSet { if hovered != oldValue { needsDisplay = true } } }
    private var tracking: NSTrackingArea?
    private struct Drag {
        let scale: DateInterval
        let x: CGFloat
        let width: CGFloat
        let onDetail: Bool
        let instant: Date
    }
    private var drag: Drag?
    private(set) var preview: DateInterval? {
        didSet { if preview != oldValue { needsDisplay = true } }
    }
    private var scrollOffset: CGFloat = 0
    private(set) var selection: DateInterval?
    private(set) var summary: ActivityDay.Summary
    var onSelect: (() -> Void)?
    var onInspect: ((WorkLedger.Span) -> Void)?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { hasTiming }

    private var title: String { localized("Activity timeline", "활동 타임라인") }
    private var hasTiming: Bool { !data.occupied.isEmpty || !data.segments.isEmpty }
    private var untimed: String { localized("No timestamps for this day", "이날은 기록된 시각 정보가 없습니다.") }
    private var pitch: CGFloat { bounds.width / CGFloat(data.hours.count) }
    var detailRange: DateInterval { selection ?? data.activeRange }
    var selectedHour: Int? {
        guard let selection else { return nil }
        let hour = data.hour(at: selection.start)
        return selection == data.interval(hour) ? hour : nil
    }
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

    init(frame: NSRect, data: ActivityDay, selected: DateInterval?) {
        self.data = data
        let range = selected.flatMap { data.dayRange.intersection(with: $0) }
        selection = range.flatMap { $0.duration > 0 ? $0 : nil }
        summary = data.summary(in: selection)
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityLabel(title)
        guard hasTiming else {
            selection = nil
            summary = data.summary(in: nil)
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
        setAccessibilityHelp(localized("Drag on either strip to select a range. Arrow keys move by an hour. Escape clears the selection.",
                                       "두 시간축에서 드래그로 구간을 선택합니다. 방향키로 한 시간씩 이동하고 Esc 키로 선택을 해제합니다."))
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
        guard drag == nil, let range = range(at: point) else { return "" }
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
        if !plot.isEmpty { addCursorRect(plot, cursor: .crosshair) }
    }
    override func mouseEntered(with event: NSEvent) { if drag == nil { hovered = index(event) } }
    override func mouseMoved(with event: NSEvent) { if drag == nil { hovered = index(event) } }
    override func mouseExited(with event: NSEvent) { hovered = nil }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        cancelDrag()
        guard let range = range(at: point), bounds.width > 0 else { return }
        window?.makeFirstResponder(self)
        // Defer clicks, including session inspection, until we can rule out
        // a drag. The source strip must stay still under the pointer.
        hovered = nil
        scrollOffset = 0
        drag = Drag(scale: range, x: point.x, width: bounds.width, onDetail: detail.contains(point),
                    instant: time(at: point.x, in: range))
    }

    override func mouseDragged(with event: NSEvent) { updateDrag(event) }

    private func updateDrag(_ event: NSEvent) {
        guard let drag else { return }
        let x = convert(event.locationInWindow, from: nil).x
        guard preview != nil || abs(x - drag.x) >= 3 else { return }
        preview = data.range(from: drag.x / drag.width, to: x / drag.width, in: drag.scale)
    }

    override func mouseUp(with event: NSEvent) {
        guard let drag else { return }
        updateDrag(event)
        let selected = preview
        cancelDrag()
        if let selected {
            select(selected)
        } else if drag.onDetail, let onInspect, let span = data.span(at: drag.instant) {
            onInspect(span)
        } else {
            let hour = data.hour(at: drag.instant)
            choose(hour == selectedHour ? nil : hour)
        }
    }

    @discardableResult
    func cancelDrag() -> Bool {
        guard drag != nil else { return false }
        drag = nil
        preview = nil
        return true
    }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { cancelDrag() }
        super.setFrameSize(newSize)
    }

    override func scrollWheel(with event: NSEvent) {
        guard hasTiming else { super.scrollWheel(with: event); return }
        guard drag == nil else { return }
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
        if let slot, !data.hours.indices.contains(slot) { return }
        select(slot.map(data.interval))
    }

    private func select(_ slice: DateInterval?) {
        guard hasTiming else { return }
        cancelDrag()
        hovered = nil
        guard selection != slice else { return }
        selection = slice
        summary = data.summary(in: slice)
        updateAccessibility()
        needsDisplay = true
        onSelect?()
    }

    private func hourDescription(_ index: Int) -> String {
        let hour = data.hours[index]
        let work = localized("Work", "업무") + " " + durationText(hour.work)
        let rest = localized("Break", "휴식") + " " + durationText(hour.rest)
        return "\(data.range(data.interval(index))), \(work), \(rest)"
    }

    private func updateAccessibility() {
        setAccessibilityValue(selection.map { data.hour(at: $0.start) + 1 } ?? 0)
        if let selection {
            let work = localized("Work", "업무") + " " + durationText(summary.totals.work)
            let rest = localized("Break", "휴식") + " " + durationText(summary.totals.rest)
            let estimate = summary.estimatedWork || summary.estimatedRest ? localized(", estimated", ", 추정치") : ""
            setAccessibilityValueDescription("\(data.range(selection)), \(work), \(rest)" + estimate)
        } else {
            setAccessibilityValueDescription(localized("All hours", "전체 시간"))
        }
    }
    override func accessibilityPerformIncrement() -> Bool { step(1); return hasTiming }
    override func accessibilityPerformDecrement() -> Bool { step(-1); return hasTiming }
    func step(_ delta: Int) {
        let last = data.hours.count - 1
        if let selection {
            select(data.shifted(selection, byHours: delta))
        } else {
            choose(delta > 0 ? data.occupied.first ?? 0 : data.occupied.last ?? last)
        }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: step(-1)
        case 124: step(1)
        case 53 where drag != nil: cancelDrag()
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
        // Keep the selected totals in view while the pointer moves over
        // the enlarged strip. Tooltips still describe individual sessions.
        let current = selection ?? hovered.map(data.interval)
        if let preview {
            let caption = data.range(preview) + "  ·  " + durationText(preview.duration)
            _ = label(caption, x: bounds.width - 1, y: 5, size: 13, weight: .semibold,
                      color: .workInk, alignment: 1)
        } else {
            let totals = selection == nil ? hovered.map { data.hours[$0] } : summary.totals
            var right = bounds.width - 1
            for (name, ink, seconds, approximate) in [
                (localized("Break", "휴식"), NSColor.restInk, totals?.rest, summary.estimatedRest),
                (localized("Work", "업무"), NSColor.workInk, totals?.work, summary.estimatedWork)
            ] {
                let caption = name + (seconds.map { (approximate ? " ≈" : " ") + durationText($0) } ?? "")
                right -= label(caption, x: right, y: 6, size: 12, weight: .medium, color: .labelColor, alignment: 1)
                ink.setFill()
                NSBezierPath(roundedRect: .init(x: right-16, y: 9, width: 10, height: 10), xRadius: 2, yRadius: 2).fill()
                right -= 32
            }
            if let current, right > (subviews.last?.frame.maxX ?? 0) + 100 {
                _ = label(data.range(current), x: right, y: 6, weight: .medium, alignment: 1)
            }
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
        if let preview {
            drawSelection(preview, in: data.dayRange, track: overview, dimOutside: true)
            drawSelection(preview, in: wide, track: detail, dimOutside: true)
        } else if let current {
            drawSelection(current, in: data.dayRange, track: overview, dimOutside: false)
        }
    }

    private func drawSelection(_ slice: DateInterval, in range: DateInterval, track: NSRect, dimOutside: Bool) {
        guard var focus = rect(for: slice, in: range, track: track) else { return }
        if dimOutside {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: track, xRadius: 4, yRadius: 4).addClip()
            NSColor.windowBackgroundColor.withAlphaComponent(0.60).setFill()
            NSRect(x: track.minX, y: track.minY, width: focus.minX - track.minX, height: track.height).fill()
            NSRect(x: focus.maxX, y: track.minY, width: max(0, track.maxX - focus.maxX), height: track.height).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        // A one-minute detail selection may occupy less than one device pixel
        // on the overview. Enlarge its outline only, keeping the dates intact.
        if focus.width < 4 {
            focus.origin.x = max(track.minX, min(track.maxX - 4, focus.midX - 2))
            focus.size.width = 4
        }
        let border = NSBezierPath(roundedRect: focus.insetBy(dx: 0.9, dy: -3), xRadius: 3, yRadius: 3)
        NSColor.labelColor.withAlphaComponent(dimOutside ? 0.95 : 0.75).setStroke()
        border.lineWidth = dimOutside ? 2 : 1.5
        border.stroke()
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
        let steps: [Double] = [60, 120, 300, 600, 900, 1800, 3600, 7200, 10800, 14400, 21600, 28800, 43200]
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
