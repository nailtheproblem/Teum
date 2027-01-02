import AppKit

/// A display-only projection between the session's next two activity checks.
struct TimerReadout: Equatable {
    let phase: FocusSession.Phase
    let mode: MiniTimerMode
    let seconds: Int
    let total: Int

    init(_ session: FocusSession, at now: TimeInterval) {
        self.init(session, at: now, history: TimerHistory(), mode: .current)
    }

    init(_ session: FocusSession, at now: TimeInterval, history: TimerHistory, mode: MiniTimerMode) {
        self.mode = mode
        if let end = session.countdownEnd {
            phase = .resting
            seconds = Int(ceil(max(0, end - now)))
            total = Int(FocusSession.restLength)
        } else {
            phase = session.phase
            seconds = Int(history.reading(mode, session: session, at: now) + 0.000_001)
            total = Int(ceil(session.reminderAt))
        }
    }

    var text: String { String(format: "%02d:%02d", seconds / 60, seconds % 60) }
    var fraction: Double {
        Double(phase == .resting ? total - seconds : seconds) / Double(total)
    }

    // Align to the actual second boundary, including after app switches.
    static func nextChange(_ session: FocusSession, at now: TimeInterval,
                           history: TimerHistory, mode: MiniTimerMode) -> TimeInterval? {
        let progress: TimeInterval
        if let end = session.countdownEnd { progress = now - end }
        else if session.phase == .measuring || (mode == .elapsed && history.automaticRest) {
            progress = history.reading(mode, session: session, at: now)
        } else { return nil }
        return 1 - (progress - floor(progress))
    }
}

final class MiniTimerView: NSView, NSViewToolTipOwner {
    static let size = NSSize(width: 72, height: 26)
    private static let mint = NSColor(srgbRed: 0.35, green: 0.91, blue: 0.76, alpha: 1)
    private static let coffee = NSColor(srgbRed: 0.80, green: 0.49, blue: 0.28, alpha: 1)
    private static let sand = NSColor(srgbRed: 0.83, green: 0.69, blue: 0.55, alpha: 1)
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
    private static let compactText = "00:00" as NSString
    private static let compactTextSize = compactText.size(withAttributes: [.font: font])
    private var text = MiniTimerView.compactText
    private var dragStart: NSPoint?
    private var dragged = false
    var showMenu: (() -> Void)?
    private(set) var readout: TimerReadout?
    private(set) var historyRing = TimerHistory.Ring()

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        addToolTip(bounds, owner: self, userData: nil)
        translate()
    }

    func translate() {
        setAccessibilityLabel(localized("Teum timer", "Teum 타이머"))
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    func update(_ value: TimerReadout, ring: TimerHistory.Ring) {
        guard value != readout || ring != historyRing else { return }
        readout = value
        historyRing = ring
        // The digits are monospaced. Only a change in length needs a new measurement.
        let previousLength = text.length
        text = value.text as NSString
        if text.length != previousLength { fitText() }
        needsDisplay = true
    }

    private func fitText() {
        let extra = text.size(withAttributes: [.font: Self.font]).width - Self.compactTextSize.width
        let width = Self.size.width + max(0, ceil(extra))
        if let panel = window as? MiniTimerPanel {
            let oldX = panel.frame.minX
            panel.resizeClock(to: width)
            // Keep the same grab point if the minute rolls over mid-drag.
            dragStart?.x += oldX - panel.frame.minX
        } else {
            setFrameSize(NSSize(width: width, height: Self.size.height))
        }
        removeAllToolTips()
        addToolTip(bounds, owner: self, userData: nil)
    }

    // Only format a breakdown when AppKit requests one. Re-registering a
    // tooltip on every tick can dismiss it while the pointer is still.
    private var readingLabel: String {
        guard let readout else { return "" }
        return readout.phase == .resting ? localized("Break remaining", "남은 휴식 시간") : readout.mode.title(.current)
    }

    private var breakdown: String {
        let ring = historyRing
        guard readout?.phase != .resting, !ring.arcs.isEmpty else { return "" }
        var details = [String]()
        details.append(localized("Last 60 minutes", "최근 60분"))
        if ring.desk > 0 { details.append(localized("Active ", "사용 ") + durationText(ring.desk)) }
        if ring.rest > 0 { details.append(localized("Break ", "휴식 ") + durationText(ring.rest)) }
        if ring.idle > 0 { details.append(localized("Idle ", "입력 공백 ") + durationText(ring.idle)) }
        return details.joined(separator: " · ")
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag,
              point: NSPoint, userData: UnsafeMutableRawPointer?) -> String {
        let action = localized("Click to open the menu or drag to move", "클릭하여 메뉴 열기 · 드래그하여 이동")
        return [readingLabel, breakdown, action].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    override func accessibilityValue() -> Any? {
        guard let readout else { return nil }
        let summary = breakdown
        return readingLabel + " " + readout.text + (summary.isEmpty ? "" : ". " + summary)
    }

    private func stroke(from start: Double, to end: Double, color: NSColor, width: CGFloat) {
        guard end > start else { return }
        let arc = NSBezierPath()
        arc.appendArc(withCenter: NSPoint(x: 15, y: 13), radius: 6.5, startAngle: 90 - 360 * start,
                      endAngle: 90 - 360 * end, clockwise: true)
        arc.lineWidth = width
        // Flat ends keep adjacent durations proportional on the 13-point dial.
        arc.lineCapStyle = .butt
        color.setStroke()
        arc.stroke()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let value = readout else { return }
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
        NSColor(srgbRed: 0.08, green: 0.095, blue: 0.115, alpha: 0.93).setFill()
        pill.fill()
        NSColor.white.withAlphaComponent(0.20).setStroke()
        pill.stroke()

        let running = value.phase == .measuring || value.phase == .resting
        let ink = NSColor.white.withAlphaComponent(running ? 1 : 0.80)
        let accent = value.phase == .resting
            ? NSColor(srgbRed: 1, green: 0.79, blue: 0.37, alpha: 1)
            : Self.mint
        let ring = NSBezierPath(ovalIn: NSRect(x: 8.5, y: 6.5, width: 13, height: 13))
        ring.lineWidth = 1.6
        NSColor.white.withAlphaComponent(0.25).setStroke()
        ring.stroke()
        if value.phase == .resting {
            stroke(from: 0, to: min(value.fraction, 1), color: accent, width: 1.8)
        } else {
            for arc in historyRing.arcs {
                switch arc.kind {
                case .desk:
                    stroke(from: arc.start, to: arc.end, color: Self.mint, width: 1.9)
                case .rest:
                    stroke(from: arc.start, to: arc.end, color: Self.coffee, width: 2.4)
                case .idle:
                    stroke(from: arc.start, to: arc.end, color: Self.sand, width: 1.5)
                case .inactive: break
                }
            }
        }
        let hands = NSBezierPath()
        hands.lineWidth = 1.4
        hands.lineCapStyle = .round
        if running {
            hands.move(to: NSPoint(x: 15, y: 16.5))
            hands.line(to: NSPoint(x: 15, y: 13))
            hands.line(to: NSPoint(x: 17.5, y: 11.5))
            accent.setStroke()
        } else {
            for x in [13.5, 16.5] {
                hands.move(to: NSPoint(x: x, y: 15.3))
                hands.line(to: NSPoint(x: x, y: 10.7))
            }
            ink.setStroke()
        }
        hands.stroke()
        // Preserve the compact reading's left edge and baseline at every width.
        let size = Self.compactTextSize
        text.draw(at: NSPoint(x: 45 - size.width / 2, y: bounds.midY - size.height / 2),
                  withAttributes: [.font: Self.font, .foregroundColor: ink])
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { showMenu?(); return true }
    override func rightMouseDown(with event: NSEvent) { showMenu?() }
    override func mouseDown(with event: NSEvent) {
        dragStart = event.locationInWindow
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart, let panel = window as? MiniTimerPanel else { return }
        let location = event.locationInWindow
        if !dragged && hypot(location.x - start.x, location.y - start.y) < 3 { return }
        dragged = true
        let point = panel.convertPoint(toScreen: location)
        panel.moveTo(NSPoint(x: point.x - start.x, y: point.y - start.y))
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil }
        if dragStart != nil && !dragged { showMenu?() }
    }
}

final class MiniTimerPanel: NSPanel {
    let clock = MiniTimerView()
    private var movedEdge: NSRectEdge?

    init(menu: NSMenu) {
        super.init(contentRect: clock.bounds, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = clock
        clock.showMenu = { [weak self, weak menu] in
            guard let self, let menu else { return }
            menu.popUp(positioning: nil, at: NSPoint(x: self.clock.bounds.maxX - 278, y: -4), in: self.clock)
        }
        reposition()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func reposition(reset: Bool = false) {
        if reset { movedEdge = nil }
        if movedEdge != nil, NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) { return }
        guard let screen = NSScreen.screens.first else { return }
        let top = min(screen.visibleFrame.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.maxX - frame.width - 12, y: top - 8))
        movedEdge = nil
    }

    fileprivate func resizeClock(to width: CGFloat) {
        var next = frame
        // Keep the default right margin or the edge chosen on the last drag.
        if movedEdge != .minX { next.origin.x = next.maxX - width }
        next.size.width = width
        if let area = screen?.visibleFrame {
            next.origin.x = min(max(next.minX, area.minX), area.maxX - width)
        }
        setFrame(next, display: false)
    }

    func moveTo(_ point: NSPoint) {
        let center = NSPoint(x: point.x + frame.width / 2, y: point.y + frame.height / 2)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? screen else { return }
        let area = screen.visibleFrame
        let top = min(area.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        setFrameOrigin(NSPoint(x: min(max(point.x, area.minX), area.maxX - frame.width).rounded(),
                               y: min(max(point.y, area.minY), top - frame.height).rounded()))
        movedEdge = frame.midX < area.midX ? .minX : .maxX
    }
}
